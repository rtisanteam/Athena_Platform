-- Table: Playbooks_Answers  v2.0  The answers a question offers, each with its score and risk
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [AnswerKey] varchar(40) NOT NULL,                   -- stable through copies and versions
    [AnswerOrder] int NOT NULL DEFAULT (0),
    [AnswerFormal] nvarchar(500) NOT NULL,              -- e.g. Show template
    [Answer] nvarchar(500) NULL,                        -- the plain wording, e.g. I need a template
    [Description] nvarchar(1000) NULL,                  -- e.g. Link to a template for the imports
    [Score] decimal(8,2) NULL,
    [RiskLevelID] nvarchar(20) NULL,                    -- RiskLevel
    [RequiresComment] bit NOT NULL DEFAULT (0),
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ChangedInVersion] varchar(10) NULL,
{@AuditColumns}
);
