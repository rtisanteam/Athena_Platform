namespace AthenaCE.Portal.Data;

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

public sealed class OrgAccess
{
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? LoginCode { get; set; }
    public string? AccessLevel { get; set; }
    public string? Via { get; set; }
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
    public int? CollectionQuestions { get; set; }
    public int? OpenWorkbookQuestions { get; set; }
}

public sealed class CollectionRow
{
    public string? Organisation { get; set; }
    public string? Playbooks_CollectionID { get; set; }
    public string? Title { get; set; }
    public string? PlaybookName { get; set; }
    public string? Version { get; set; }
    public string? Playbooks_LibraryID { get; set; }
    public string? Description { get; set; }
    public int? Questions { get; set; }
    public int? UnassignedQuestions { get; set; }
    public int? Workbooks { get; set; }
    public DateTime? Created { get; set; }
    public DateTime? Retired { get; set; }
    public string? RetiredReason { get; set; }
    public decimal? ChargePerWorkbook { get; set; }
    public bool? NewVersionAvailable { get; set; }

    public string DisplayName => CollectionNames.Name(Organisation, Title, PlaybookName);
    public string Standard => CollectionNames.Standard(PlaybookName, Version);
}

public sealed class WorkbookRow
{
    public string? Organisation { get; set; }
    public string? PlaybookName { get; set; }
    public string? PlaybookVersion { get; set; }
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public string? PlayBooks_CollectionID { get; set; }
    public string? CollectionTitle { get; set; }
    public DateTime? StartDate { get; set; }
    public DateTime? DueDate { get; set; }
    public DateTime? CompletionDate { get; set; }
    public int? TotalQuestions { get; set; }
    public int? CompletedQuestions { get; set; }
    public decimal? ProgressPct { get; set; }
    public string? WorkbookState { get; set; }
    public string? ExcludeFilter { get; set; }
    public string? ExclusionReason { get; set; }

    public string CollectionName => CollectionNames.Name(Organisation, CollectionTitle, PlaybookName);
    public string Standard => CollectionNames.Standard(PlaybookName, PlaybookVersion);
}

public sealed class EvidenceUploadRow
{
    public long EvidenceUploadID { get; set; }
    public string? WorkBookName { get; set; }
    public string? QuestionRef { get; set; }
    public string? EvidenceName { get; set; }
    public string? FileName { get; set; }
    public string? Status { get; set; }
    public string? Summary { get; set; }
    public decimal? OverallRisk { get; set; }
    public string? SubmittedBy { get; set; }
    public DateTime? Submitted { get; set; }
}

public sealed class PartnerAccessRow
{
    public string? Partner { get; set; }
    public string? Client { get; set; }
    public string? PersonName { get; set; }
    public string? UserID { get; set; }
    public string? AccessLevel { get; set; }
    public DateTime? Expires { get; set; }
    public string? GrantStatus { get; set; }
    public string? GrantedBy { get; set; }
    public DateTime? GrantedDate { get; set; }
}

public sealed class TaskRow
{
    public string? MemberName { get; set; }
    public string? RACI { get; set; }
    public string? RACIRole { get; set; }
    public string? GroupName { get; set; }
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public DateTime? DueDate { get; set; }
    public string? Workbooks_AssignmentsID { get; set; }
    public int? QuestionOrder { get; set; }
    public string? Reference { get; set; }
    public string? Section { get; set; }
    public string? Title { get; set; }
    public string? QuestionPlain { get; set; }
    public string? Answer { get; set; }
    public bool? IsAnswered { get; set; }
}

public sealed class AnswerRow
{
    public string? WorkbooksID { get; set; }
    public string? Workbooks_AssignmentsID { get; set; }
    public int? QuestionOrder { get; set; }
    public string? Reference { get; set; }
    public string? Section { get; set; }
    public string? Title { get; set; }
    public string? Question { get; set; }
    public string? QuestionPlain { get; set; }
    public string? Guidance { get; set; }
    public string? Answer { get; set; }
    public decimal? Score { get; set; }
    public string? EvidenceRequired { get; set; }
    public string? AnswerComment { get; set; }
    public string? Evidence { get; set; }
    public string? AnsweredBy { get; set; }
    public DateTime? AnsweredDate { get; set; }
    public bool? IsAnswered { get; set; }
    public string? AssignedGroup { get; set; }
    public string? ResponsibleUsers { get; set; }
    public string? AccountableUser { get; set; }
}

public sealed class ChoiceRow
{
    public string? Workbooks_AssignmentsID { get; set; }
    public string? Choice { get; set; }
    public string? Label { get; set; }
    public int? SortOrder { get; set; }
    public decimal? Score { get; set; }
    public bool? RequiresDetail { get; set; }
    public bool? IsCurrentAnswer { get; set; }
}

public sealed class SectionScoreRow
{
    public string? Section { get; set; }
    public string? SectionCode { get; set; }
    public int? SectionOrder { get; set; }
    public int? Questions { get; set; }
    public int? Answered { get; set; }
    public int? NotApplicable { get; set; }
    public decimal? ScorePct { get; set; }
    public decimal? AnsweredPct { get; set; }
}

public sealed class SoARow
{
    public int? ControlOrder { get; set; }
    public string? ControlRef { get; set; }
    public string? Control { get; set; }
    public string? Theme { get; set; }
    public string? Applicable { get; set; }
    public string? InclusionBasis { get; set; }
    public string? InclusionJustification { get; set; }
    public string? ExclusionJustification { get; set; }
    public string? ImplementationStatus { get; set; }
    public string? OwnerGroup { get; set; }
    public string? Responsible { get; set; }
}

public sealed class WorkbookEvidenceRow
{
    public string? Reference { get; set; }
    public string? Title { get; set; }
    public string? EvidenceName { get; set; }
    public string? Kind { get; set; }
    public bool? Required { get; set; }
    public int? Submissions { get; set; }
    public string? EvidenceStatus { get; set; }
    public decimal? LatestRisk { get; set; }
    public string? LatestSummary { get; set; }
}

public sealed class QuestionRow
{
    // collection and library questions share this shape
    public string? QuestionID { get; set; }
    public string? Section { get; set; }
    public string? SubSection { get; set; }
    public int? QuestionOrder { get; set; }
    public string? Reference { get; set; }
    public string? Question { get; set; }
    public string? QuestionPlain { get; set; }
    public string? Guidance { get; set; }
    public string? GroupName { get; set; }
    public string? Categories { get; set; }
    public string? Responsible { get; set; }
    public string? Accountable { get; set; }
    public string? Communicated { get; set; }
    public string? Informed { get; set; }
    public int? Answers { get; set; }
    public string? InclusionBasis { get; set; }
    public string? InclusionJustification { get; set; }
}

/// <summary>A risk in the register (Portal_Risk_Register, script 45): a workbook of the Risk Register playbook.</summary>
public sealed class RiskRow
{
    public string? WorkbooksID { get; set; }
    public string? RiskRef { get; set; }
    public string? Risk { get; set; }
    public string? Category { get; set; }
    public string? Description { get; set; }
    public string? Affects { get; set; }
    public string? AffectsDetail { get; set; }
    public string? CIA { get; set; }
    public string? Owner { get; set; }
    public string? OwnerRole { get; set; }
    public int? InherentLikelihood { get; set; }
    public int? InherentImpact { get; set; }
    public int? InherentScore { get; set; }
    public string? InherentRating { get; set; }
    public string? Controls { get; set; }
    public string? ControlsDetail { get; set; }
    public string? Treatment { get; set; }
    public string? TreatmentWhy { get; set; }
    public string? Actions { get; set; }
    public string? ActionsDetail { get; set; }
    public int? ResidualLikelihood { get; set; }
    public int? ResidualImpact { get; set; }
    public int? ResidualScore { get; set; }
    public string? ResidualRating { get; set; }
    public string? Acceptance { get; set; }
    public string? Status { get; set; }
    public string? Trend { get; set; }
    public string? Incidents { get; set; }
    public DateTime? Identified { get; set; }
    public DateTime? NextReview { get; set; }
    public bool ReviewOverdue { get; set; }
    public DateTime? LastReviewed { get; set; }
    public int Reviews { get; set; }
    public DateTime? LastAnswered { get; set; }
    public int? TotalQuestions { get; set; }
    public int? CompletedQuestions { get; set; }
    public decimal? ProgressPct { get; set; }

    public bool IsClosed => Status == "Closed";
    /// <summary>The rating that matters now: residual once assessed, otherwise inherent.</summary>
    public string? CurrentRating => ResidualRating ?? InherentRating;
    public int? CurrentScore => ResidualScore ?? InherentScore;
}

/// <summary>A recorded review of a risk (Portal_Risk_Reviews, script 45).</summary>
public sealed class RiskReviewRow
{
    public long ReviewID { get; set; }
    public string? WorkbooksID { get; set; }
    public string? Risk { get; set; }
    public DateTime? ReviewDate { get; set; }
    public string? ReviewedBy { get; set; }
    public int? InherentScore { get; set; }
    public string? InherentRating { get; set; }
    public int? ResidualScore { get; set; }
    public string? ResidualRating { get; set; }
    public string? Status { get; set; }
    public string? Treatment { get; set; }
    public string? Trend { get; set; }
    public DateTime? NextReview { get; set; }
    public string? Note { get; set; }
}

/// <summary>A library question's rule: the kind of answer, unit, targets and impact (Portal_Library_Rules, script 44).</summary>
public sealed class LibraryRuleRow
{
    public string? QuestionID { get; set; }
    public string? Reference { get; set; }
    public string? AnswerType { get; set; }
    public string? ParentReference { get; set; }
    public string? Unit { get; set; }
    public string? Direction { get; set; }
    public decimal? PassValue { get; set; }
    public decimal? WarnValue { get; set; }
    public decimal? MinValue { get; set; }
    public decimal? MaxValue { get; set; }
    public string? EvidenceType { get; set; }
    public string? Impact { get; set; }
    public string? RiskStatement { get; set; }
}

public sealed class ResponseRow
{
    public string? QuestionID { get; set; }
    public int? AnswerOrder { get; set; }
    public string? Answer { get; set; }
    public string? Label { get; set; }
    public decimal? Score { get; set; }
    public bool? RequiresDetail { get; set; }
    public string? ResponseSet { get; set; }
}

public sealed class StoreRow
{
    public string? Playbooks_LibraryID { get; set; }
    public string? Publisher { get; set; }
    public string? Name { get; set; }
    public string? Version { get; set; }
    public string? ListingStatus { get; set; }
    public bool? IsLatestVersion { get; set; }
    public string? Summary { get; set; }
    public string? Listing { get; set; }
    public decimal? DownloadPrice { get; set; }
    public decimal? ExecutionPrice { get; set; }
    public decimal? UpgradePrice { get; set; }
    public string? Currency { get; set; }
    public DateTime? Published { get; set; }
    public int? Questions { get; set; }
    public decimal? AverageRating { get; set; }
    public int? Ratings { get; set; }
    public int? Recommends { get; set; }
    public bool? IsMine { get; set; }
    public bool? YouHaveIt { get; set; }
    public bool? YouHaveOlderVersion { get; set; }
    public int? Downloads { get; set; }
    public int? Executions { get; set; }
    public decimal? Revenue { get; set; }
}

public sealed class ReviewRow
{
    public byte? Rating { get; set; }
    public bool? WouldRecommend { get; set; }
    public string? Comment { get; set; }
    public DateTime? Given { get; set; }
    public string? Reviewer { get; set; }
}

public sealed class NotificationRow
{
    public long NotificationID { get; set; }
    public string? Playbook { get; set; }
    public string? NewVersion { get; set; }
    public string? Playbooks_LibraryID { get; set; }
    public string? Message { get; set; }
    public string? Status { get; set; }
    public DateTime? Created { get; set; }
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

// ---------------------------------------------------------------------------- answer types (script 36)

public sealed class RuleRow
{
    public string? Workbooks_AssignmentsID { get; set; }
    public string? Reference { get; set; }
    public string AnswerType { get; set; } = "Choice";      // Choice | Number | Document
    public string? ParentReference { get; set; }
    public string? Unit { get; set; }
    public string? Direction { get; set; }
    public decimal? PassValue { get; set; }
    public decimal? WarnValue { get; set; }
    public decimal? MinValue { get; set; }
    public decimal? MaxValue { get; set; }
    public string? EvidenceType { get; set; }
    public string? EvidenceName { get; set; }
    public string? Impact { get; set; }
    public string? RiskStatement { get; set; }
    public string? TargetText { get; set; }
    public decimal? AnswerNumber { get; set; }
    public string? AnswerResult { get; set; }
    public string? AnswerFileName { get; set; }
}

// ---------------------------------------------------------------------------- reports (script 36)

public sealed class ReportSummaryRow
{
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public string? Organisation { get; set; }
    public string? Standard { get; set; }
    public string? CollectionTitle { get; set; }
    public DateTime? DueDate { get; set; }
    public int Questions { get; set; }
    public int Answered { get; set; }
    public int Missing { get; set; }
    public int Met { get; set; }
    public int PartlyMet { get; set; }
    public int NotMet { get; set; }
    public int NotApplicable { get; set; }
    public int HighRisks { get; set; }
    public int MediumRisks { get; set; }
    public int LowRisks { get; set; }
    public decimal CompletePct { get; set; }
    public decimal AchievedPct { get; set; }

    /// <summary>Red / Amber / Green on the % achieved so far.</summary>
    public string Rag => AchievedPct >= 80 ? "Green" : AchievedPct >= 50 ? "Amber" : "Red";
}

public sealed class GroupProgressRow
{
    public string? GroupName { get; set; }
    public int Questions { get; set; }
    public int Answered { get; set; }
    public int Missing { get; set; }
    public int Met { get; set; }
    public int PartlyMet { get; set; }
    public int NotMet { get; set; }
    public int NotApplicable { get; set; }
    public int HighRisks { get; set; }
    public decimal CompletePct { get; set; }
    public decimal? AchievedPct { get; set; }
}

public sealed class CategoryScoreRow
{
    public string? Category { get; set; }
    public int CategoryOrder { get; set; }
    public int Questions { get; set; }
    public int Answered { get; set; }
    public int Met { get; set; }
    public int NotMet { get; set; }
    public int Missing { get; set; }
    public decimal CompletePct { get; set; }
    public decimal AchievedPct { get; set; }
}

public sealed class ReportItemRow
{
    public string? Workbooks_AssignmentsID { get; set; }
    public string? WorkbooksID { get; set; }
    public int QuestionOrder { get; set; }
    public string? Reference { get; set; }
    public string? Section { get; set; }
    public string? Title { get; set; }
    public string? QuestionPlain { get; set; }
    public string? GroupName { get; set; }
    public string? Category { get; set; }
    public string? Answer { get; set; }
    public decimal? Score { get; set; }
    public string? AnswerComment { get; set; }
    public string? AnsweredBy { get; set; }
    public string? ResponsibleUsers { get; set; }
    public string? AccountableUser { get; set; }
    public string? Status { get; set; }
    public int StatusOrder { get; set; }
    public string? AnswerType { get; set; }
    public string? Unit { get; set; }
    public string? TargetText { get; set; }
    public decimal? AnswerNumber { get; set; }
    public string? AnswerFileName { get; set; }
    public string? Impact { get; set; }
    public string? RiskLevel { get; set; }
    public string? RiskStatement { get; set; }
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

public sealed class RollupRow
{
    public int Level { get; set; }
    public string? Path { get; set; }
    public string? Organisation { get; set; }
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public string? Standard { get; set; }
    public int Questions { get; set; }
    public int Answered { get; set; }
    public int HighRisks { get; set; }
    public decimal CompletePct { get; set; }
    public decimal AchievedPct { get; set; }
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
