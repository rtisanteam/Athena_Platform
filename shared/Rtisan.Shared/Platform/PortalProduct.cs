using System.Text.RegularExpressions;

namespace Rtisan.Shared.Platform;

/// <summary>What makes a portal a particular product. Each portal registers one (AddRtisanShared); the shared screens
/// read it instead of naming a product, so a difference between products is a setting, not a copy of the code.</summary>
public sealed class PortalProduct
{
    /// <summary>The product's name as people see it, e.g. "Athena-CE", "CFGC", "QwikWins" (page titles).</summary>
    public string Name { get; set; } = "Rtisan";

    /// <summary>Who the Store serves, e.g. "Athena-CE", "Cash for Growth Club", "QwikWins" (the Store's subtitle).</summary>
    public string CommunityName { get; set; } = "Rtisan";

    /// <summary>The schema a session belongs to when none is given, e.g. ACE, CFG, QWS.</summary>
    public string DefaultSchema { get; set; } = "ACE";

    /// <summary>Whether a schema named by the session cookie belongs to this product. Null = any valid schema name
    /// (Athena-CE's premium schemas). CFGC accepts only its own, so another product's cookie is ignored.</summary>
    public Func<string, bool>? IsOwnSchema { get; set; }

    /// <summary>The portal's session cookies (HttpOnly), e.g. ace_session / ace_schema. Read by the shared endpoints that
    /// are not part of a Blazor circuit (support pictures), so they can check who is asking.</summary>
    public string TokenCookie { get; set; } = "session";
    public string SchemaCookie { get; set; } = "schema";
}

/// <summary>What the shared database access needs from a portal's connection settings.</summary>
public interface IPortalConnections
{
    /// <summary>The portal's connection string (its Application Name is how the database knows it is the portal).</summary>
    string Portal { get; }

    /// <summary>When set, every query and procedure runs in this schema instead of the session's (CFGC: the restructured
    /// engine in CFGC while sign-in stays in CFG). Null for the other products.</summary>
    string? EngineSchema { get; }
}

/// <summary>Schema names come from the database or a cookie, so they are checked before going into SQL text.</summary>
public static partial class SchemaName
{
    public static string Check(string? schema) =>
        schema is not null && Pattern().IsMatch(schema) ? schema : throw new InvalidOperationException($"Invalid schema name '{schema}'.");

    [GeneratedRegex("^[A-Za-z][A-Za-z0-9_]{1,30}$")]
    private static partial Regex Pattern();
}

/// <summary>A message from the database meant for the user (RAISERROR in a procedure).</summary>
public sealed class AceUserException(string message) : Exception(message);

/// <summary>The session token is missing, ended or timed out.</summary>
public sealed class SessionExpiredException() : Exception("Your session has ended. Please sign in again.");
