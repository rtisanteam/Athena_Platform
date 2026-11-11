/*  20_CFG_playbooks_tables.sql  (CFGC 6.11.11.003 - the playbook engine: library, collections, workbooks)

    Athena-CE's playbook tables, generated from the ACE schema on 11 November 2026 and kept here as CFGC's own copy:
        Playbooks_Library (+ _Questions, _Categories, _Responses, _Workflows, _Question_Rules, _Catalog)  the master library
        Playbooks_Collection (+ _Questions, _Categories, _Responses, _Workflows)                           a client's selection
        Workbooks, Workbooks_Assignments                                                                    a client's playbook in action
    with Transactions_ archives and MasterTriggers. CFGC difference: a question's AnswerType can also be Text, Date, Action
    (a step the system runs) or Review (a result someone checks), as well as Choice, Number and Document.
    Safe to run again: existing tables are left alone.
*/
SET NOCOUNT ON;
GO
IF OBJECT_ID('CFG.Playbooks_Library') IS NULL BEGIN
CREATE TABLE CFG.[Playbooks_Library] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [Playbooks_LibraryID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [pbName] varchar(60) NOT NULL,
    [pbVersion] varchar(10) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbListingStatus] varchar(20) NULL CONSTRAINT [DF_Playbooks_Library_pbListingStatus] DEFAULT ('Published'),
    [pbSummary] varchar(400) NULL,
    [pbListing] nvarchar(max) NULL,
    [pbDownloadPrice] decimal(10,2) NULL CONSTRAINT [DF_Playbooks_Library_pbDownloadPrice] DEFAULT ((0)),
    [pbExecutionPrice] decimal(10,2) NULL CONSTRAINT [DF_Playbooks_Library_pbExecutionPrice] DEFAULT ((0)),
    [pbUpgradePrice] decimal(10,2) NULL CONSTRAINT [DF_Playbooks_Library_pbUpgradePrice] DEFAULT ((0)),
    [pbCurrency] char(3) NULL CONSTRAINT [DF_Playbooks_Library_pbCurrency] DEFAULT ('GBP'),
    [pbSourceCollectionID] nvarchar(20) NULL,
    [pbPublished] datetime NULL,
    [pbPublishedBy] varchar(60) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [pbName], [pbVersion])
);
END
GO

IF OBJECT_ID('CFG.Transactions_Playbooks_Library') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_Playbooks_Library] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [Playbooks_LibraryID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [pbName] varchar(60) NOT NULL,
    [pbVersion] varchar(10) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbListingStatus] varchar(20) NULL,
    [pbSummary] varchar(400) NULL,
    [pbListing] nvarchar(max) NULL,
    [pbDownloadPrice] decimal(10,2) NULL,
    [pbExecutionPrice] decimal(10,2) NULL,
    [pbUpgradePrice] decimal(10,2) NULL,
    [pbCurrency] char(3) NULL,
    [pbSourceCollectionID] nvarchar(20) NULL,
    [pbPublished] datetime NULL,
    [pbPublishedBy] varchar(60) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Library_Questions') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Library_Questions] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Library_QuestionsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [Playbooks_LibraryID] nvarchar(20) NOT NULL,
    [pbqSection] varchar(60) NOT NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQOrder] int NOT NULL,
    [pbqQNumber] varchar(10) NOT NULL,
    [pbqQuestion] varchar(400) NOT NULL,
    [pbqQuestionDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [pbqGroupName] varchar(60) NULL,
    CONSTRAINT [PK_PlayBooks_Library_Questions] PRIMARY KEY CLUSTERED ([Playbooks_LibraryID], [pbqSection], [pbqQOrder], [pbqQNumber], [pbqQuestion])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Library_Questions') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Library_Questions] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Library_QuestionsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [Playbooks_LibraryID] nvarchar(20) NULL,
    [pbqSection] varchar(60) NOT NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQOrder] int NOT NULL,
    [pbqQNumber] varchar(10) NOT NULL,
    [pbqQuestion] varchar(400) NOT NULL,
    [pbqQuestionDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [pbqGroupName] varchar(60) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Library_Questions_Categories') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Library_Questions_Categories] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Library_Questions_CategoriesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Library_QuestionsID] varchar(20) NOT NULL,
    [pbqcCategoryName] varchar(4000) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [PlayBooks_Library_QuestionsID])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Library_Questions_Categories') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Library_Questions_Categories] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Library_Questions_CategoriesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Library_QuestionsID] varchar(20) NOT NULL,
    [pbqcCategoryName] varchar(4000) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Library_Questions_Responses') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Library_Questions_Responses] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Library_Questions_ResponsesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [PlayBooks_Library_QuestionsID] nvarchar(20) NOT NULL,
    [pbqrOrder] int NOT NULL,
    [pbqrResponse] varchar(400) NOT NULL,
    [pbqrIsRequired] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqrScore] decimal(5,2) NULL,
    [pbqrKeywordsID] nvarchar(20) NULL,
    PRIMARY KEY CLUSTERED ([PlayBooks_Library_QuestionsID], [pbqrOrder], [pbqrResponse])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Library_Questions_Responses') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Library_Questions_Responses] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Library_Questions_ResponsesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [PlayBooks_Library_QuestionsID] nvarchar(20) NOT NULL,
    [pbqrOrder] int NOT NULL,
    [pbqrResponse] varchar(400) NOT NULL,
    [pbqrIsRequired] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqrScore] decimal(5,2) NULL,
    [pbqrKeywordsID] nvarchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Library_Questions_Workflows') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Library_Questions_Workflows] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Library_Questions_WorkflowsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Library_QuestionsID] varchar(20) NOT NULL,
    [pbqwResponsible] varchar(20) NOT NULL,
    [pbqwAccountable] varchar(400) NOT NULL,
    [pbqwCommunicated] varchar(20) NULL,
    [pbqwInformed] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    CONSTRAINT [PK_PlayBooks_Library_Questions_Workflows] PRIMARY KEY CLUSTERED ([OrganisationsID], [PlayBooks_Library_QuestionsID], [pbqwResponsible], [pbqwAccountable])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Library_Questions_Workflows') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Library_Questions_Workflows] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Library_Questions_WorkflowsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Library_QuestionsID] varchar(20) NOT NULL,
    [pbqwResponsible] varchar(20) NOT NULL,
    [pbqwAccountable] varchar(400) NOT NULL,
    [pbqwCommunicated] varchar(20) NULL,
    [pbqwInformed] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.Playbooks_Library_Question_Rules') IS NULL BEGIN
CREATE TABLE CFG.[Playbooks_Library_Question_Rules] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [Playbooks_LibraryID] nvarchar(20) NOT NULL,
    [Reference] varchar(10) NOT NULL,
    [AnswerType] varchar(20) NOT NULL,
    [ParentReference] varchar(10) NULL,
    [Unit] varchar(20) NULL,
    [Direction] varchar(10) NULL,
    [PassValue] decimal(18,2) NULL,
    [WarnValue] decimal(18,2) NULL,
    [MinValue] decimal(18,2) NULL,
    [MaxValue] decimal(18,2) NULL,
    [EvidenceType] varchar(50) NULL,
    [Impact] varchar(10) NOT NULL CONSTRAINT [DF_PLQR_Impact] DEFAULT ('Medium'),
    [RiskStatement] nvarchar(400) NULL,
    CONSTRAINT [PK_Playbooks_Library_Question_Rules] PRIMARY KEY CLUSTERED ([ID]),
    CONSTRAINT [CK_PLQR_AnswerType] CHECK ([AnswerType] IN ('Choice','Number','Document','Text','Date','Action','Review')),
    CONSTRAINT [CK_PLQR_Direction] CHECK ([Direction]='Higher' OR [Direction]='Lower'),
    CONSTRAINT [CK_PLQR_Impact] CHECK ([Impact]='Low' OR [Impact]='Medium' OR [Impact]='High')
);
END
GO

IF OBJECT_ID('CFG.Playbooks_Library_Catalog') IS NULL BEGIN
CREATE TABLE CFG.[Playbooks_Library_Catalog] (
    [pbCmdID] varchar(20) NULL,
    [pbNewName] varchar(60) NULL,
    [Playbooks_LibraryID] varchar(20) NULL,
    [pbname] varchar(60) NULL,
    [StatusID] varchar(20) NULL,
    [pbVersion] varchar(10) NULL,
    [pbDescription] varchar(4000) NULL,
    [pbQuestionsTotal] int NULL,
    [pbResponsesTotal] int NULL,
    [pbCategoriesTotal] int NULL,
    [pbWorkflowsTotal] int NULL
);
END
GO

IF OBJECT_ID('CFG.Playbooks_Collection') IS NULL BEGIN
CREATE TABLE CFG.[Playbooks_Collection] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [Playbooks_CollectionID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [pbName] varchar(60) NOT NULL,
    [pbVersion] varchar(10) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [Playbooks_LibraryID] varchar(20) NULL,
    [pbTitle] varchar(100) NULL,
    [pbRetired] datetime NULL,
    [pbRetiredReason] varchar(200) NULL,
    [pbReplacedByID] nvarchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [pbName], [pbVersion])
);
END
GO

IF OBJECT_ID('CFG.Transactions_Playbooks_Collection') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_Playbooks_Collection] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [Playbooks_CollectionID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [pbName] varchar(60) NOT NULL,
    [pbVersion] varchar(10) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [Playbooks_LibraryID] varchar(20) NULL,
    [pbTitle] varchar(100) NULL,
    [pbRetired] datetime NULL,
    [pbRetiredReason] varchar(200) NULL,
    [pbReplacedByID] nvarchar(20) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Collection_Questions') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Collection_Questions] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [Playbooks_CollectionID] nvarchar(20) NOT NULL,
    [pbqSection] varchar(60) NOT NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQOrder] int NOT NULL,
    [pbqQNumber] varchar(10) NOT NULL,
    [pbqQuestion] varchar(400) NOT NULL,
    [pbqQuestionDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [GroupsID] nvarchar(20) NULL,
    [pbqGroupName] varchar(60) NULL,
    [pbqInclusionBasis] varchar(200) NULL,
    [pbqInclusionJustification] varchar(1000) NULL,
    CONSTRAINT [PK_PlayBooks_Collection_Questions] PRIMARY KEY CLUSTERED ([Playbooks_CollectionID], [pbqSection], [pbqQOrder], [pbqQNumber], [pbqQuestion])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Collection_Questions') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Collection_Questions] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [Playbooks_CollectionID] nvarchar(20) NULL,
    [pbqSection] varchar(60) NOT NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQOrder] int NOT NULL,
    [pbqQNumber] varchar(10) NOT NULL,
    [pbqQuestion] varchar(400) NOT NULL,
    [pbqQuestionDescription] varchar(400) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [GroupsID] nvarchar(20) NULL,
    [pbqGroupName] varchar(60) NULL,
    [pbqInclusionBasis] varchar(200) NULL,
    [pbqInclusionJustification] varchar(1000) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Collection_Questions_Categories') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Collection_Questions_Categories] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Collection_Questions_CategoriesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] varchar(20) NOT NULL,
    [pbqcCategoryName] varchar(4000) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [PlayBooks_Collection_QuestionsID])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Collection_Questions_Categories') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Collection_Questions_Categories] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Collection_Questions_CategoriesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] varchar(20) NOT NULL,
    [pbqcCategoryName] varchar(4000) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Collection_Questions_Responses') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Collection_Questions_Responses] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Collection_Questions_ResponsesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NOT NULL,
    [pbqrOrder] int NOT NULL,
    [pbqrResponse] varchar(400) NOT NULL,
    [pbqrIsRequired] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqrScore] decimal(5,2) NULL,
    [pbqrKeywordsID] nvarchar(20) NULL,
    PRIMARY KEY CLUSTERED ([PlayBooks_Collection_QuestionsID], [pbqrOrder], [pbqrResponse])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Collection_Questions_Responses') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Collection_Questions_Responses] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Collection_Questions_ResponsesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NOT NULL,
    [pbqrOrder] int NOT NULL,
    [pbqrResponse] varchar(400) NOT NULL,
    [pbqrIsRequired] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqrScore] decimal(5,2) NULL,
    [pbqrKeywordsID] nvarchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.PlayBooks_Collection_Questions_Workflows') IS NULL BEGIN
CREATE TABLE CFG.[PlayBooks_Collection_Questions_Workflows] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [PlayBooks_Collection_Questions_WorkflowsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] varchar(20) NOT NULL,
    [pbqwResponsible] varchar(20) NOT NULL,
    [pbqwAccountable] varchar(400) NOT NULL,
    [pbqwCommunicated] varchar(20) NULL,
    [pbqwInformed] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    CONSTRAINT [PK_PlayBooks_Collection_Questions_Workflows] PRIMARY KEY CLUSTERED ([OrganisationsID], [PlayBooks_Collection_QuestionsID], [pbqwResponsible], [pbqwAccountable])
);
END
GO

IF OBJECT_ID('CFG.Transactions_PlayBooks_Collection_Questions_Workflows') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_PlayBooks_Collection_Questions_Workflows] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [PlayBooks_Collection_Questions_WorkflowsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] varchar(20) NOT NULL,
    [pbqwResponsible] varchar(20) NOT NULL,
    [pbqwAccountable] varchar(400) NOT NULL,
    [pbqwCommunicated] varchar(20) NULL,
    [pbqwInformed] varchar(20) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL
);
END
GO

IF OBJECT_ID('CFG.Workbooks') IS NULL BEGIN
CREATE TABLE CFG.[Workbooks] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [WorkbooksID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [Playbooks_LibraryID] varchar(20) NULL,
    [PlayBooks_CollectionID] varchar(20) NOT NULL,
    [WorkBookName] varchar(60) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [AssignedDate] datetime NULL,
    [DueDate] datetime NULL,
    [CompletionDate] datetime NULL,
    [TotalQuestions] int NULL,
    [CompletedQuestions] int NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [SectionFilter] varchar(1000) NULL,
    [CategoryFilter] varchar(1000) NULL,
    [ReferenceFilter] varchar(4000) NULL,
    [ExcludeFilter] varchar(4000) NULL,
    [ExclusionReason] varchar(4000) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    PRIMARY KEY CLUSTERED ([PlayBooks_CollectionID], [OrganisationsID], [WorkBookName])
);
END
GO

IF OBJECT_ID('CFG.Transactions_Workbooks') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_Workbooks] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [WorkbooksID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [Playbooks_LibraryID] varchar(20) NULL,
    [PlayBooks_CollectionID] varchar(20) NOT NULL,
    [WorkBookName] varchar(60) NOT NULL,
    [pbDescription] varchar(4000) NOT NULL,
    [AssignedDate] datetime NULL,
    [DueDate] datetime NULL,
    [CompletionDate] datetime NULL,
    [TotalQuestions] int NULL,
    [CompletedQuestions] int NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [SectionFilter] varchar(1000) NULL,
    [CategoryFilter] varchar(1000) NULL,
    [ReferenceFilter] varchar(4000) NULL,
    [ExcludeFilter] varchar(4000) NULL,
    [ExclusionReason] varchar(4000) NULL,
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL
);
END
GO

IF OBJECT_ID('CFG.Workbooks_Assignments') IS NULL BEGIN
CREATE TABLE CFG.[Workbooks_Assignments] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [Workbooks_AssignmentsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [WorkbooksID] varchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NOT NULL,
    [pbqSection] varchar(60) NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQNumber] int NOT NULL,
    [pbqQReference] varchar(10) NULL,
    [pbqQuestion] varchar(600) NULL,
    [pbqQuestionDescription] varchar(800) NULL,
    [Fileupload] varchar(600) NULL,
    [MultiAnswer] varchar(600) NULL,
    [ChoiceAnswer] varchar(600) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [PlayBooks_Collection_Questions_ResponsesID] nvarchar(20) NULL,
    [AnswerComment] varchar(4000) NULL,
    [AnsweredBy] varchar(60) NULL,
    [AnsweredDate] datetime NULL,
    [GroupsID] nvarchar(20) NULL,
    [AnswerNumber] decimal(18,2) NULL,
    [AnswerResult] varchar(10) NULL,
    [AnswerFileName] varchar(260) NULL,
    [AnswerFilePath] varchar(1000) NULL,
    PRIMARY KEY CLUSTERED ([OrganisationsID], [WorkbooksID], [PlayBooks_Collection_QuestionsID])
);
END
GO

IF OBJECT_ID('CFG.Transactions_Workbooks_Assignments') IS NULL BEGIN
CREATE TABLE CFG.[Transactions_Workbooks_Assignments] (
    [ActionType] varchar(10) NULL,
    [ActionDate] datetime NULL,
    [ArchiveFromTable] varchar(20) NULL,
    [ID] bigint NULL,
    [Workbooks_AssignmentsID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [WorkbooksID] varchar(20) NOT NULL,
    [PlayBooks_Collection_QuestionsID] nvarchar(20) NOT NULL,
    [pbqSection] varchar(60) NULL,
    [pbqSubSection] varchar(60) NULL,
    [pbqQNumber] int NOT NULL,
    [pbqQReference] varchar(10) NULL,
    [pbqQuestion] varchar(600) NULL,
    [pbqQuestionDescription] varchar(800) NULL,
    [Fileupload] varchar(600) NULL,
    [MultiAnswer] varchar(600) NULL,
    [ChoiceAnswer] varchar(600) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [pbqQuestionPlain] varchar(600) NULL,
    [PlayBooks_Collection_Questions_ResponsesID] nvarchar(20) NULL,
    [AnswerComment] varchar(4000) NULL,
    [AnsweredBy] varchar(60) NULL,
    [AnsweredDate] datetime NULL,
    [GroupsID] nvarchar(20) NULL,
    [AnswerNumber] decimal(18,2) NULL,
    [AnswerResult] varchar(10) NULL,
    [AnswerFileName] varchar(260) NULL,
    [AnswerFilePath] varchar(1000) NULL
);
END
GO

-- CFGC answer types on an existing table
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_PLQR_AnswerType' AND parent_object_id = OBJECT_ID('CFG.Playbooks_Library_Question_Rules')
           AND definition NOT LIKE '%Review%')
BEGIN
    ALTER TABLE CFG.Playbooks_Library_Question_Rules DROP CONSTRAINT CK_PLQR_AnswerType;
    ALTER TABLE CFG.Playbooks_Library_Question_Rules ADD CONSTRAINT CK_PLQR_AnswerType CHECK (AnswerType IN ('Choice','Number','Document','Text','Date','Action','Review'));
END
GO

---------------------------------------------------------------------------------------------- MasterTriggers
DECLARE @tpl nvarchar(max), @t sysname, @sql nvarchar(max), @n int = 0;
SELECT TOP 1 @tpl = CSCodeString FROM CFG.CodeStore WHERE CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' ORDER BY CSVersion DESC;
DECLARE tg CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t
    WHERE  t.schema_id = SCHEMA_ID('CFG') AND t.name NOT LIKE 'Transactions[_]%'
    AND    OBJECT_ID('CFG.' + QUOTENAME('Transactions_' + t.name)) IS NOT NULL
    AND    COL_LENGTH('CFG.' + QUOTENAME(t.name), t.name + 'ID') IS NOT NULL
    AND    OBJECT_ID('CFG.' + QUOTENAME(t.name + '_MasterTrigger')) IS NULL;
OPEN tg; FETCH NEXT FROM tg INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'CFG'), '{@TableName}', @t);
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql; SET @n += 1;
    FETCH NEXT FROM tg INTO @t;
END
CLOSE tg; DEALLOCATE tg;
PRINT CONCAT('MasterTriggers created: ', @n);
GO