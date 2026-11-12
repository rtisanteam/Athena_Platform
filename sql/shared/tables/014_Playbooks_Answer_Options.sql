-- Table: Playbooks_Answer_Options  v1.0  The permitted answers to a question, with their scores
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [OptionKey] varchar(40) NOT NULL,                   -- stable across copies and versions
    [DimensionID] nvarchar(20) NULL,                    -- AnswerDimension (Likelihood, Impact for a Risk answer); empty = the answer
    [SortOrder] int NOT NULL DEFAULT (0),
    [AnswerText] nvarchar(500) NOT NULL,
    [AnswerValue] varchar(100) NULL,
    [KeywordsID] nvarchar(20) NULL,                     -- from a standard answer set (ResponseSet_*)
    [Score] decimal(8,2) NULL,
    [RiskLevelID] nvarchar(20) NULL,                    -- RiskLevel: Low | Medium | High | Critical
    [RequiresComment] bit NOT NULL DEFAULT (0),
    [RequiresEvidence] bit NOT NULL DEFAULT (0),
    [IsFailCondition] bit NOT NULL DEFAULT (0),
    [TriggersAction] bit NOT NULL DEFAULT (0),
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [IsLocal] bit NOT NULL DEFAULT (0),
{@AuditColumns}
);
