-- Table: Workbooks_Answer_Options  v1.0  The answers offered for a workbook question (a snapshot, or the workbook's own)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbooks_QuestionsID] nvarchar(20) NOT NULL,
    [Playbooks_Answer_OptionsID] nvarchar(20) NULL,
    [OptionKey] varchar(40) NOT NULL,
    [DimensionID] nvarchar(20) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [AnswerText] nvarchar(500) NOT NULL,
    [AnswerValue] varchar(100) NULL,
    [KeywordsID] nvarchar(20) NULL,
    [Score] decimal(8,2) NULL,
    [RiskLevelID] nvarchar(20) NULL,
    [RequiresComment] bit NOT NULL DEFAULT (0),
    [RequiresEvidence] bit NOT NULL DEFAULT (0),
    [IsFailCondition] bit NOT NULL DEFAULT (0),
    [TriggersAction] bit NOT NULL DEFAULT (0),
    [IsLocal] bit NOT NULL DEFAULT (0),
{@AuditColumns}
);
