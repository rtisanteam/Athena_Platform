-- Table: Playbooks_Questions  v2.2  A playbook's questions (with the answer given, in a workbook)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [QuestionKey] varchar(40) NOT NULL,                 -- the same through every copy and version: what sync matches on
    [SectionName] nvarchar(100) NULL,                   -- pick one the playbook already uses, or type a new one
    [DisplayOrder] int NOT NULL DEFAULT (0),            -- 10, 20, 30 ... (room to insert)
    [QuestionNumber] varchar(20) NULL,                  -- shown: 1, 1.1, 2.1.a
    [Title] nvarchar(200) NULL,                         -- its short name, e.g. Policies for information security
    [QuestionFormal] nvarchar(1000) NOT NULL,           -- the formal wording
    [Question] nvarchar(1000) NULL,                     -- the plain wording
    [Guidance] nvarchar(max) NULL,
    [RequirementBasisID] nvarchar(20) NULL,             -- RequirementBasis: Explicit requirement | Implied requirement | Good practice
    [RequirementText] nvarchar(1000) NULL,              -- what the standard requires, in our own words (paraphrased, never quoted)
    [WhyItMatters] nvarchar(1000) NULL,                 -- why it matters, in one line
    [Weighting] decimal(8,2) NOT NULL DEFAULT (1),      -- its share of the playbook's score
    [ImpactID] nvarchar(20) NULL,                       -- Impact: Low | Medium | High, if not met
    [RiskStatement] nvarchar(500) NULL,
    [CommentRequired] bit NOT NULL DEFAULT (0),
    [ResponsibleGroup] nvarchar(100) NULL,              -- RACI groups: Configure puts the organisation's own people into them
    [AccountableGroup] nvarchar(100) NULL,
    [ConsultedGroup] nvarchar(200) NULL,
    [InformedGroup] nvarchar(200) NULL,
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ExclusionReason] nvarchar(500) NULL,
    [ChangedInVersion] varchar(10) NULL,                -- the version it last changed in (filter to see a version's changes)
    [AnswersID] nvarchar(20) NULL,                      -- workbook: the answer chosen (Playbooks_Answers)
    [Comment] nvarchar(2000) NULL,                      -- workbook
    [AnsweredBy] varchar(60) NULL,
    [AnsweredDate] datetime NULL,
    [Score] decimal(8,2) NULL,                          -- workbook: from the answer, or the upload's score rule
    [RiskLevelID] nvarchar(20) NULL,                    -- workbook: RiskLevel
    [ResponseStatusID] nvarchar(20) NULL,               -- workbook: ResponseStatus
{@AuditColumns}
);
