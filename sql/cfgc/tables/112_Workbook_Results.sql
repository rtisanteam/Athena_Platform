-- Table: Workbook_Results  v1.0  A session's score per dimension, worked out once when it is submitted
CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Workbook_SessionsID] nvarchar(20) NOT NULL,
    [DimensionKey] varchar(40) NOT NULL,
    [Score] decimal(8,2) NULL,
    [Band] nvarchar(50) NULL,
    [Playbooks_AnswersID] nvarchar(20) NULL,            -- the answer that set it (TopRanked), for its feedback and advice
    [Questions] int NULL,                               -- how many answered questions counted
    [ScoredDate] datetime NOT NULL,
{@AuditColumns}
);
