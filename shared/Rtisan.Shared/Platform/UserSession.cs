using Microsoft.Extensions.Options;

namespace Rtisan.Shared.Platform;

/// <summary>The signed-in session for one browser tab (Blazor circuit). The token itself lives in an HttpOnly cookie
/// and is handed to the circuit once, when it starts.</summary>
public sealed class UserSession(IOptions<PortalProduct> product)
{
    private readonly PortalProduct product = product.Value;

    public string? Token { get; private set; }
    public string Schema { get; private set; } = product.Value.DefaultSchema;

    /// <summary>The per-screen "Show all" toggle while a persona is on. Reset on every navigation.</summary>
    public bool ShowAll { get; set; }

    /// <summary>What the database said on the last Session_Resume.</summary>
    public ResumeResult? Current { get; private set; }

    public bool IsSignedIn => Current is not null;
    public bool IsPortalAdmin => Current?.SignedInRole == "PortalAdmin";
    public bool IsOrgAdmin => Current?.Role is "OrgAdmin" or "PortalAdmin" || Current?.AccessLevel == "Full";
    public bool PersonaOn => Current is { PersonaAvailable: true };
    public bool CanEdit => Current is { IsPersona: false } && Current.AccessLevel != "ReadOnly";

    public void Start(string? token, string? schema)
    {
        Token = string.IsNullOrWhiteSpace(token) ? null : token;
        var wanted = string.IsNullOrWhiteSpace(schema) ? product.DefaultSchema : schema;
        // a schema cookie that is not this product's is ignored (the token is then checked in the default schema,
        // where it will not be found)
        try { Schema = SchemaName.Check(wanted); }
        catch (InvalidOperationException) { Schema = product.DefaultSchema; }
        if (product.IsOwnSchema is { } own && !own(Schema)) Schema = product.DefaultSchema;
    }

    public void Apply(ResumeResult? result) => Current = result;
}
