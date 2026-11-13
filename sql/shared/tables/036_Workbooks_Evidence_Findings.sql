-- Table: Workbooks_Evidence_Findings  v1.0  What checking a piece of evidence found (per rule or category)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbooks_EvidenceID] nvarchar(20) NOT NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [RuleCode] varchar(20) NULL,
    [Category] varchar(200) NULL,
    [ItemCount] int NULL,
    [Severity] varchar(20) NULL,                        -- e.g. Reject / Warn, or a risk level
    [Detail] nvarchar(max) NULL,
{@AuditColumns}
);
