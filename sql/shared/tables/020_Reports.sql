-- Table: Reports  v1.0  An evidence or data report definition: what to provide, from where, how old, what it must contain
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportKey] varchar(40) NOT NULL,                   -- stable across versions
    [Version] varchar(20) NOT NULL DEFAULT (`1.0`),
    [StateID] nvarchar(20) NOT NULL,                    -- PlaybookState
    [PreviousVersionID] nvarchar(20) NULL,
    [Code] varchar(50) NULL,                            -- DIR-001
    [Name] varchar(200) NOT NULL,
    [Description] nvarchar(max) NULL,
    [SourceSystem] varchar(100) NULL,                   -- Entra ID, Sage, ...
    [ReportTypeID] nvarchar(20) NULL,                   -- ReportType: CSV | XLSX | PDF | DOCX | Screenshot | API
    [Instructions] nvarchar(max) NULL,                  -- how to get it
    [MaxAgeDays] int NULL,
    [MinAgeDays] int NULL,
    [MaxFileSizeMB] int NULL,
    [AllowedExtensions] varchar(200) NULL,              -- csv,xlsx
    [ContainsPersonalData] bit NOT NULL DEFAULT (0),
    [ContainsSensitiveData] bit NOT NULL DEFAULT (0),
    [ValidationInstructions] nvarchar(max) NULL,        -- what the reviewer checks
    [ExampleFileName] varchar(255) NULL,
    [ProcessTaskType] varchar(50) NULL,                 -- automatic analysis (task queue), e.g. the AD password age check
{@AuditColumns}
);
