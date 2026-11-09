namespace CFGC.Portal.Data;

// Rows from the database. Property names match the column names of the Portal_ views and procedures, so Dapper maps
// them directly; columns a screen does not need are simply left out.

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
    public string? ActiveRole { get; set; }
    public string? AccessLevel { get; set; }
    public string? SignedInUser { get; set; }
    public string? SignedInUserID { get; set; }
    public string? SignedInOrganisation { get; set; }
    public string? SignedInRole { get; set; }
    public bool IsPersona { get; set; }
    public bool ShowAll { get; set; }
}

public sealed class OrganisationRow
{
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? OrgType { get; set; }
    public string? ParentOrganisation { get; set; }
    public string? Status { get; set; }
    public string? oAddress1 { get; set; }
    public string? oPostCode { get; set; }
    public string? oCountry { get; set; }
    public string? oEmail { get; set; }
    public string? oWebsite { get; set; }
    public int? Users { get; set; }
    public string? Admins { get; set; }
    public int? Groups { get; set; }
    public int? Clients { get; set; }
    public string? LoginCode { get; set; }
}

public sealed class UserRow
{
    public string? UsersID { get; set; }
    public string? FullName { get; set; }
    public string? uFirstName { get; set; }
    public string? uMiddleName { get; set; }
    public string? uLastName { get; set; }
    public string? JobTitle { get; set; }
    public string? Email { get; set; }
    public string? Status { get; set; }
    public string? Groups { get; set; }
    public string? Role { get; set; }
    public string? UserID { get; set; }
}

public sealed class LoginRow
{
    public string? LoginsID { get; set; }
    public string? LoginAccount { get; set; }
    public string? UsersID { get; set; }
    public string? UserName { get; set; }
    public string? Email { get; set; }
    public string? Role { get; set; }
    public bool? IsActive { get; set; }
    public bool? HasPassword { get; set; }
    public bool? IsLocked { get; set; }
    public DateTime? LastLogin { get; set; }
    public DateTime? PasswordExpiresOn { get; set; }
    public bool? PasswordExpired { get; set; }
    public bool? TwoFactorRequired { get; set; }
}

public sealed class GroupRow
{
    public string? GroupsID { get; set; }
    public string? GroupName { get; set; }
    public string? Description { get; set; }
    public int? Members { get; set; }
    public string? Responsible { get; set; }
    public string? Accountable { get; set; }
}

public sealed class TaskQRow
{
    public long TaskQID { get; set; }
    public string? TaskType { get; set; }
    public string? Description { get; set; }
    public string? Status { get; set; }
    public DateTime? Requested { get; set; }
    public DateTime? Finished { get; set; }
    public int? Attempts { get; set; }
    public string? Worker { get; set; }
    public string? LastError { get; set; }
}

public sealed class ChoiceKeyword
{
    public string? Category { get; set; }
    public string? Value { get; set; }
    public string? Label { get; set; }
    public int? SortOrder { get; set; }
}

// ---------------------------------------------------------------------------- organisation tree (script 39)

public sealed class OrgTreeRow
{
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? LoginCode { get; set; }
    public string? OrgType { get; set; }
    public string? ReportsInto { get; set; }
    public int Level { get; set; }
    public string? Account { get; set; }
    public string? Path { get; set; }
    public int Children { get; set; }
    public int Descendants { get; set; }
    public int Users { get; set; }
    public string? AccessLevel { get; set; }
    public string? Via { get; set; }
}

// ---------------------------------------------------------------------------- admin screens (6.11.2.002)

public sealed class MemberRow
{
    public string? GroupsID { get; set; }
    public string? GroupName { get; set; }
    public string? UsersID { get; set; }
    public string? RACI { get; set; }
    public string? RACIRole { get; set; }
}

public sealed class SignInRow
{
    public string? LoginsID { get; set; }
    public string? LoginAccount { get; set; }
    public string? UsersID { get; set; }
    public bool? IsActive { get; set; }
    public bool? HasPassword { get; set; }
    public bool? IsLocked { get; set; }
    public DateTime? LoginLockedUntil { get; set; }
    public int? LoginFailedAttempts { get; set; }
    public DateTime? LastLogin { get; set; }
    public DateTime? PasswordChanged { get; set; }
    public DateTime? PasswordExpiresOn { get; set; }
    public bool? PasswordExpired { get; set; }
    public bool? MustChangePassword { get; set; }
    public DateTime? Last2FA { get; set; }
    public DateTime? TwoFactorDueOn { get; set; }
    public bool? Force2FA { get; set; }
}

public sealed class OrgSettingsRow
{
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? LoginCode { get; set; }
    public string? OrgType { get; set; }
    public string? ReportsInto { get; set; }
    public string? Address1 { get; set; }
    public string? Address2 { get; set; }
    public string? Town { get; set; }
    public string? County { get; set; }
    public string? PostCode { get; set; }
    public string? Country { get; set; }
    public string? Email { get; set; }
    public string? Website { get; set; }
    public string? Notes { get; set; }
    public string? LogoPath { get; set; }
    public int PasswordExpiryDays { get; set; }
    public int TwoFactorDays { get; set; }
    public bool Force2FA { get; set; }
}

// ---------------------------------------------------------------------------- record notes (script 41)

public sealed class RecordNotesRow
{
    public string? RecordType { get; set; }
    public string? RecordID { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
}