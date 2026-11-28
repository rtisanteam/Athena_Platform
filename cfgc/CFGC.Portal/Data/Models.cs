namespace CFGC.Portal.Data;

// Rows from the database. Property names match the column names of the Portal_ views and procedures, so Dapper maps
// them directly; columns a screen does not need are simply left out.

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
    /// <summary>CFGC Administration (the Portal Admins; no clients below it).</summary>
    public bool IsAdminOrg { get; set; }
    /// <summary>The app admin organisation (Cash for Growth Club): its clients are the organisations at the top of their own trees.</summary>
    public bool IsAppAdminOrg { get; set; }
    /// <summary>A client of the organisation the session is working in.</summary>
    public bool IsClient { get; set; }
    public bool IsOperator => IsAdminOrg || IsAppAdminOrg;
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
// ---------------------------------------------------------------------------- playbooks (scripts 20 to 23)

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
    public int? Workbooks { get; set; }
    public DateTime? Created { get; set; }
    public DateTime? Retired { get; set; }
    public string? RetiredReason { get; set; }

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
    public string? PlaybooksID { get; set; }
    public string? Playbooks_AnswerDataID { get; set; }
    public string? PlayBooks_CollectionID { get; set; }
    public string? CollectionTitle { get; set; }
    public DateTime? StartDate { get; set; }
    public DateTime? DueDate { get; set; }
    public DateTime? CompletionDate { get; set; }
    public int? TotalQuestions { get; set; }
    public int? CompletedQuestions { get; set; }
    public decimal? ProgressPct { get; set; }
    public string? WorkbookState { get; set; }

    public string CollectionName => CollectionNames.Name(Organisation, CollectionTitle, PlaybookName);
    public string Standard => CollectionNames.Standard(PlaybookName, PlaybookVersion);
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
    public string? AnswerComment { get; set; }
    public string? AnsweredBy { get; set; }
    public DateTime? AnsweredDate { get; set; }
    public bool? IsAnswered { get; set; }
    public string? AssignedGroup { get; set; }
    public string? ResponsibleUsers { get; set; }
    public string? AccountableUser { get; set; }
    public string? SuggestedResponsible { get; set; }
    public string? SuggestedAccountable { get; set; }
}

public sealed class ChoiceRow
{
    public string? Workbooks_AssignmentsID { get; set; }
    public string? Choice { get; set; }
    public string? Label { get; set; }
    public int? SortOrder { get; set; }
    public decimal? Score { get; set; }
    public bool? RequiresDetail { get; set; }
    public string? ResponseSet { get; set; }
    public bool? IsCurrentAnswer { get; set; }
}

public sealed class RuleRow
{
    public string? Workbooks_AssignmentsID { get; set; }
    public string? Reference { get; set; }
    public string AnswerType { get; set; } = "Choice";      // Choice | Number | Document | Text | Date | Action | Review
    public string? Unit { get; set; }
    public string? Direction { get; set; }
    public decimal? PassValue { get; set; }
    public decimal? WarnValue { get; set; }
    public decimal? MinValue { get; set; }
    public decimal? MaxValue { get; set; }
    public string? Impact { get; set; }
    public string? TargetText { get; set; }
    public decimal? AnswerNumber { get; set; }
    public string? AnswerResult { get; set; }
    public string? AnswerFileName { get; set; }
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
}

/// <summary>A library question's rule: the kind of answer, unit, targets and impact (Portal_Library_Rules).</summary>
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

public sealed class LibraryRow
{
    public string? Playbooks_LibraryID { get; set; }
    public string? Playbook { get; set; }
    public string? Version { get; set; }
    public int? Questions { get; set; }
    public int? Sections { get; set; }
    public int? Collections { get; set; }
}

// ---------------------------------------------------------------------------- the Data Harvester, read only (script 23)

public sealed class DataValidationRow
{
    public string? ReportType { get; set; }
    public string? FileKind { get; set; }           // Transactions, Supplier ...
    public DateTime? ProcessDate { get; set; }
    public string? Step { get; set; }
    public string? RuleCode { get; set; }
    public string? RuleName { get; set; }
    public string? OnDetection { get; set; }
    public int? RowsCounted { get; set; }
    public string? Comments { get; set; }
    public int? SortOrder { get; set; }
    public int? RowsLoaded { get; set; }
    public DateTime? LoadedDate { get; set; }
}

public sealed class DataColumnRow
{
    public string? SourceFileName { get; set; }
    public int? SourceColumnNumber { get; set; }
    public string? SourceColumnName { get; set; }
    public string? Field { get; set; }
    public string? FieldType { get; set; }
}

// ---------------------------------------------------------------------------- client data uploads (sql/cfg/28, sql/cfg/code)

public sealed class DataSetRow
{
    public string? OrganisationsID { get; set; }
    public string? Organisation { get; set; }
    public string? ReportOwner { get; set; }
    public string? ReportType { get; set; }
    public string? FileKind { get; set; }           // Transactions, Supplier ...
    public string? FieldSeparator { get; set; }
    public int HeaderLine { get; set; } = 1;
    public int CodePage { get; set; } = 850;
    public string? Data_SetsID { get; set; }
    public string? CheckName { get; set; }          // a file check (Tools > Check a file); null = the organisation's own data set
    public string? CheckPlaybookID { get; set; }
    public bool IsCheck { get; set; }
}

/// <summary>A file check (Portal_Data_Checks): its own data set, the workbook whose rules it uses, and its file.</summary>
public sealed class DataCheckRow
{
    public string? Data_SetsID { get; set; }
    public string? CheckName { get; set; }
    public string? FileKind { get; set; }
    public string? ReportType { get; set; }
    public string? CheckPlaybookID { get; set; }
    public string? WorkbookName { get; set; }
    public DateTime? Created { get; set; }
    public string? CreatedBy { get; set; }
    public string? Notes_History { get; set; }
    public string? Data_UploadsID { get; set; }
    public string? SourceFileName { get; set; }
    public DateTime? DataDate { get; set; }
    public string? UploadStatus { get; set; }
    public int? RowsImported { get; set; }
    public int? RowsLoaded { get; set; }
    public DateTime? UploadedDate { get; set; }
    public string? UploadedBy { get; set; }
    public int Files { get; set; }
}

public sealed class DataUploadRow
{
    public string? Data_UploadsID { get; set; }
    public string? WorkbooksID { get; set; }
    public string? WorkBookName { get; set; }
    public string? PlaybooksID { get; set; }
    public string? Playbooks_AnswerDataID { get; set; }
    public string? ReportType { get; set; }
    public string? FileKind { get; set; }           // Transactions, Supplier ...
    public string? SourceFileName { get; set; }
    public string? StorageURI { get; set; }
    public string? FileFormat { get; set; }
    public string? Workbooks_QuestionsID { get; set; }
    public DateTime? DataDate { get; set; }
    public DateTime? FileDate { get; set; }
    public string? ColumnIssues { get; set; }
    public DateTime? PeriodStart { get; set; }
    public DateTime? PeriodEnd { get; set; }
    public int? LinesStaged { get; set; }
    public int? RowsImported { get; set; }
    public string? UploadStatus { get; set; }
    public string? Message { get; set; }
    public string? UploadedBy { get; set; }
    public DateTime? UploadedDate { get; set; }
    public int Overrides { get; set; }
    /// <summary>The later upload (same file name or data date) that replaces this one when it is loaded.</summary>
    public string? SupersededByID { get; set; }
    public string? SupersededByFile { get; set; }
    public DateTime? SupersededByDate { get; set; }
    /// <summary>When the replacement was loaded (the status is then Superseded).</summary>
    public DateTime? SupersededDate { get; set; }
    /// <summary>Rows set aside (out of the checks) while the replacement is checked.</summary>
    public int? RowsHeld { get; set; }
    public int? RowsLoaded { get; set; }
    public DateTime? LoadedDate { get; set; }
    /// <summary>The earlier uploads this one replaces (or replaced).</summary>
    public string? Replaces { get; set; }
    /// <summary>Its rows are in the data being checked (imported, not set aside, rejected or superseded).</summary>
    public bool IsLive { get; set; }
    public bool IsReadOnly => UploadStatus is "Loaded" or "Superseded" or "Rejected";
}

/// <summary>One step in an uploaded file's history (Portal_Data_Upload_Events).</summary>
public sealed class UploadEventRow
{
    public string? Data_UploadsID { get; set; }
    public DateTime EventDate { get; set; }
    public string? EventBy { get; set; }
    public string? EventType { get; set; }
    public string? Detail { get; set; }
    public int? RowCount { get; set; }
}

public sealed class ColumnMapRow
{
    public string? DataKey { get; set; }
    public string? ColumnType { get; set; }
    public int? SourceColumnNumber { get; set; }
    public string? SourceColumnName { get; set; }
    public string? DHRAWColumnName { get; set; }
    public int? ForDataHub { get; set; }
    public string? DesiredTitle { get; set; }
    public string? DesiredType { get; set; }
    public int? DesiredLength { get; set; }
    public string? DeDuplicateField { get; set; }
    public string? LoadIfNotNULL { get; set; }
    public string? ForHubAutoDetect { get; set; }
    public string? SourceColumnHeader { get; set; }
    public string? SourceColumnAliases { get; set; }
    public bool IsSystem { get; set; }
    public bool Load { get => ForDataHub == 1; set => ForDataHub = value ? 1 : 0; }
    /// <summary>When, and by whom, the loaded column's store field was confirmed (tab 3); null = not confirmed yet.</summary>
    public DateTime? MapConfirmed { get; set; }
    public string? MapConfirmedBy { get; set; }
    /// <summary>On the screen: the store field is confirmed (saved as MapConfirmed).</summary>
    public bool Confirmed { get; set; }
    /// <summary>On the screen: the column is being added to the store as a new field (ADD this FIELD), not matched to one.</summary>
    public bool Adding { get; set; }
    public ColumnMapRow Copy() => (ColumnMapRow)MemberwiseClone();
}

/// <summary>A column of an uploaded file (Portal_Data_Upload_Columns) and the field it feeds.</summary>
public sealed class UploadColumnRow
{
    public string? Data_UploadsID { get; set; }
    public int FilePosition { get; set; }
    public string? HeaderText { get; set; }
    public string? ColumnKey { get; set; }
    public int? MaxLength { get; set; }
    public string? Samples { get; set; }
    public string? MatchType { get; set; }
    public string? DataKey { get; set; }
    public string? FieldTitle { get; set; }
    public int? FieldNumber { get; set; }
}

public sealed class DataLoadRow
{
    public string? ReportType { get; set; }
    public int? RowsLoaded { get; set; }
    public DateTime? LoadedDate { get; set; }
}

/// <summary>A field the workbook's upload asks for (Playbooks_Rules, kind Field): the column map's columns are matched to it by name.</summary>
public sealed class WorkbookFieldRow
{
    public string Name { get; set; } = "";
    public bool IsMandatory { get; set; }
    public bool AllowEmpty { get; set; }
    public string? AnswerDataId { get; set; }
    public string? DataSetKind { get; set; }
}

/// <summary>The processed data (CFG.Data_Process STATUS, and what RUN returns): the workbook's calculations on the loaded data.</summary>
public sealed class DataProcessRow
{
    public string? ReportType { get; set; }
    public bool IsProcessed { get; set; }
    public DateTime? ProcessedDate { get; set; }
    public string? ProcessedBy { get; set; }
    public long? RowsProcessed { get; set; }
    /// <summary>The one date the whole data set was aged to: the latest data date of the files loaded.</summary>
    public DateTime? AgeingDate { get; set; }
    /// <summary>The date the next run would age to (the latest data date loaded now).</summary>
    public DateTime? NextAgeingDate { get; set; }
    public string? FieldsNotFound { get; set; }
    public string? CalcsFailed { get; set; }
    public int? Seconds { get; set; }
    public DateTime? LastLoadedDate { get; set; }
    /// <summary>A file was loaded after the last processing: process again.</summary>
    public bool Stale { get; set; }
}

public sealed class DataRowRow
{
    public int? RawRowID { get; set; }
    public string? SourceFileName { get; set; }
    public int? SourceRowNumber { get; set; }
    public string? DataValidationStatus { get; set; }
    public string? DataValidation { get; set; }
    public string? Invoice_Number { get; set; }
    public string? CustomerID { get; set; }
    public string? Customer_Name { get; set; }
    public string? Country { get; set; }
    public string? Region { get; set; }
    public string? Invoice_Currency { get; set; }
    public string? Invoice_Value { get; set; }
    public string? Invoice_Date { get; set; }
    public string? Due_Date { get; set; }
    public string? Payment_Date { get; set; }
    public string? Terms_of_Payment { get; set; }
    public string? Payment_Method { get; set; }
}

// ---------------------------------------------------------------------------- app settings (sql/cfg/24, CFGC Administration only)

public sealed class AppSettingRow
{
    public string? App_SettingsID { get; set; }
    public string? Area { get; set; }
    public string? SettingKey { get; set; }
    public string? Label { get; set; }
    public string? Description { get; set; }
    public string ValueType { get; set; } = "Text";
    public string? Choices { get; set; }
    public string? Value { get; set; }
    public bool HasSecret { get; set; }
    public DateTime? SecretSet { get; set; }
    public string? SecretSetBy { get; set; }
    public int SortOrder { get; set; }
    public DateTime? Modified { get; set; }
    public string? ModifiedBy { get; set; }
}
