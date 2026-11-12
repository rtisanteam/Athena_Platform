-- Table: Workbooks_Evidence  v1.0  A file or data upload against a workbook question, and how it was validated
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [WorkbooksID] nvarchar(20) NOT NULL,
    [Workbooks_QuestionsID] nvarchar(20) NULL,
    [ReportsID] nvarchar(20) NULL,
    [FileName] varchar(255) NOT NULL,
    [StorageURI] varchar(1000) NULL,
    [MimeType] varchar(100) NULL,
    [FileSizeBytes] bigint NULL,
    [FileHash] varchar(64) NULL,                        -- SHA-256: proves which file was used
    [ReportGeneratedDate] datetime NULL,
    [UploadedBy] varchar(60) NULL,
    [UploadedDate] datetime NULL,
    [IsWithinAgeLimit] bit NULL,
    [ValidationStatusID] nvarchar(20) NULL,             -- ValidationStatus: Pending | Valid | Rejected
    [ValidatedBy] varchar(60) NULL,
    [ValidatedDate] datetime NULL,
    [ValidationComments] nvarchar(2000) NULL,
    [ImportRunID] varchar(50) NULL,                     -- the Data Harvester run that loaded it
    [RowsProcessed] int NULL,
    [Summary] nvarchar(max) NULL,
    [OverallRisk] varchar(20) NULL,
    [Parameters] nvarchar(max) NULL,
    [TaskQID] bigint NULL,
{@AuditColumns}
);
