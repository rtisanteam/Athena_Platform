using System.Reflection;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Options;

namespace QWS.Portal.Data;

public sealed class PortalOptions
{
    /// <summary>Schema holding the organisation directory (Directory_Resolve). Standard clients live here too.</summary>
    public string DirectorySchema { get; set; } = "QWS";

    /// <summary>Development only: show the 2FA code on the sign-in page until email sending is built.</summary>
    public bool ShowTwoFactorCodeOnScreen { get; set; }
}

/// <summary>Connection strings and schema-name checking. The portal connection must use Application Name=QwikWins Portal,
/// which the database treats as the portal; the worker uses its own name so it is not treated as the portal.</summary>
public sealed partial class AceConnections
{
    public string Portal { get; }
    public string Worker { get; }
    public string DirectorySchema { get; }

    public AceConnections(IConfiguration config, IOptions<PortalOptions> options)
    {
        Portal = config.GetConnectionString("Portal") ?? throw new InvalidOperationException("ConnectionStrings:Portal is not set.");
        Worker = config.GetConnectionString("Worker") ?? Portal.Replace("QwikWins Portal", "QwikWins Worker");
        DirectorySchema = CheckSchema(options.Value.DirectorySchema);

        if (!new SqlConnectionStringBuilder(Portal).ApplicationName.Equals("QwikWins Portal", StringComparison.Ordinal))
            throw new InvalidOperationException("The Portal connection string must include Application Name=QwikWins Portal.");
    }

    /// <summary>Schema names come from the database directory, but are still checked before going into SQL text.</summary>
    public static string CheckSchema(string? schema) =>
        schema is not null && SchemaPattern().IsMatch(schema) ? schema : throw new InvalidOperationException($"Invalid schema name '{schema}'.");

    [GeneratedRegex("^[A-Za-z][A-Za-z0-9_]{1,30}$")]
    private static partial Regex SchemaPattern();
}

public sealed class AppInfo
{
    public static AppInfo Current { get; } = new();

    public string Version { get; } =
        typeof(AppInfo).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "dev";
}

/// <summary>A message from the database meant for the user (RAISERROR in a procedure).</summary>
public sealed class AceUserException(string message) : Exception(message);

/// <summary>The session token is missing, ended or timed out.</summary>
public sealed class SessionExpiredException() : Exception("Your session has ended. Please sign in again.");
