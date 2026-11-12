namespace AthenaCE.Portal.Data;

// ---------------------------------------------------------------------------- playbook engine v2 (sql/shared, Portal_ views in module 15)

/// <summary>A library (store) playbook: Portal_Library.</summary>
public sealed class LibraryEntry
{
    public string? PlaybooksID { get; set; }
    public string? Name { get; set; }
    public string? DisplayName { get; set; }
    public string? Description { get; set; }
    public string? StandardName { get; set; }
    public string? StandardVersion { get; set; }
    public string? Version { get; set; }
    public string? State { get; set; }
    public string? Publisher { get; set; }
    public int Sections { get; set; }
    public int Questions { get; set; }
    public string? Summary { get; set; }
    public string? Listing { get; set; }
    public decimal? DownloadPrice { get; set; }
    public string? Currency { get; set; }
    public DateTime? Published { get; set; }
    public bool IsMine { get; set; }
    public string? MyCopyID { get; set; }
    public int Downloads { get; set; }
    public bool IsFree => (DownloadPrice ?? 0) == 0;
}

/// <summary>A playbook in the organisation's collection: Portal_Playbooks.</summary>
public sealed class PlaybookRow
{
    public string? PlaybooksID { get; set; }
    public string? Kind { get; set; }
    public string? State { get; set; }
    public string? Name { get; set; }
    public string? Title { get; set; }
    public string? DisplayName { get; set; }
    public string? Description { get; set; }
    public string? StandardName { get; set; }
    public string? Version { get; set; }
    public string? PreviousVersionID { get; set; }
    public string? SourcePlaybooksID { get; set; }
    public string? SourceName { get; set; }
    public string? OriginPlaybooksID { get; set; }
    public string? Publisher { get; set; }
    public bool IsLocked { get; set; }
    public bool CanPublish { get; set; }
    public string? NewerVersionID { get; set; }
    public string? LatestSourceID { get; set; }
    public int Sections { get; set; }
    public int Questions { get; set; }
    public int Included { get; set; }
    public int Excluded { get; set; }
    public int Copies { get; set; }
    public int Workbooks { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
    public DateTime? Modified { get; set; }
    public bool CanUpgrade => SourcePlaybooksID is not null && LatestSourceID is not null && LatestSourceID != SourcePlaybooksID && NewerVersionID is null;
    public bool IsCurrent => State is "Draft" or "Published";
}

public sealed class PSectionRow
{
    public string? Playbooks_SectionsID { get; set; }
    public string? PlaybooksID { get; set; }
    public string? Code { get; set; }
    public string? Name { get; set; }
    public int SortOrder { get; set; }
    public bool IsIncluded { get; set; }
    public string? ExclusionReason { get; set; }
    public bool IsLocal { get; set; }
    public int Questions { get; set; }
    public string Label => string.IsNullOrEmpty(Code) ? Name ?? "" : $"{Code} {Name}";
}

/// <summary>A playbook question: Portal_Playbooks_Questions.</summary>
public sealed class PQuestionRow
{
    public string? Playbooks_QuestionsID { get; set; }
    public string? PlaybooksID { get; set; }
    public string? QuestionKey { get; set; }
    public string? Playbooks_SectionsID { get; set; }
    public string? SectionCode { get; set; }
    public string? SectionName { get; set; }
    public bool SectionIncluded { get; set; }
    public int SortOrder { get; set; }
    public string? Reference { get; set; }
    public string? Code { get; set; }
    public string? Title { get; set; }
    public string? Question { get; set; }
    public string? QuestionPlain { get; set; }
    public string? Guidance { get; set; }
    public string? AnswerType { get; set; }
    public string? Unit { get; set; }
    public string? Direction { get; set; }
    public decimal? PassValue { get; set; }
    public decimal? WarnValue { get; set; }
    public decimal? MinValue { get; set; }
    public decimal? MaxValue { get; set; }
    public decimal Weighting { get; set; }
    public decimal MaxScore { get; set; }
    public bool AllowNA { get; set; }
    public bool CommentRequired { get; set; }
    public bool EvidenceRequired { get; set; }
    public string? Impact { get; set; }
    public string? RiskStatement { get; set; }
    public string? DefaultGroupName { get; set; }
    public bool IsIncluded { get; set; }
    public bool IsIncludedNow { get; set; }
    public string? ExclusionReason { get; set; }
    public string? InclusionBasis { get; set; }
    public string? InclusionJustification { get; set; }
    public bool IsLocal { get; set; }
    public string? Categories { get; set; }
    public string? Responsible { get; set; }
    public string? Accountable { get; set; }
    public string? Consulted { get; set; }
    public string? Informed { get; set; }
    public int Answers { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
    public string SectionLabel => string.IsNullOrEmpty(SectionCode) ? SectionName ?? "" : $"{SectionCode} {SectionName}";
    public string IncludedText => IsIncludedNow ? "Yes" : "No";
    public string OwnText => IsLocal ? "Own" : "";
}

public sealed class POptionRow
{
    public string? Playbooks_Answer_OptionsID { get; set; }
    public string? Playbooks_QuestionsID { get; set; }
    public string? Dimension { get; set; }
    public int SortOrder { get; set; }
    public string? AnswerText { get; set; }
    public string? AnswerValue { get; set; }
    public decimal? Score { get; set; }
    public string? RiskLevel { get; set; }
    public bool RequiresComment { get; set; }
    public bool RequiresEvidence { get; set; }
    public bool IsIncluded { get; set; }
    public bool IsLocal { get; set; }
}

public sealed class PReportRow
{
    public string? Playbooks_QuestionsID { get; set; }
    public string? ReportsID { get; set; }
    public string? Code { get; set; }
    public string? Name { get; set; }
    public string? Description { get; set; }
    public bool IsRequired { get; set; }
    public string? ReportType { get; set; }
    public int? MaxAgeDays { get; set; }
}

/// <summary>A workbook: Portal_Workbooks_V2.</summary>
public sealed class WorkbookV2Row
{
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public string? Description { get; set; }
    public string? PlaybooksID { get; set; }
    public string? PlaybookName { get; set; }
    public string? PlaybookLibraryName { get; set; }
    public string? PlaybookVersion { get; set; }
    public string? NewerVersion { get; set; }
    public string? State { get; set; }
    public DateTime? StartDate { get; set; }
    public DateTime? DueDate { get; set; }
    public DateTime? CompletionDate { get; set; }
    public bool IsLive { get; set; }
    public DateTime? LastSynced { get; set; }
    public int? TotalQuestions { get; set; }
    public int? CompletedQuestions { get; set; }
    public decimal? ProgressPct { get; set; }
    public decimal? ScorePct { get; set; }
    public bool HasRisks { get; set; }
    public int NeedsReview { get; set; }
    public int AdminOnly { get; set; }
    public string? Status { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
}

/// <summary>A workbook question and its answer: Portal_Workbook_Questions.</summary>
public sealed class WQuestionRow
{
    public string? Workbooks_QuestionsID { get; set; }
    public string? WorkbooksID { get; set; }
    public string? QuestionKey { get; set; }
    public string? SectionCode { get; set; }
    public string? SectionName { get; set; }
    public int SortOrder { get; set; }
    public string? Reference { get; set; }
    public string? Title { get; set; }
    public string? Question { get; set; }
    public string? QuestionPlain { get; set; }
    public string? Guidance { get; set; }
    public string? AnswerType { get; set; }
    public string? Unit { get; set; }
    public string? Direction { get; set; }
    public decimal? PassValue { get; set; }
    public decimal? WarnValue { get; set; }
    public decimal MaxScore { get; set; }
    public bool CommentRequired { get; set; }
    public bool EvidenceRequired { get; set; }
    public string? Impact { get; set; }
    public string? RiskStatement { get; set; }
    public bool IsLocal { get; set; }
    public bool IsApplicable { get; set; }
    public string? NotApplicableReason { get; set; }
    public bool AdminOnly { get; set; }
    public bool NeedsReview { get; set; }
    public string? GroupName { get; set; }
    public string? Workbooks_Answer_OptionsID { get; set; }
    public string? AnswerText { get; set; }
    public decimal? Score { get; set; }
    public string? Result { get; set; }
    public string? TextValue { get; set; }
    public decimal? NumberValue { get; set; }
    public DateTime? DateValue { get; set; }
    public string? Comment { get; set; }
    public string? ResponseStatus { get; set; }
    public bool IsAnswered { get; set; }
    public string? RiskLevel { get; set; }
    public string? AnsweredBy { get; set; }
    public DateTime? AnsweredDate { get; set; }
    public string? ReviewedBy { get; set; }
    public DateTime? ReviewedDate { get; set; }
    public string? ReviewerComment { get; set; }
    public string? ValuesJson { get; set; }
    public int Evidence { get; set; }
    public string? Responsible { get; set; }
    public string? Accountable { get; set; }
    public string? Notes { get; set; }
    public string? Notes_History { get; set; }
    public string SectionLabel => string.IsNullOrEmpty(SectionCode) ? SectionName ?? "Questions" : $"{SectionCode} {SectionName}";
    public string Heading => string.IsNullOrWhiteSpace(Title) ? Question ?? "" : Title;
}

public sealed class WOptionRow
{
    public string? Workbooks_Answer_OptionsID { get; set; }
    public string? Workbooks_QuestionsID { get; set; }
    public string? Dimension { get; set; }
    public int SortOrder { get; set; }
    public string? AnswerText { get; set; }
    public string? AnswerValue { get; set; }
    public decimal? Score { get; set; }
    public string? RiskLevel { get; set; }
    public bool RequiresComment { get; set; }
}

/// <summary>A risk in a workbook: Portal_Workbook_Risks.</summary>
public sealed class WRiskRow
{
    public string? Workbooks_QuestionsID { get; set; }
    public string? WorkbooksID { get; set; }
    public string? Reference { get; set; }
    public string? Title { get; set; }
    public string? Question { get; set; }
    public string? SectionName { get; set; }
    public int SortOrder { get; set; }
    public bool IsLocal { get; set; }
    public bool IsApplicable { get; set; }
    public bool AdminOnly { get; set; }
    public string? Impact { get; set; }
    public string? Comment { get; set; }
    public bool IsAnswered { get; set; }
    public int? InherentLikelihood { get; set; }
    public int? InherentImpact { get; set; }
    public int? ResidualLikelihood { get; set; }
    public int? ResidualImpact { get; set; }
    public string? Owner { get; set; }
    public string? Treatment { get; set; }
    public DateTime? NextReview { get; set; }
    public string? Rating { get; set; }
    public decimal? Score { get; set; }
    public DateTime? LastReviewed { get; set; }
    public int Reviews { get; set; }
    public int? InherentScore => InherentLikelihood * InherentImpact;
    public int? ResidualScore => ResidualLikelihood * ResidualImpact;
    public string? InherentRating => RiskRatings.For(InherentScore);
    public string? ResidualRating => RiskRatings.For(ResidualScore);
    public bool ReviewOverdue => IsApplicable && NextReview is { } d && d.Date < DateTime.Today;
    public string Name => string.IsNullOrWhiteSpace(Title) ? Question ?? "" : Title;
}

public sealed class WReviewRow
{
    public string? Workbooks_ReviewsID { get; set; }
    public string? Workbooks_QuestionsID { get; set; }
    public string? Reference { get; set; }
    public string? Title { get; set; }
    public DateTime? ReviewDate { get; set; }
    public string? ReviewedBy { get; set; }
    public decimal? Score { get; set; }
    public string? Rating { get; set; }
    public string? State { get; set; }
    public string? ReviewNote { get; set; }
    public DateTime? NextReview { get; set; }
}

public sealed class WEvidenceRow
{
    public string? Workbooks_EvidenceID { get; set; }
    public string? Workbooks_QuestionsID { get; set; }
    public string? Reference { get; set; }
    public string? Report { get; set; }
    public string? FileName { get; set; }
    public string? FileHash { get; set; }
    public DateTime? ReportGeneratedDate { get; set; }
    public string? UploadedBy { get; set; }
    public DateTime? UploadedDate { get; set; }
    public bool? IsWithinAgeLimit { get; set; }
    public string? ValidationStatus { get; set; }
    public string? ValidatedBy { get; set; }
    public string? ValidationComments { get; set; }
}

public sealed class SyncRow
{
    public string? Action { get; set; }
    public string? Reference { get; set; }
    public string? Title { get; set; }
    public string? Detail { get; set; }
    public bool Applied { get; set; }
    public string? ToVersion { get; set; }
}

public static class RiskRatings
{
    /// <summary>Likelihood x impact (1 - 25): 1-4 Low, 5-9 Medium, 10-16 High, 20-25 Critical.</summary>
    public static string? For(int? score) => score switch { null => null, >= 20 => "Critical", >= 10 => "High", >= 5 => "Medium", _ => "Low" };
    public static readonly string[] Likelihood = ["", "Rare", "Unlikely", "Possible", "Likely", "Almost certain"];
    public static readonly string[] Impact = ["", "Negligible", "Minor", "Moderate", "Major", "Severe"];
}
