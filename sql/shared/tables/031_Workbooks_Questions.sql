-- Table: Workbooks_Questions  v1.0  Each question in a workbook (a snapshot of the playbook's) and its current answer
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [WorkbooksID] nvarchar(20) NOT NULL,
    [Playbooks_QuestionsID] nvarchar(20) NULL,          -- empty for a question added in this workbook
    [QuestionKey] varchar(40) NOT NULL,
    [SourceHash] varbinary(32) NULL,                    -- the playbook question when copied (sync spots changes)
    [SectionKey] varchar(40) NULL,
    [SectionCode] varchar(50) NULL,
    [SectionName] varchar(200) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [ParentQuestionKey] varchar(40) NULL,
    [Reference] varchar(50) NULL,
    [Code] varchar(50) NULL,
    [Title] varchar(200) NULL,
    [Question] nvarchar(2000) NOT NULL,
    [QuestionPlain] nvarchar(2000) NULL,
    [Guidance] nvarchar(max) NULL,
    [AnswerTypeID] nvarchar(20) NOT NULL,
    [Unit] varchar(20) NULL,
    [DirectionID] nvarchar(20) NULL,
    [PassValue] decimal(18,2) NULL,
    [WarnValue] decimal(18,2) NULL,
    [MinValue] decimal(18,2) NULL,
    [MaxValue] decimal(18,2) NULL,
    [Weighting] decimal(8,2) NOT NULL DEFAULT (1),
    [MaxScore] decimal(8,2) NOT NULL DEFAULT (100),
    [PassScore] decimal(8,2) NULL,
    [AllowNA] bit NOT NULL DEFAULT (0),
    [CommentRequired] bit NOT NULL DEFAULT (0),
    [EvidenceRequired] bit NOT NULL DEFAULT (0),
    [ImpactID] nvarchar(20) NULL,
    [RiskStatement] nvarchar(1000) NULL,
    [IsLocal] bit NOT NULL DEFAULT (0),
    [IsApplicable] bit NOT NULL DEFAULT (1),
    [NotApplicableReason] varchar(1000) NULL,
    [AdminOnly] bit NOT NULL DEFAULT (0),               -- excluded in the playbook: only Org Admins see it
    [NeedsReview] bit NOT NULL DEFAULT (0),             -- the playbook changed it after it was answered (sync)
    [GroupsID] nvarchar(20) NULL,
    [Workbooks_Answer_OptionsID] nvarchar(20) NULL,     -- the answer chosen
    [AnswerText] nvarchar(500) NULL,                    -- as it was when answered
    [Score] decimal(8,2) NULL,                          -- as it was when answered
    [ResultID] nvarchar(20) NULL,                       -- Pass | Warn | Fail (numbers)
    [TextValue] nvarchar(max) NULL,
    [NumberValue] decimal(18,4) NULL,
    [DateValue] datetime NULL,
    [Comment] nvarchar(4000) NULL,
    [ResponseStatusID] nvarchar(20) NULL,               -- ResponseStatus
    [AnsweredBy] varchar(60) NULL,
    [AnsweredDate] datetime NULL,
    [ReviewedBy] varchar(60) NULL,
    [ReviewedDate] datetime NULL,
    [ReviewerComment] nvarchar(2000) NULL,
{@AuditColumns}
);
