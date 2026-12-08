-- Table: Public_Feedback  v1.0  A comment left on an organisation's public page by a visitor (OrganisationsID = the page's organisation)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Name] nvarchar(100) NULL,
    [Email] varchar(100) NULL,
    [Message] nvarchar(2000) NOT NULL,
    [FromAddress] varchar(60) NULL,                     -- the visitor's IP address (limits how often one address can post)
    [ReadDate] datetime NULL,                           -- when an administrator marked it read
{@AuditColumns}
);
