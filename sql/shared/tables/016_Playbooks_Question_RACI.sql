-- Table: Playbooks_Question_RACI  v1.0  Who is normally Responsible, Accountable, Consulted, Informed (one row per role)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Playbooks_QuestionsID] nvarchar(20) NOT NULL,
    [RACIID] nvarchar(20) NOT NULL,                     -- RACI: R | A | C | I
    [GroupName] varchar(60) NULL,
    [GroupsID] nvarchar(20) NULL,
    [RoleName] varchar(60) NULL,                        -- e.g. IT Manager
    [UsersID] nvarchar(20) NULL,
    [IsRequired] bit NOT NULL DEFAULT (0),
{@AuditColumns}
);
