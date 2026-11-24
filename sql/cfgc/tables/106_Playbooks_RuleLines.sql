-- Table: Playbooks_RuleLines  v2.1  The lines of a simple rule: field, comparison, value -> result (tried in order, first match wins)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [PlaybooksID] nvarchar(20) NOT NULL,
    [Playbooks_RulesID] nvarchar(20) NOT NULL,
    [LineOrder] int NOT NULL DEFAULT (0),
    [FieldRef] varchar(60) NULL,                        -- the field compared: {R:key} or {A:key}
    [OperatorID] nvarchar(20) NOT NULL,                 -- Comparison: lt | le | eq | ne | ge | gt | between | empty | notempty | in | otherwise
    [Value1] nvarchar(500) NULL,                        -- the value (a Configure organisation may change Value1 / Value2 only)
    [Value2] nvarchar(500) NULL,                        -- between: the upper value
    [ValueRef] varchar(60) NULL,                        -- or compare with another field: {R:key} or {A:key}
    [ResultLabel] nvarchar(100) NULL,                   -- Band / Score: the label a match gives
    [Score] decimal(8,2) NULL,
    [RiskLevelID] nvarchar(20) NULL,                    -- RiskLevel
    [RiskValue] int NULL,                               -- Check: the risk value (0-100, higher is worse) of a row matching this line
    [ChangedInVersion] varchar(10) NULL,
{@AuditColumns}
);
