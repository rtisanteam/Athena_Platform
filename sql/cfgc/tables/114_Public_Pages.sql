-- Table: Public_Pages  v1.1  An organisation's public welcome page: its address code, message, contact details and where people who register join
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PublicCode] varchar(20) NOT NULL,                  -- the address: /welcome/JERLS, or JERLS.<portal domain>; unique in the portal (letters, digits, hyphen)
    [IsOn] bit NOT NULL DEFAULT (0),                    -- off: the address says the page is not available
    [Title] nvarchar(120) NULL,                         -- e.g. Welcome to the JE-Recovery Learning System (empty: the organisation name)
    [Welcome] nvarchar(max) NULL,                       -- the welcome message (plain text; blank lines make paragraphs)
    [ContactName] nvarchar(100) NULL,
    [ContactEmail] varchar(100) NULL,
    [ContactPhone] varchar(40) NULL,
    [Website] varchar(200) NULL,
    [FeedbackOn] bit NOT NULL DEFAULT (1),              -- visitors can leave a comment (Public_Feedback)
    [RegisterOn] bit NOT NULL DEFAULT (1),              -- visitors can register themselves
    [JoinOrganisationsID] nvarchar(20) NULL,            -- where people who register join (as members); empty: this organisation
    [Quote] nvarchar(400) NULL,                         -- 1.1: a quote shown under the welcome (e.g. from a thought leader)
    [QuoteBy] nvarchar(150) NULL,                       -- 1.1: who said it, and where
{@AuditColumns}
);
