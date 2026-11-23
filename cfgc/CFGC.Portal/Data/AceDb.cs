using System.Data;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CFGC.Portal.Data;

/// <summary>Database access for the interactive portal. Every call opens a connection, runs Session_Resume (which loads
/// the session into SESSION_CONTEXT, so the Portal_ views and procedure checks know who is asking), then runs the query.
/// SQL text uses {S} for the session's schema, e.g. "select * from {S}.Portal_Users".</summary>
public sealed class AceDb(AceConnections connections, UserSession session)
{
    public UserSession Session => session;

    public Task<List<T>> QueryAsync<T>(string sql, object? args = null) =>
        RunAsync(async c => (await c.QueryAsync<T>(Sql(sql), args)).AsList());

    public Task<T?> FirstAsync<T>(string sql, object? args = null) =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<T>(Sql(sql), args));

    public Task<int> CountAsync(string sql, object? args = null) =>
        RunAsync(c => c.ExecuteScalarAsync<int>(Sql(sql), args));

    /// <summary>Run a procedure in the session's schema and return its first result set.</summary>
    public Task<List<T>> ProcAsync<T>(string procedure, object? args = null) =>
        RunAsync(async c => (await c.QueryAsync<T>(Proc(procedure), args, commandType: CommandType.StoredProcedure)).AsList());

    /// <summary>Run a long procedure (e.g. a Data Harvester import or check) with its own timeout, in seconds.</summary>
    public Task<List<T>> ProcAsync<T>(string procedure, object? args, int timeoutSeconds) =>
        RunAsync(async c => (await c.QueryAsync<T>(Proc(procedure), args, commandType: CommandType.StoredProcedure, commandTimeout: timeoutSeconds)).AsList());

    /// <summary>A user-defined table type in the session's schema, for a table-valued parameter.</summary>
    public string TypeName(string name) => $"[{Schema}].[{name}]";

    /// <summary>The schema queries and procedures run in: the new engine's (Portal:EngineSchema) when set, else the session's.</summary>
    private string Schema => connections.EngineSchema ?? session.Schema;

    /// <summary>Run a procedure in the session's schema, ignoring any rows it returns.</summary>
    public Task ProcAsync(string procedure, object? args = null) =>
        RunAsync(c => c.ExecuteAsync(Proc(procedure), args, commandType: CommandType.StoredProcedure));

    /// <summary>Load the session (and the header) without running anything else.</summary>
    public Task<PortalHeader?> HeaderAsync() =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<PortalHeader>(Sql("select * from {S}.Portal_Header")));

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
}
