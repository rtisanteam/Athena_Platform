-- Table: Support_Messages  v1.0  One message in a support ticket's conversation, or a status change (who and when: CreatedBy, Created)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Support_TicketsID] nvarchar(20) NOT NULL,
    [AuthorUsersID] nvarchar(20) NOT NULL,
    [FromSupport] bit NOT NULL DEFAULT (0),             -- written by support staff (not the raiser)
    [Body] nvarchar(max) NULL,                          -- the message: cleaned HTML; pictures are files (/support-file/...), never inside it
    [StatusChange] nvarchar(100) NULL,                  -- e.g. Status: In progress (a line in the conversation)
{@AuditColumns}
);
