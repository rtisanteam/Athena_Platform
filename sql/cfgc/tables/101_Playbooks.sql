-- Table: Playbooks  v2.2  One playbook: in the Store, an organisation's Library, or in use as a Workbook
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [LevelID] nvarchar(20) NOT NULL,                    -- PlaybookLevel: Store | Library | Workbook
    [ShortName] nvarchar(80) NOT NULL,                  -- e.g. Account Receivable Analysis Model
    [Title] nvarchar(200) NULL,                         -- a Library's or Workbook's own name for it (empty = the short name)
    [Description] nvarchar(2000) NULL,
    [Summary] nvarchar(500) NULL,                       -- the Store card: one or two lines
    [StandardName] nvarchar(100) NULL,                  -- e.g. ISO/IEC 27001 (empty for CFGC's own models)
    [StandardVersion] varchar(20) NULL,
    [VersionMajor] int NOT NULL DEFAULT (1),            -- 1.0, 1.1, 2.0: a minor version keeps the structure (sync), a major one does not
    [VersionMinor] int NOT NULL DEFAULT (0),
    [PlaybookTypeID] nvarchar(20) NULL,                 -- PlaybookType: Configure | Customise | ComingSoon (chosen when submitted)
    [PublishStatusID] nvarchar(20) NULL,                -- PublishStatus: Draft | Submitted | Rejected | Published | OnHold | Superseded | Retired
    [SourcePlaybooksID] nvarchar(20) NULL,              -- copied from: the Library playbook (Store entry), the Store entry (download), the Library playbook (workbook)
    [StorePlaybooksID] nvarchar(20) NULL,               -- the Store entry it comes from, kept through every copy (usage counts)
    [PreviousVersionID] nvarchar(20) NULL,              -- the version this one follows
    [PublisherOrganisationsID] nvarchar(20) NULL,       -- who published it to the Store
    [IsCustomised] bit NOT NULL DEFAULT (0),            -- a Customise copy: changed freely, no sync
    [IsReadOnly] bit NOT NULL DEFAULT (0),              -- submitted, in the Store, or a superseded version
    [SubmittedDate] datetime NULL,
    [SubmittedBy] varchar(60) NULL,
    [ReviewedDate] datetime NULL,
    [ReviewedBy] varchar(60) NULL,
    [ReviewReason] nvarchar(1000) NULL,                 -- why it was rejected (or a note on approval)
    [PublishedDate] datetime NULL,
    [Price] decimal(10,2) NOT NULL DEFAULT (0),
    [Currency] varchar(3) NOT NULL DEFAULT (`GBP`),
    [DueDate] date NULL,                                -- workbook: when it should be finished
    [IsLive] bit NOT NULL DEFAULT (0),                  -- workbook: a standing one (reviewed, never finished)
    [StartedDate] datetime NULL,                        -- workbook: the first answer or upload (empty = not started: may move to a newer version)
    [CompletedDate] datetime NULL,
    [ScorePct] decimal(6,2) NULL,                       -- workbook: the score so far
    [RiskLevelID] nvarchar(20) NULL,                    -- workbook: the overall risk (RiskLevel)
    [IsSample] bit NOT NULL DEFAULT (0),                -- workbook: filled with generated sample answers to show the reports (2.1; not real data)
    [PlaybookKind] varchar(20) NULL,                    -- 2.2: Assessment (Athena-CE, CFGC) | Course | Form | Check (QwikWins journeys)
    [RunMode] varchar(10) NULL,                         -- 2.2: OneSet (one set of answers per workbook: today) | PerPerson (sessions: Workbook_Sessions)
{@AuditColumns}
);
