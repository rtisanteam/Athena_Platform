-- Table: Playbooks_Questions  v1.0  The requirement: a question, control or area of risk, how it is answered and scored
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [Playbooks_SectionsID] nvarchar(20) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [QuestionKey] varchar(40) NOT NULL,                 -- stable across copies and versions (sync matches on it)
    [ParentQuestionsID] nvarchar(20) NULL,              -- a key question under a document question
    [Reference] varchar(50) NULL,                       -- control reference, e.g. A.5.17
    [Code] varchar(50) NULL,                            -- question code, e.g. SEC-PWD-001
    [Title] varchar(200) NULL,
    [Question] nvarchar(2000) NOT NULL,
    [QuestionPlain] nvarchar(2000) NULL,
    [Guidance] nvarchar(max) NULL,
    [AnswerTypeID] nvarchar(20) NOT NULL,               -- AnswerType keyword
    [Unit] varchar(20) NULL,
    [DirectionID] nvarchar(20) NULL,                    -- Direction: Higher | Lower is better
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
    [ImpactID] nvarchar(20) NULL,                       -- Impact: Low | Medium | High (executive summary)
    [RiskStatement] nvarchar(1000) NULL,
    [DefaultGroupName] varchar(60) NULL,                -- the team it goes to
    [IsIncluded] bit NOT NULL DEFAULT (1),              -- the playlist
    [ExclusionReason] varchar(1000) NULL,
    [InclusionBasis] varchar(200) NULL,                 -- Statement of Applicability
    [InclusionJustification] varchar(1000) NULL,
    [IsLocal] bit NOT NULL DEFAULT (0),
{@AuditColumns}
);
