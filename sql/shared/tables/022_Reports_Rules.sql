-- Table: Reports_Rules  v1.0  Validation rules for a data report (CFGC: the Data Harvester's rules 3.00 - 3.09)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportsID] nvarchar(20) NOT NULL,
    [RuleCode] varchar(20) NOT NULL,
    [RuleName] varchar(200) NOT NULL,
    [CheckTypeID] nvarchar(20) NOT NULL,                -- CheckType
    [Field1] varchar(100) NULL,
    [Field2] varchar(100) NULL,
    [Value] varchar(200) NULL,
    [OnDetectionID] nvarchar(20) NOT NULL,              -- OnDetection: Reject | Warn
    [UnlessCheckTypeID] nvarchar(20) NULL,              -- exempt a row when this is true
    [UnlessField1] varchar(100) NULL,
    [RuleStateID] nvarchar(20) NULL,                    -- Implemented | Pending | Saved
    [SortOrder] int NOT NULL DEFAULT (0),
{@AuditColumns}
);
