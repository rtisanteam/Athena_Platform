-- Table: Workbook_Sessions  v1.0  One person's run through a workbook (a course or a form): progress, attempt and status
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,                -- the workbook (the active course or form)
    [UsersID] nvarchar(20) NULL,                        -- the person (empty for a guest: then GuestName and GuestEmail)
    [GuestName] nvarchar(200) NULL,
    [GuestEmail] nvarchar(200) NULL,
    [Attempt] int NOT NULL DEFAULT (1),                 -- 1, 2 ... for retakes (each a new session)
    [SessionStatus] varchar(20) NOT NULL DEFAULT (`Started`), -- Started | Submitted | Complete | Abandoned
    [CurrentStepKey] varchar(40) NULL,                  -- a course: the step the person is on
    [ParentSessionID] nvarchar(20) NULL,                -- the course session that opened this form (Workbook_Sessions)
    [ParentStepKey] varchar(40) NULL,                   -- the course step that opened it
    [StartedDate] datetime NOT NULL,
    [SubmittedDate] datetime NULL,
    [CompletedDate] datetime NULL,
    [ConsentGiven] datetime NULL,                       -- when the person agreed to the use of their answers
    [IsSample] bit NOT NULL DEFAULT (0),                -- made by the sample generator: not a real person's answers
    [PaymentRef] nvarchar(100) NULL,                    -- a paid step: the payment provider's reference (stage 6)
{@AuditColumns}
);
