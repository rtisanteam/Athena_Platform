using System.Data;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using Dapper;
using Microsoft.Data.SqlClient;

namespace Rtisan.Shared.Platform;

/// <summary>Database access for the interactive portal. Every call opens a connection, runs Session_Resume (which loads
/// the session into SESSION_CONTEXT, so the Portal_ views and procedure checks know who is asking), then runs the query.
/// SQL text uses {S} for the schema, e.g. "select * from {S}.Portal_Users".
/// Every procedure run that changes something is recorded in the organisation's activity log (Activity_Record), with
/// how it ended: Done, Stopped (the procedure said no), Refused (not allowed) or Error (Rab, 1 Dec 2026: "keep an audit
/// history of actions in the org ... so we can track mis-use"). Procedures and commands that only read are not recorded.</summary>
public sealed partial class AceDb(IPortalConnections connections, UserSession session)
{
    public UserSession Session => session;

    public Task<List<T>> QueryAsync<T>(string sql, object? args = null) =>
        RunAsync(async c => (await c.QueryAsync<T>(Sql(sql), args)).AsList());

    public Task<T?> FirstAsync<T>(string sql, object? args = null) =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<T>(Sql(sql), args));

    public Task<int> CountAsync(string sql, object? args = null) =>
        RunAsync(c => c.ExecuteScalarAsync<int>(Sql(sql), args));

    /// <summary>Run a procedure in the schema and return its first result set.</summary>
    public Task<List<T>> ProcAsync<T>(string procedure, object? args = null) =>
        LoggedAsync(procedure, args, () => RunAsync(async c => (await c.QueryAsync<T>(Proc(procedure), args, commandType: CommandType.StoredProcedure)).AsList()));

    /// <summary>Run a long procedure (e.g. a Data Harvester import or check) with its own timeout, in seconds.</summary>
    public Task<List<T>> ProcAsync<T>(string procedure, object? args, int timeoutSeconds) =>
        LoggedAsync(procedure, args, () => RunAsync(async c => (await c.QueryAsync<T>(Proc(procedure), args, commandType: CommandType.StoredProcedure, commandTimeout: timeoutSeconds)).AsList()));

    /// <summary>Run a procedure in the schema, ignoring any rows it returns.</summary>
    public Task ProcAsync(string procedure, object? args = null) =>
        LoggedAsync(procedure, args, () => RunAsync(c => c.ExecuteAsync(Proc(procedure), args, commandType: CommandType.StoredProcedure)));

    /// <summary>A user-defined table type in the schema, for a table-valued parameter.</summary>
    public string TypeName(string name) => $"[{Schema}].[{name}]";

    /// <summary>Reads a large result row by row (e.g. a download), without holding it all in memory.</summary>
    public Task StreamAsync(string sql, object? args, Func<System.Data.Common.DbDataReader, Task> read, int timeoutSeconds = 600) =>
        RunAsync(async c =>
        {
            await using var r = await c.ExecuteReaderAsync(Sql(sql), args, commandTimeout: timeoutSeconds);
            await read(r);
            return 0;
        });

    /// <summary>Load the session (and the header) without running anything else.</summary>
    public Task<PortalHeader?> HeaderAsync() =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<PortalHeader>(Sql("select * from {S}.Portal_Header")));

    /// <summary>The schema queries and procedures run in: the engine's (CFGC) when the portal sets one, else the session's.</summary>
    private string Schema => connections.EngineSchema ?? session.Schema;

    private async Task<T> RunAsync<T>(Func<SqlConnection, Task<T>> work)
    {
        if (session.Token is null) throw new SessionExpiredException();
        try
        {
            await using var c = new SqlConnection(connections.Portal);
            await c.OpenAsync();
            var resume = await c.QueryFirstOrDefaultAsync<ResumeResult>(Proc("Session_Resume"),
                new { inToken = session.Token, inShowAll = session.ShowAll }, commandType: CommandType.StoredProcedure);
            session.Apply(resume);
            if (resume is null) throw new SessionExpiredException();
            return await work(c);
        }
        catch (SqlException e) when (e.Number == 50000)
        {
            throw new AceUserException(e.Message);
        }
    }

    private string Sql(string sql) => sql.Replace("{S}", $"[{Schema}]");
    private string Proc(string name) => $"[{Schema}].[{name}]";

    // ------------------------------------------------------------------------------------------ the activity log

    /// <summary>Procedures that only read (never recorded), and commands that only read.</summary>
    private static readonly HashSet<string> ReadOnlyProcs = new(StringComparer.OrdinalIgnoreCase) { "Activity_Record", "Session_Resume", "Directory_Resolve" };
    private static readonly HashSet<string> ReadOnlyCommands = new(StringComparer.OrdinalIgnoreCase) { "PREVIEW", "STATUS", "READ", "RULEDEPENDANTS", "FORMULACHECK", "CHECK", "CODECHECK" };

    /// <summary>Messages of the permission checks (Session_Check): the person was not allowed, so the outcome is Refused.</summary>
    private static readonly string[] RefusalMarks =
    [
        "Only a Portal Admin", "Only an Org Admin", "is not available from the portal", "belongs to another organisation",
        "access to this organisation is read-only", "viewing as another user", "Please sign in", "Only the Store"
    ];

    private Task LoggedAsync(string procedure, object? args, Func<Task> run) =>
        LoggedAsync(procedure, args, async () => { await run(); return 0; });

    private async Task<T> LoggedAsync<T>(string procedure, object? args, Func<Task<T>> run)
    {
        var values = Values(args);
        values.TryGetValue("inCmd", out var cmdValue);
        var cmd = cmdValue?.ToString();
        if (ReadOnlyProcs.Contains(procedure) || cmd is not null && (ReadOnlyCommands.Contains(cmd)
            || cmd.StartsWith("LIST", StringComparison.OrdinalIgnoreCase) || cmd.StartsWith("GET", StringComparison.OrdinalIgnoreCase)))
            return await run();
        try
        {
            var result = await run();
            await RecordAsync(procedure, cmd, values, "Done", null);
            return result;
        }
        catch (SessionExpiredException) { throw; }
        catch (AceUserException e)
        {
            var refused = RefusalMarks.Any(m => e.Message.Contains(m, StringComparison.OrdinalIgnoreCase));
            await RecordAsync(procedure, cmd, values, refused ? "Refused" : "Stopped", e.Message);
            throw;
        }
        catch (Exception e)
        {
            await RecordAsync(procedure, cmd, values, "Error", e.Message);
            throw;
        }
    }

    /// <summary>Writes the activity log row. Never stops the action itself: a schema without the log, or a failure to write,
    /// is passed over.</summary>
    private async Task RecordAsync(string procedure, string? cmd, Dictionary<string, object?> values, string outcome, string? message)
    {
        try
        {
            var target = values.Where(v => v.Key != "inCmd" && v.Key.EndsWith("ID", StringComparison.OrdinalIgnoreCase)
                                           && v.Value is string s && s.Length is > 0 and <= 20)
                               .Select(v => (string)v.Value!).FirstOrDefault();
            await RunAsync(c => c.ExecuteAsync(Proc("Activity_Record"), new
            {
                inProc = procedure, inCmd = cmd, inTargetID = target, inOutcome = outcome,
                inMessage = message is { Length: > 1000 } ? message[..1000] : message,
                inDetails = Details(values), inPortal = Schema
            }, commandType: CommandType.StoredProcedure));
        }
        catch (Exception) { /* the log must never break the portal */ }
    }

    /// <summary>The values given to the procedure, by name (an anonymous object or Dapper's DynamicParameters).</summary>
    private static Dictionary<string, object?> Values(object? args)
    {
        var d = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
        if (args is null) return d;
        if (args is DynamicParameters dp)
        {
            foreach (var n in dp.ParameterNames)
                try { d[n] = dp.Get<object?>(n); } catch { d[n] = "(value)"; }
            return d;
        }
        foreach (var p in args.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance))
            try { d[p.Name] = p.GetValue(args); } catch { d[p.Name] = "(value)"; }
        return d;
    }

    /// <summary>"name=value; ..." for the log: secrets masked, lists and tables summarised, each value kept short.</summary>
    private static string? Details(Dictionary<string, object?> values)
    {
        var sb = new StringBuilder();
        foreach (var (name, value) in values)
        {
            if (value is null || name.Equals("inCmd", StringComparison.OrdinalIgnoreCase)) continue;
            string text = Secret().IsMatch(name) ? "(hidden)"
                : value switch
                {
                    string s => s.Length > 150 ? s[..150] + "…" : s,
                    DateTime t => t.ToString("yyyy-MM-dd HH:mm"),
                    bool b => b ? "yes" : "no",
                    System.Collections.IEnumerable or SqlMapper.ICustomQueryParameter => "(list)",
                    _ => value.ToString() ?? ""
                };
            if (sb.Length > 0) sb.Append("; ");
            sb.Append(name.StartsWith("in", StringComparison.Ordinal) && name.Length > 2 ? name[2..] : name).Append('=').Append(text);
        }
        var all = sb.ToString();
        return all.Length == 0 ? null : all.Length > 2000 ? all[..2000] : all;
    }

    [GeneratedRegex("pass|pwd|secret|token|pepper|hash|otp|credential|cookie", RegexOptions.IgnoreCase)]
    private static partial Regex Secret();
}
