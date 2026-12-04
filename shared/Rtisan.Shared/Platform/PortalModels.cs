namespace Rtisan.Shared.Platform;

// Rows every portal reads: the session, the header and record notes. Property names match the column names of the
// Portal_ views and procedures, so Dapper maps them directly.

public sealed class ResumeResult
{
    public string? UsersID { get; set; }
    public string? UserID { get; set; }
    public string? Role { get; set; }
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? AccessLevel { get; set; }
    public DateTime? SessionExpires { get; set; }
    public bool IsPersona { get; set; }
    public bool ShowAll { get; set; }
    public string? SignedInUserID { get; set; }
    public string? SignedInRole { get; set; }
    public bool PersonaAvailable { get; set; }
}

public sealed class PortalHeader
{
    public string? ProductName { get; set; }
    public string? Tagline { get; set; }
    public string? LogoPath { get; set; }
    public string? ActiveUser { get; set; }
    public string? ActiveUserID { get; set; }
    public string? ActiveOrganisation { get; set; }
    /// <summary>The active organisation's type (QwikWins: Admin, Wayfinder, Community, Client), where the portal gives it.</summary>
    public string? ActiveOrganisationType { get; set; }
    /// <summary>The organisation at the top of the active one's tree (e.g. John Elford, for his community), and its logo:
    /// shown at the foot of the sidebar.</summary>
    public string? OwnerOrganisation { get; set; }
    public string? OwnerLogoPath { get; set; }
    public string? ActiveRole { get; set; }
    public string? AccessLevel { get; set; }
    public string? SignedInUser { get; set; }
    public string? SignedInUserID { get; set; }
    public string? SignedInOrganisation { get; set; }
    public string? SignedInRole { get; set; }
    public bool IsPersona { get; set; }
    public bool ShowAll { get; set; }
}

public sealed class RecordNotesRow
{
    public string? RecordType { get; set; }
    public string? RecordID { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
}

/// <summary>The signed-in person and the view they see (Portal_Me): Simple (their actions) or Detailed (the whole portal),
/// their own choice (Users.uViewMode) or by role (Rab, 4 Dec 2026).</summary>
public sealed class PortalMe
{
    public string? UsersID { get; set; }
    public string? FirstName { get; set; }
    public string? FullName { get; set; }
    public string? Role { get; set; }
    public bool IsAdmin { get; set; }
    public string ViewMode { get; set; } = "Detailed";
    public bool ViewChosen { get; set; }
    public bool IsSimple => ViewMode == "Simple";
}
