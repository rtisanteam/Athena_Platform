-- Table: Playbooks_AnswerData  v2.3  What an answer asks for next (a date, an upload, a comment), and in a workbook what was given
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [Playbooks_AnswersID] nvarchar(20) NOT NULL,
    [DataKey] varchar(40) NOT NULL,                     -- stable; formulas use it ({A:key}), e.g. for the data date
    [DataOrder] int NOT NULL DEFAULT (0),
    [Prompt] nvarchar(500) NOT NULL,                    -- e.g. What is the data date for this file
    [Name] nvarchar(100) NULL,                          -- its short name in formulas and the field dropdown, e.g. Data date
    [ResponseTypeID] nvarchar(20) NOT NULL,             -- ResponseType: Date | Upload | Text | TextLong | Number | Link
    [IsRequired] bit NOT NULL DEFAULT (0),
    [HelpText] nvarchar(1000) NULL,
    [LinkUrl] nvarchar(1000) NULL,                      -- a Link item: where it goes (e.g. the template)
    [Options] nvarchar(1000) NULL,                      -- a Choice item: the options, separated by |
    [DataSetKind] varchar(30) NULL,                     -- an Upload item: the kind of file (keyword DataFileKind: Transactions | Supplier); each kind is imported into its own data set
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ChangedInVersion] varchar(10) NULL,
    [ValueText] nvarchar(max) NULL,                     -- workbook: what was given
    [ValueNumber] decimal(19,4) NULL,
    [ValueDate] date NULL,
    [UploadID] nvarchar(20) NULL,                       -- workbook: the uploaded file (Data_Uploads)
    [StorageURI] nvarchar(1000) NULL,                   -- workbook: where an uploaded document is kept (an Upload item with no kind of file, e.g. a policy; v2.3)
    [AnsweredBy] varchar(60) NULL,
    [AnsweredDate] datetime NULL,
{@AuditColumns}
);
