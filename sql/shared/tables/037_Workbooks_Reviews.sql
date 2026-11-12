-- Table: Workbooks_Reviews  v1.0  A review of a live workbook, or of one question in it (e.g. a risk): a snapshot over time
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [WorkbooksID] nvarchar(20) NOT NULL,
    [Workbooks_QuestionsID] nvarchar(20) NULL,
    [ReviewDate] datetime NOT NULL,
    [ReviewedBy] varchar(60) NOT NULL,
    [Score] decimal(8,2) NULL,
    [Rating] varchar(20) NULL,
    [StateID] nvarchar(20) NULL,
    [ValuesJson] nvarchar(max) NULL,                    -- the answer and its values at the time
    [ReviewNote] nvarchar(2000) NULL,
    [NextReview] date NULL,
{@AuditColumns}
);
