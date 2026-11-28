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

    /// <summary>The component that handles an Upload item when a workbook is answered (CFGC: the Data Harvester import), or
    /// null when the product has none (the item then says uploads are not available here). It is given
    /// <see cref="WorkbookUploadContext"/> as its <c>Context</c> parameter.</summary>
    public Type? UploadComponent { get; set; }

    /// <summary>The kind of file an Upload item with none is taken as: Transactions (CFGC: every upload is a data file), or
    /// null (Athena-CE): an item with no kind of file is a document (a policy), kept on the answer as it is (DocumentUpload).</summary>
    public string? DefaultFileKind { get; set; } = "Transactions";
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

/// <summary>What a portal's upload component (<see cref="PortalProduct.UploadComponent"/>) is given for one Upload item.</summary>
public sealed record WorkbookUploadContext(
    string PlaybookId,          // the workbook
    string AnswerDataId,        // the Upload item
    string FileKind,            // Transactions, Supplier ... (each kind has its own data set)
    string Prompt,              // e.g. Upload the file
    DateTime? DataDate,         // the data date of the file in hand (the answer's Date item); the upload asks for it once a file is chosen
    string? UploadId,           // the last file uploaded on this item
    bool CanEdit,
    Func<Task> Changed);        // call after an upload so the page reloads the workbook
