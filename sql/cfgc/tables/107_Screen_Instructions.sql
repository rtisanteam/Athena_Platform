-- Table: Screen_Instructions  v1.0  What each screen shows and what can be done on it: the text at the top of the screen
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ScreenKey] varchar(80) NOT NULL,                   -- stable: the portal asks for it, e.g. Playbook.Library.Draft (never shown)
    [ScreenName] nvarchar(150) NOT NULL,                -- what people call it, e.g. Playbook page: your Library, draft
    [LookingAt] nvarchar(2000) NULL,                    -- What you are looking at
    [WhatYouCanDo] nvarchar(2000) NULL,                 -- What you can do
    [IsShown] bit NOT NULL DEFAULT (1),                 -- off: the screen shows no instructions
{@AuditColumns}
);
