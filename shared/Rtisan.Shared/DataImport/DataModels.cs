namespace Rtisan.Shared.DataImport;

// The data import's rows (moved from CFGC.Portal.Data.Models, 28 Nov 2026, so every portal can use the data import)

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
    public string? ReportRisk { get; set; }        // a report with risk checks: its risk band (the Score rule), e.g. Critical
    public int? MaxRisk { get; set; }
    public int? FindingRows { get; set; }          // rows with at least one finding
    public string? PersonalFields { get; set; }    // the personal-data fields, | separated (anonymised for non-administrators)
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

public sealed class DataChoice
{
    public string? Category { get; set; }
    public string? Value { get; set; }
    public string? Label { get; set; }
    public int? SortOrder { get; set; }
}
