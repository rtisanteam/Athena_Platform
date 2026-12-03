-- Table: Workbook_Responses  v1.0  One answer given in a session: the answer chosen (or its rank), or the value typed
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbook_SessionsID] nvarchar(20) NOT NULL,
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [Playbooks_AnswersID] nvarchar(20) NULL,            -- the answer chosen (a choice, Likert, each ticked option, each ranked option)
    [ResponseRank] int NULL,                            -- Ranking: 1 = ranked first
    [ValueText] nvarchar(max) NULL,                     -- Text, LongText, Email
    [ValueNumber] decimal(19,4) NULL,                   -- Number, Rating
    [ValueDate] date NULL,
    [StorageURI] nvarchar(1000) NULL,                   -- a file given
    [AnsweredDate] datetime NOT NULL,
{@AuditColumns}
);
