-- Table: Support_Tickets  v1.0  A request for help: feedback or an issue, raised from Get Help (the conversation is in Support_Messages)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [TicketNumber] int NOT NULL,                        -- what people quote: #12 (one series per product)
    [TypeID] nvarchar(20) NOT NULL,                     -- SupportType: Feedback | Issue
    [CategoryID] nvarchar(20) NOT NULL,                 -- Support<Type>: Information | Feature | Other, or High | Medium | Low
    [TicketStatusID] nvarchar(20) NOT NULL,             -- SupportStatus: Submitted | Open | InProgress | Closed (support staff change it)
    [Subject] nvarchar(200) NOT NULL,
    [PageUrl] nvarchar(400) NULL,                       -- the screen the person was on when they asked
    [RaisedByUsersID] nvarchar(20) NOT NULL,            -- who raised it (OrganisationsID = their organisation)
    [LastMessageDate] datetime NOT NULL,                -- the latest message or status change
    [LastFromSupport] bit NOT NULL DEFAULT (0),         -- the latest one came from support staff (the raiser has something to read)
    [RaiserReadDate] datetime NULL,                     -- when the raiser last opened it
    [SupportReadDate] datetime NULL,                    -- when support staff last opened it
    [ClosedDate] datetime NULL,
{@AuditColumns}
);
