-- Table: Workbooks_Response_Values  v1.0  Extra or multiple values of an answer (multi-choice, risk dimensions, column mapping)
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbooks_QuestionsID] nvarchar(20) NOT NULL,
    [FieldID] nvarchar(20) NULL,                        -- ResponseField keyword (e.g. InherentLikelihood); empty for a multi-choice pick
    [Workbooks_Answer_OptionsID] nvarchar(20) NULL,
    [TextValue] nvarchar(max) NULL,
    [NumberValue] decimal(18,4) NULL,
    [DateValue] datetime NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
{@AuditColumns}
);
