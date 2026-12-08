-- Table: Public_Workbooks  v1.1  A workbook offered on its organisation's public page: availability, price, its group and its card
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,                -- the workbook (Playbooks, Level Workbook) of OrganisationsID
    [IsPublic] bit NOT NULL DEFAULT (0),                -- shown on the public page
    [Availability] varchar(12) NOT NULL DEFAULT (`Available`),  -- Available | ComingSoon | Closed
    [IsFree] bit NOT NULL DEFAULT (1),                  -- free; otherwise Price (empty: Cost TBC)
    [Price] decimal(10,2) NULL,
    [Currency] varchar(3) NOT NULL DEFAULT (`GBP`),
    [CardTitle] nvarchar(120) NULL,                     -- empty: the workbook name
    [CardSummary] nvarchar(2000) NULL,                  -- empty: the playbook summary
    [DisplayOrder] int NOT NULL DEFAULT (0),
    [GroupName] nvarchar(60) NULL,                      -- 1.1: the group it is shown in on the page (a dropdown), e.g. Change Blockers; empty: More
{@AuditColumns}
);
