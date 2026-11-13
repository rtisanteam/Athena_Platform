-- Table: Workbooks_RACI  v1.0  Who is actually responsible, accountable, consulted, informed for a workbook question
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbooks_QuestionsID] nvarchar(20) NOT NULL,
    [RACIID] nvarchar(20) NOT NULL,
    [GroupsID] nvarchar(20) NULL,
    [UsersID] nvarchar(20) NULL,
    [AssignedBy] varchar(60) NULL,
    [AssignedDate] datetime NULL,
    [DueDate] datetime NULL,
    [CompletedDate] datetime NULL,
{@AuditColumns}
);
