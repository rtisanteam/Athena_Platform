namespace Rtisan.Shared.Playbooks;

// The restructured playbook engine (CFGC and ACE schemas): Store, Library and Workbook use the same tables. These rows come
// from the Portal_ views of sql/cfgc/code (30-34) and the result of Playbook_Manage.

/// <summary>A playbook the signed-in organisation may see (Portal_Playbooks): a Store entry, a Library playbook or a Workbook.</summary>
public sealed class PbPlaybook
{
    public string PlaybooksID { get; set; } = "";
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? Level { get; set; }                 // Store | Library | Workbook
    public string? ShortName { get; set; }
    public string? DisplayName { get; set; }
    public string? Title { get; set; }
    public string? Description { get; set; }
    public string? Summary { get; set; }
    public string? Version { get; set; }
    public int VersionMajor { get; set; }
    public int VersionMinor { get; set; }
    public string? PlaybookType { get; set; }          // Configure | Customise | ComingSoon
    public string? PublishStatus { get; set; }         // Draft | Submitted | Rejected | Published | OnHold | Superseded | Retired
    public string? SourcePlaybooksID { get; set; }
    public string? StorePlaybooksID { get; set; }
    public string? PreviousVersionID { get; set; }
    public string? PublisherOrganisationsID { get; set; }
    public string? Publisher { get; set; }
    public bool IsCustomised { get; set; }
    public bool IsReadOnly { get; set; }
    public DateTime? SubmittedDate { get; set; }
    public string? SubmittedBy { get; set; }
    public DateTime? ReviewedDate { get; set; }
    public string? ReviewedBy { get; set; }
    public string? ReviewReason { get; set; }
    public DateTime? PublishedDate { get; set; }
    public decimal Price { get; set; }
    public string? Currency { get; set; }
    public DateTime? DueDate { get; set; }
    public bool IsLive { get; set; }
    public DateTime? StartedDate { get; set; }
    public string? Notes_History { get; set; }        // the journal: every action and note, newest first
    public DateTime? CompletedDate { get; set; }
    public decimal? ScorePct { get; set; }
    public string? RiskLevel { get; set; }
    public int Questions { get; set; }
    public int Rules { get; set; }
    public DateTime? Created { get; set; }
    public string? CreatedBy { get; set; }
    public string? CreatedByName { get; set; }
    /// <summary>A workbook's last action: the latest of it changing and any answer given in it (Portal_Playbooks 1.1).</summary>
    public DateTime? LastActionDate { get; set; }
    public string? LastActionBy { get; set; }
    public string? LastActionByName { get; set; }
    public bool IsMine { get; set; }
    public bool IsPublisher { get; set; }
    public bool IsStoreOwner { get; set; }
    public bool InMyLibrary { get; set; }
    public string? NewerVersionID { get; set; }
    /// <summary>Some of its questions are copied from another playbook and keep the link (Playbook_Sync).</summary>
    public bool HasLinks { get; set; }
    /// <summary>A workbook filled with generated sample answers (Workbook_SampleData): not real data.</summary>
    public bool IsSample { get; set; }
    /// <summary>Assessment (a checklist), or a QwikWins Course, Form or Check.</summary>
    public string? PlaybookKind { get; set; }
    /// <summary>PerPerson: each person takes it in a session of their own (Courses and apps), instead of one set of answers.</summary>
    public string? RunMode { get; set; }
    public bool IsPerPerson => RunMode == "PerPerson";

    /// <summary>What it shows in a list: Draft, Submitted, Published ...; a downloaded Library playbook shows how it may be used.</summary>
    public string Status => PublishStatus switch
    {
        null when Level == "Library" && StorePlaybooksID is not null => IsCustomised ? "Customised" : "Configured",
        null when Level == "Workbook" => StartedDate is null ? "Not started" : CompletedDate is null ? "In progress" : "Complete",
        null => "Draft",
        "OnHold" => "On hold",
        _ => PublishStatus
    };
    public string TypeText => PlaybookType switch { "Configure" => "Configure only", "Customise" => "Customise", "ComingSoon" => "Coming soon", _ => "" };
}

/// <summary>One row of a playbook's content (Portal_Playbook_Content): a question, one of its answers, and one item that answer asks for.</summary>
public sealed class PbContent
{
    public string PlaybooksID { get; set; } = "";
    public string Playbooks_QuestionsID { get; set; } = "";
    public string? SectionName { get; set; }
    public int DisplayOrder { get; set; }
    public string? QuestionNumber { get; set; }
    public string? QuestionTitle { get; set; }         // its short name, e.g. Policies for information security
    public string? RequirementBasis { get; set; }      // Explicit requirement | Implied requirement | Good practice
    public string? RequirementText { get; set; }       // what the standard requires, paraphrased
    public string? WhyItMatters { get; set; }
    public string? ConsultedGroup { get; set; }
    public string? InformedGroup { get; set; }
    public string? QuestionFormal { get; set; }
    public string? Question { get; set; }
    public string? Guidance { get; set; }
    public string? ResponsibleGroup { get; set; }
    public string? AccountableGroup { get; set; }
    public bool QuestionIncluded { get; set; }
    public string? QuestionChangedIn { get; set; }
    /// <summary>Copied from another playbook: its name, the source question and the version copied (Playbook_Sync).</summary>
    public string? LinkSource { get; set; }
    public string? LinkKey { get; set; }
    public string? LinkVersion { get; set; }
    /// <summary>A workbook: the answer was proposed from another workbook, to be confirmed (Workbook_Prefill).</summary>
    public string? ProposedFrom { get; set; }
    /// <summary>The requirements of other standards this one maps to, e.g. "ISO 27001 A.8.5 (partly), Cyber Essentials E8 (partly)".</summary>
    public string? MapsTo { get; set; }
    public string? Playbooks_AnswersID { get; set; }
    public int? AnswerOrder { get; set; }
    public string? AnswerFormal { get; set; }
    public string? Answer { get; set; }
    public string? AnswerDescription { get; set; }
    public decimal? AnswerScore { get; set; }
    public string? AnswerRisk { get; set; }
    public string? Playbooks_AnswerDataID { get; set; }
    public int? DataOrder { get; set; }
    public string? Prompt { get; set; }
    public string? DataName { get; set; }
    public string? ResponseType { get; set; }
    public bool? IsRequired { get; set; }
    public string? HelpText { get; set; }
    public string? LinkUrl { get; set; }
    public string? Options { get; set; }               // a Choice item: the options, separated by |
    public int? Rules { get; set; }
    // a workbook: what has been given
    public string? ChosenAnswerID { get; set; }        // the answer chosen for the question
    public string? QuestionAnsweredBy { get; set; }
    public DateTime? QuestionAnsweredDate { get; set; }
    public decimal? QuestionScore { get; set; }
    public string? ResponseStatus { get; set; }        // Not started | Answered ...
    public string? DataSetKind { get; set; }           // an Upload item: the kind of file (Transactions, Supplier ...)
    public string? ValueText { get; set; }
    public decimal? ValueNumber { get; set; }
    public DateTime? ValueDate { get; set; }
    public string? UploadID { get; set; }
    public string? StorageURI { get; set; }          // an uploaded document (an Upload item with no kind of file): where it is kept
    public string? DataAnsweredBy { get; set; }
    public DateTime? DataAnsweredDate { get; set; }
}

/// <summary>A rule as people read it (Portal_Playbook_Rules): field names, not keys.</summary>
public sealed class PbRule
{
    public string Playbooks_RulesID { get; set; } = "";
    public string PlaybooksID { get; set; } = "";
    public string? Upload { get; set; }
    public int RuleOrder { get; set; }
    public string? RuleKey { get; set; }
    public string? Kind { get; set; }                  // Field | Check | Duplicate | Calculation | Band | Score
    public string? Name { get; set; }
    public string? Description { get; set; }
    public string? SourceRef { get; set; }
    public string? Requirement { get; set; }
    public bool AllowEmpty { get; set; }

    public string? ResultType { get; set; }
    public int? MaxLength { get; set; }
    public string? Mode { get; set; }
    public string? Formula { get; set; }
    public string? KeyFields { get; set; }
    public string? Lines { get; set; }
    public string? Action { get; set; }
    public decimal? Score { get; set; }
    public string? RiskLevel { get; set; }
    public int? RiskValue { get; set; }                // Check: the risk value of a failed row (0-100)
    public int? MaxRiskValue { get; set; }             // Check: the highest risk value its lines can give
    public string? Message { get; set; }
    public bool IsIncluded { get; set; }
    public bool IsMandatory { get; set; }              // Must have: can never be excluded
    public string? ExclusionReason { get; set; }
    public string? ChangedInVersion { get; set; }
    public string? Notes_History { get; set; }
}

/// <summary>Who downloaded a Store entry and how many workbooks each runs (Portal_Store_Usage).</summary>
public sealed class PbUsage
{
    public string StorePlaybooksID { get; set; } = "";
    public string? ShortName { get; set; }
    public string? Version { get; set; }
    public string? Publisher { get; set; }
    public string? Organisation { get; set; }
    public int Downloads { get; set; }
    public DateTime? FirstDownload { get; set; }
    public DateTime? LastDownload { get; set; }
    public int Customised { get; set; }
    public int InUse { get; set; }
    public int Workbooks { get; set; }
}

/// <summary>A submission to the Store and its decision (Portal_Store_Submissions).</summary>
public sealed class PbSubmission
{
    public string StorePlaybooksID { get; set; } = "";
    public string? LibraryPlaybooksID { get; set; }
    public string? ShortName { get; set; }
    public string? Version { get; set; }
    public string? Publisher { get; set; }
    public string? PlaybookType { get; set; }
    public string? Decision { get; set; }
    public DateTime? SubmittedDate { get; set; }
    public string? SubmittedBy { get; set; }
    public DateTime? ReviewedDate { get; set; }
    public string? ReviewedBy { get; set; }
    public string? ReviewReason { get; set; }
    public long SubmissionNo { get; set; }
}

/// <summary>A rule another rule uses, or that uses it (Playbook_Edit RULEDEPENDANTS): Direction UsedBy | Uses.</summary>
public sealed class PbRuleLink
{
    public string? Direction { get; set; }
    public string? RuleKey { get; set; }
    public string? Name { get; set; }
    public string? Kind { get; set; }
    public bool IsIncluded { get; set; }
}

/// <summary>A screen's instructions (Screen_Instructions): what you are looking at, and what you can do.</summary>
public sealed class ScreenInstructionRow
{
    public string Screen_InstructionsID { get; set; } = "";
    public string ScreenKey { get; set; } = "";
    public string? ScreenName { get; set; }
    public string? LookingAt { get; set; }
    public string? WhatYouCanDo { get; set; }
    public bool IsShown { get; set; } = true;
    public string? Notes_History { get; set; }
    public DateTime? Modified { get; set; }
    public string? ModifiedBy { get; set; }
}
