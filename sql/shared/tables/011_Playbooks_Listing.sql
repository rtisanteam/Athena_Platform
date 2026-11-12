-- Table: Playbooks_Listing  v1.0  A library entry's page in the store: description, prices
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [ListingStatusID] nvarchar(20) NOT NULL,            -- ListingStatus: Published | Private | Withdrawn
    [Summary] varchar(400) NULL,
    [Listing] nvarchar(max) NULL,
    [DownloadPrice] decimal(10,2) NOT NULL DEFAULT (0),
    [ExecutionPrice] decimal(10,2) NOT NULL DEFAULT (0),
    [UpgradePrice] decimal(10,2) NOT NULL DEFAULT (0),
    [Currency] char(3) NOT NULL DEFAULT (`GBP`),
    [Published] datetime NULL,
    [PublishedBy] varchar(60) NULL,
{@AuditColumns}
);
