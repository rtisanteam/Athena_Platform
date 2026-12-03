-- Table: Playbooks_Summaries  v1.0  A playbook's summaries (personal or group): a grid of charts, tiles, tables and text, designed once and copied with it
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [SummaryKey] varchar(40) NOT NULL,                  -- the same through every copy and version
    [Name] nvarchar(100) NOT NULL,                      -- e.g. Your Change Blockers summary
    [Audience] varchar(20) NOT NULL,                    -- Personal (one session, for the person) | Cohort (all sessions of a workbook, for its administrators)
    [DisplayOrder] int NOT NULL DEFAULT (0),
    [IsDefault] bit NOT NULL DEFAULT (0),               -- the one shown for its audience
    [Layout] nvarchar(max) NULL,                        -- the items, as JSON: [{"Kind","ChartType","Title","Width","Set","Sort","Measure","Band","Text",...}]
    [IsIncluded] bit NOT NULL DEFAULT (1),
    [ChangedInVersion] varchar(10) NULL,
{@AuditColumns}
);
