-- Table: Workbooks  v2.0  A playbook pushed into use: where the work happens
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NULL,                    -- the collection playbook it was pushed from
    [PlaybookVersion] varchar(20) NULL,
    [WorkBookName] varchar(200) NULL,
    [Description] nvarchar(max) NULL,
    [StateID] nvarchar(20) NULL,                        -- WorkbookState
    [StartDate] datetime NULL,
    [DueDate] datetime NULL,
    [CompletionDate] datetime NULL,
    [PeriodStart] date NULL,
    [PeriodEnd] date NULL,
    [ApprovedBy] varchar(60) NULL,
    [ApprovedDate] datetime NULL,
    [LastSynced] datetime NULL,
    [IsLive] bit NULL DEFAULT (0),                      -- a standing workbook (e.g. the risk register): reviewed, not completed
    [TotalQuestions] int NULL,
    [CompletedQuestions] int NULL,
{@AuditColumns}
);
