-- Table: Reports_Fields  v1.0  The columns a data report must contain (CFGC: the Data Harvester's fields)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportsID] nvarchar(20) NOT NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
    [FieldName] varchar(100) NOT NULL,
    [FieldTypeID] nvarchar(20) NULL,                    -- FieldType: Text | Number | Date | Money | Boolean
    [IsRequired] bit NOT NULL DEFAULT (1),
    [Aliases] varchar(1000) NULL,                       -- column names it is often called in source files
    [Description] varchar(1000) NULL,
{@AuditColumns}
);
