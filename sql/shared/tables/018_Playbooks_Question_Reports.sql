-- Table: Playbooks_Question_Reports  v1.0  The evidence or data reports a question needs (many to many)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [ReportsID] nvarchar(20) NOT NULL,
    [IsRequired] bit NOT NULL DEFAULT (1),
    [Purpose] varchar(1000) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
{@AuditColumns}
);
