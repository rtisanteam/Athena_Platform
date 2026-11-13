-- Table: Playbooks_Question_Categories  v1.0  Tags on a question (the executive summary's spider chart axes)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [CategoryName] varchar(60) NOT NULL,
{@AuditColumns}
);
