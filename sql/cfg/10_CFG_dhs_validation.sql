/*  10_CFG_dhs_validation.sql  (CFGC 6.11.10.001 - Data Harvester: data validation)

    Every raw data table (DHS_AData_Raw_Data_<owner>_<type>) is checked against a list of validation rules before it is
    loaded into its data store. Rejected rows are not loaded; warned rows are loaded and keep their warnings.

    CFG.DHS_ConfigValidationRules   the checks, numbered (RuleCode) as in the CFGC requirements list (3.00, 3.01 ...)
        StatusID       keyword DHS_RuleStatus:   Implemented (run) | Pending (agreed, not run yet) | Saved (draft, not run)
        OnDetectionID  keyword DHS_OnDetection:  Reject (the row is not loaded) | Warn (loaded, flagged)
        CheckTypeID    keyword DHS_CheckType:    Missing | NotDate | NotNumber | DateBefore | ZeroOrNegative | Negative |
                                                 Outlier | Duplicate
        UnlessCheckTypeID, UnlessField1   optional: the rule does not apply to a row when this check is true for it
                       (e.g. 3.00 unless Negative on Invoice_Value - credit notes are due before they are raised)
        Field1, Field2 the column names as mapped in DHS_ConfigDataColumnMap.DesiredTitle (e.g. Invoice_Date)
        Threshold      Outlier: how many standard deviations from the average counts as unusual
        BlankFails     NotDate / NotNumber: 1 = an empty value fails too
        ReportOwner / ReportType   NULL = every data flow; a rule for one owner or type overrides the general rule
                                   with the same RuleCode (so a client can have its own setting, or switch one off)
    Raw tables gain DataValidation varchar(2000) ("[3.00] Due date before invoice date; ...") and DataValidationStatus
        (Rejected | Warned | NULL = passed). DHS_ImportFile creates them on new tables; DHS_BuildDataValidation adds
        them to existing ones.
    CFG.DHS_AData_Raw_View_<owner>_<type>   the raw table with DataValidation first and the C00001... columns renamed to
        their mapped names, so rules can use names. Recreated by every validation run.
    CFG.DHS_BuildDataValidation     clears the results, runs every Implemented rule, logs the counts. Called at the end
        of DHS_DataStoreBuild.
    CFG.DHS_DataStoreLoad           now loads only rows that are not Rejected, carries DataValidation and
        DataValidationStatus into the store, reads dates with DHS_SqlDateExpr (dd/mm/yyyy, yyyy-mm-dd and Excel day
        numbers), and logs the rows loaded.
    CFG.DHS_LogValidation           rows checked / rejected / warned / passed per run, rows flagged per rule, rows loaded.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. keywords
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @kw TABLE (Cat nvarchar(50), Name nvarchar(50), Descr nvarchar(50), Ord int, Field nvarchar(200));
INSERT @kw VALUES
    ('DHS_RuleStatus',  'Implemented',    'Runs on every validation',                 1, 'DHS_ConfigValidationRules.StatusID'),
    ('DHS_RuleStatus',  'Pending',        'Agreed, not run yet',                      2, 'DHS_ConfigValidationRules.StatusID'),
    ('DHS_RuleStatus',  'Saved',          'Draft, not run',                           3, 'DHS_ConfigValidationRules.StatusID'),
    ('DHS_OnDetection', 'Reject',         'The row is not loaded',                    1, 'DHS_ConfigValidationRules.OnDetectionID'),
    ('DHS_OnDetection', 'Warn',           'The row is loaded and flagged',            2, 'DHS_ConfigValidationRules.OnDetectionID'),
    ('DHS_CheckType',   'Missing',        'Field1 is empty',                          1, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'NotDate',        'Field1 is not a date',                     2, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'NotNumber',      'Field1 is not a number',                   3, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'DateBefore',     'Field1 is a date before Field2',           4, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'ZeroOrNegative', 'Field1 is zero or less',                   5, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'Negative',       'Field1 is less than zero',                 8, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'Outlier',        'Field1 is Threshold std devs from average', 6, 'DHS_ConfigValidationRules.CheckTypeID'),
    ('DHS_CheckType',   'Duplicate',      'Field1 repeats within the same file',      7, 'DHS_ConfigValidationRules.CheckTypeID');
INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, k.Field, k.Cat, k.Name, k.Descr, k.Ord, GETDATE(), 'System'
FROM   @kw k
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = k.Cat AND x.kName = k.Name);
PRINT CONCAT('Keywords added: ', @@ROWCOUNT);
GO

---------------------------------------------------------------------------------------------- 2. the rules table (+ audit)
IF OBJECT_ID('CFG.DHS_ConfigValidationRules') IS NULL
CREATE TABLE CFG.DHS_ConfigValidationRules (
    ID                              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_DHS_ConfigValidationRules PRIMARY KEY,
    DHS_ConfigValidationRulesID     nvarchar(20)    NULL,           -- set by the MasterTrigger (GETUniqueID)
    StatusID                        nvarchar(20)    NOT NULL,       -- keyword DHS_RuleStatus
    OrganisationsID                 nvarchar(20)    NOT NULL,       -- who owns the rule (CFGC Administration for the standard ones)
    ReportOwner                     varchar(50)     NULL,           -- NULL = every owner
    ReportType                      varchar(50)     NULL,           -- NULL = every data flow of the owner
    RuleCode                        varchar(10)     NOT NULL,       -- 3.00, 3.01a ...
    RuleOrder                       int             NOT NULL CONSTRAINT DF_DHS_ConfigValidationRules_Order DEFAULT 0,
    RuleName                        varchar(100)    NOT NULL,       -- what is written into DataValidation
    Description                     varchar(500)    NULL,
    CheckTypeID                     nvarchar(20)    NOT NULL,       -- keyword DHS_CheckType
    OnDetectionID                   nvarchar(20)    NOT NULL,       -- keyword DHS_OnDetection
    Field1                          varchar(100)    NOT NULL,       -- DHS_ConfigDataColumnMap.DesiredTitle
    Field2                          varchar(100)    NULL,
    Threshold                       decimal(18,4)   NULL,
    BlankFails                      bit             NOT NULL CONSTRAINT DF_DHS_ConfigValidationRules_Blank DEFAULT 0,
    Notes                           varchar(2000)   NULL,
    Notes_History                   nvarchar(max)   NULL,
    Created                         datetime        NULL,
    CreatedBy                       varchar(20)     NULL,
    Modified                        datetime        NULL,
    ModifiedBy                      varchar(20)     NULL,
    UnlessCheckTypeID               nvarchar(20)    NULL,           -- keyword DHS_CheckType: the rule is skipped for a row when this is true
    UnlessField1                    varchar(100)    NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_DHS_ConfigValidationRules_Scope')
    CREATE UNIQUE INDEX UX_DHS_ConfigValidationRules_Scope ON CFG.DHS_ConfigValidationRules (ReportOwner, ReportType, RuleCode);
IF OBJECT_ID('CFG.Transactions_DHS_ConfigValidationRules') IS NULL
CREATE TABLE CFG.Transactions_DHS_ConfigValidationRules (
    ActionType varchar(10) NULL, ActionDate datetime NULL, ArchiveFromTable varchar(20) NULL,
    ID bigint NULL, DHS_ConfigValidationRulesID nvarchar(20) NULL, StatusID nvarchar(20) NULL, OrganisationsID nvarchar(20) NULL,
    ReportOwner varchar(50) NULL, ReportType varchar(50) NULL, RuleCode varchar(10) NULL, RuleOrder int NULL, RuleName varchar(100) NULL,
    Description varchar(500) NULL, CheckTypeID nvarchar(20) NULL, OnDetectionID nvarchar(20) NULL, Field1 varchar(100) NULL,
    Field2 varchar(100) NULL, Threshold decimal(18,4) NULL, BlankFails bit NULL, Notes varchar(2000) NULL, Notes_History nvarchar(max) NULL,
    Created datetime NULL, CreatedBy varchar(20) NULL, Modified datetime NULL, ModifiedBy varchar(20) NULL,
    UnlessCheckTypeID nvarchar(20) NULL, UnlessField1 varchar(100) NULL
);
GO
-- added 10 Nov 2026 (6.11.10.002): the 'unless' condition
IF COL_LENGTH('CFG.DHS_ConfigValidationRules', 'UnlessCheckTypeID') IS NULL
    ALTER TABLE CFG.DHS_ConfigValidationRules ADD UnlessCheckTypeID nvarchar(20) NULL, UnlessField1 varchar(100) NULL;
IF COL_LENGTH('CFG.Transactions_DHS_ConfigValidationRules', 'UnlessCheckTypeID') IS NULL
    ALTER TABLE CFG.Transactions_DHS_ConfigValidationRules ADD UnlessCheckTypeID nvarchar(20) NULL, UnlessField1 varchar(100) NULL;
GO
-- the archive copies with SELECT *, so the Transactions_ partner must line up (3 audit columns first)
IF EXISTS (SELECT 1 FROM sys.columns b WHERE b.object_id = OBJECT_ID('CFG.DHS_ConfigValidationRules')
           AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('CFG.Transactions_DHS_ConfigValidationRules')
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_DHS_ConfigValidationRules does not line up with DHS_ConfigValidationRules.', 16, 1);
GO
IF OBJECT_ID('CFG.DHS_ConfigValidationRules_MasterTrigger') IS NULL
BEGIN
    DECLARE @tpl nvarchar(max), @sql nvarchar(max);
    SELECT TOP 1 @tpl = CSCodeString FROM CFG.CodeStore
    WHERE  CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' ORDER BY CSVersion DESC;
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'CFG'), '{@TableName}', 'DHS_ConfigValidationRules');
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql;
    PRINT 'MasterTrigger created for DHS_ConfigValidationRules.';
END
GO

---------------------------------------------------------------------------------------------- 3. the standard rules
DECLARE @Admin nvarchar(20) = CFG.GETOrganisationID('GETID', '/CFGC Administration');
DECLARE @r TABLE (Code varchar(10), Ord int, Name varchar(100), Descr varchar(500), CheckType varchar(20), OnDetect varchar(10),
                  F1 varchar(100), F2 varchar(100), Thr decimal(18,4), Blank bit, Stat varchar(20));
INSERT @r VALUES
    ('3.00',  10, 'Due date before invoice date',          'Requirement 3: the due date is earlier than the invoice date. Not applied to negative values (credit notes).',
                  'DateBefore',     'Reject', 'Due_Date',       'Invoice_Date', NULL, 0, 'Implemented'),
    ('3.01a', 20, 'Invoice date missing or unreadable',    'Requirement 3.01: no invoice date, or text that cannot be read as a date.',
                  'NotDate',        'Reject', 'Invoice_Date',   NULL,           NULL, 1, 'Implemented'),
    ('3.01b', 21, 'Due date missing or unreadable',        'Requirement 3.01: no due date, or text that cannot be read as a date.',
                  'NotDate',        'Reject', 'Due_Date',       NULL,           NULL, 1, 'Implemented'),
    ('3.02',  30, 'Payment date before invoice date',      'Requirement 3.02: paid before it was invoiced.',
                  'DateBefore',     'Warn',   'Payment_Date',   'Invoice_Date', NULL, 0, 'Implemented'),
    ('3.03',  40, 'Invoice value zero or negative',        'Requirement 3.03: often a credit note, so a warning.',
                  'ZeroOrNegative', 'Warn',   'Invoice_Value',  NULL,           NULL, 0, 'Implemented'),
    ('3.04',  50, 'Invoice value missing or not a number', 'Requirement 3.04: N/A, Error or blank instead of an amount.',
                  'NotNumber',      'Reject', 'Invoice_Value',  NULL,           NULL, 1, 'Implemented'),
    ('3.05',  60, 'Invoice value far from the average',    'Requirement 3.05: more than Threshold standard deviations from the average, for investigation.',
                  'Outlier',        'Warn',   'Invoice_Value',  NULL,           3,    0, 'Implemented'),
    ('3.06',  70, 'Payment date unreadable',               'Added: a payment date is given but cannot be read, so paid / unpaid would be wrong.',
                  'NotDate',        'Reject', 'Payment_Date',   NULL,           NULL, 0, 'Implemented'),
    ('3.07',  80, 'Invoice number missing',                'Added: requirement 1 (invoice number) is a Must.',
                  'Missing',        'Reject', 'Invoice_Number', NULL,           NULL, 0, 'Implemented'),
    ('3.08',  90, 'Customer ID missing',                   'Added: requirement 1.02 (customer ID) is a Must.',
                  'Missing',        'Reject', 'CustomerID',     NULL,           NULL, 0, 'Implemented'),
    ('3.09', 100, 'Invoice number repeated in the file',   'Added, to be agreed: the same invoice number twice in one file (credit notes may share numbers).',
                  'Duplicate',      'Warn',   'Invoice_Number', NULL,           NULL, 0, 'Pending');

INSERT INTO CFG.DHS_ConfigValidationRules (StatusID, OrganisationsID, ReportOwner, ReportType, RuleCode, RuleOrder, RuleName, Description,
                                           CheckTypeID, OnDetectionID, Field1, Field2, Threshold, BlankFails, Created, CreatedBy)
SELECT CFG.GETKeywordID('GETID', '/System', 'DHS_RuleStatus', r.Stat), @Admin, 'CFGC', NULL, r.Code, r.Ord, r.Name, r.Descr,
       CFG.GETKeywordID('GETID', '/System', 'DHS_CheckType', r.CheckType), CFG.GETKeywordID('GETID', '/System', 'DHS_OnDetection', r.OnDetect),
       r.F1, r.F2, r.Thr, r.Blank, GETDATE(), 'System'
FROM   @r r
WHERE  NOT EXISTS (SELECT 1 FROM CFG.DHS_ConfigValidationRules x WHERE x.ReportOwner = 'CFGC' AND x.ReportType IS NULL AND x.RuleCode = r.Code);
PRINT CONCAT('Validation rules added: ', @@ROWCOUNT);
GO

-- 10 Nov 2026 (Rab): 3.00 does not apply to negative invoice values (credit notes are due before they are raised)
UPDATE CFG.DHS_ConfigValidationRules
SET    UnlessCheckTypeID = CFG.GETKeywordID('GETID', '/System', 'DHS_CheckType', 'Negative'), UnlessField1 = 'Invoice_Value',
       Description = 'Requirement 3: the due date is earlier than the invoice date. Not applied to negative values (credit notes).',
       Modified = GETDATE(), ModifiedBy = 'System'
WHERE  RuleCode = '3.00' AND ReportOwner = 'CFGC' AND ReportType IS NULL AND UnlessCheckTypeID IS NULL;
GO

---------------------------------------------------------------------------------------------- 4. the counts
IF OBJECT_ID('CFG.DHS_LogValidation') IS NULL
CREATE TABLE CFG.DHS_LogValidation (
    ID              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_DHS_LogValidation PRIMARY KEY,
    RunID           uniqueidentifier NOT NULL,
    ProcessDate     datetime        NOT NULL,
    ReportOwner     varchar(50)     NULL,
    ReportType      varchar(50)     NULL,
    SourceTable     varchar(150)    NULL,
    Step            varchar(20)     NOT NULL,   -- Rule | Summary | Load
    RuleCode        varchar(20)     NULL,       -- Rule: the rule; Summary: Checked / Rejected / Warned / Passed; Load: Loaded
    RuleName        varchar(100)    NULL,
    OnDetection     varchar(10)     NULL,
    RowsCounted     int             NULL,
    Comments        varchar(500)    NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_DHS_LogValidation_Type')
    CREATE INDEX IX_DHS_LogValidation_Type ON CFG.DHS_LogValidation (ReportOwner, ReportType, ProcessDate);
GO

---------------------------------------------------------------------------------------------- 5. reading dates and numbers
CREATE OR ALTER FUNCTION CFG.DHS_SqlDateExpr (@inColumn nvarchar(300))
RETURNS nvarchar(max)
AS
--[Purpose : SQL text that reads the raw text column @inColumn (already quoted, e.g. [C00020]) as a datetime:
--[          dd/mm/yyyy (and dd/mm/yyyy hh:mm), yyyy-mm-dd, dd Mon yyyy, or an Excel day number (20000-80000 = 1954-2119).
--[          Unreadable or empty = NULL. Used by the validation rules and the data store load, so both agree.
--[Version 1.0  10/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @x nvarchar(400) = N'LTRIM(RTRIM(' + @inColumn + N'))';
    RETURN N'(CASE WHEN NULLIF(' + @x + N', '''') IS NULL THEN NULL'
         + N' WHEN TRY_CONVERT(float, ' + @x + N') BETWEEN 20000 AND 80000 THEN DATEADD(day, FLOOR(TRY_CONVERT(float, ' + @x + N')), CAST(''18991230'' AS datetime))'
         + N' WHEN ' + @x + N' LIKE ''[12][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]%'' THEN TRY_CONVERT(datetime, LEFT(' + @x + N', 10), 23)'
         + N' ELSE COALESCE(TRY_CONVERT(datetime, ' + @x + N', 103), TRY_CONVERT(datetime, ' + @x + N', 106)) END)';
END
GO

CREATE OR ALTER FUNCTION CFG.DHS_SqlNumberExpr (@inColumn nvarchar(300))
RETURNS nvarchar(max)
AS
--[Purpose : SQL text that reads the raw text column @inColumn (already quoted) as a number: allows thousands separators,
--[          spaces, a pound sign and (1,234.00) for negatives. Unreadable or empty = NULL.
--[Version 1.0  10/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @x nvarchar(500) = N'REPLACE(REPLACE(LTRIM(RTRIM(' + @inColumn + N')), '' '', ''''), NCHAR(163), '''')';
    RETURN N'(CASE WHEN NULLIF(LTRIM(RTRIM(' + @inColumn + N')), '''') IS NULL THEN NULL'
         + N' WHEN ' + @x + N' LIKE ''(%)'' THEN -1 * TRY_CONVERT(float, TRY_CONVERT(money, REPLACE(REPLACE(' + @x + N', ''('', ''''), '')'', '''')))'
         + N' ELSE TRY_CONVERT(float, TRY_CONVERT(money, ' + @x + N')) END)';
END
GO

---------------------------------------------------------------------------------------------- 6. the validation run
CREATE OR ALTER PROCEDURE CFG.DHS_BuildDataValidation
    @inReportOwner  varchar(50),
    @inReportType   varchar(50)
AS
--[Purpose : check a raw data table against the Implemented validation rules. Clears the previous results, (re)creates
--[          the named-column view, writes "[code] rule name; " into DataValidation for every row a rule finds,
--[          sets DataValidationStatus (Rejected wins over Warned) and logs the counts in DHS_LogValidation.
--[          Returns the summary and the rows flagged per rule.
--[ChangeLog
--[1.0              10/11/26    Rab / Claude    Initial release
--[1.1              10/11/26    Rab / Claude    Negative check type; a rule's 'unless' condition exempts rows
SET NOCOUNT ON;
DECLARE @Owner varchar(50) = LTRIM(RTRIM(@inReportOwner)), @Type varchar(50) = LTRIM(RTRIM(@inReportType)),
        @Source varchar(150), @RawName sysname, @ViewName sysname, @sql nvarchar(max), @cols nvarchar(max),
        @RunID uniqueidentifier = NEWID(), @Now datetime = GETDATE(), @n int;

-- the raw table, from the column map; names are checked before they go into SQL text
SELECT TOP 1 @Source = SourceTable FROM CFG.DHS_ConfigDataColumnMap WHERE ReportOwner = @Owner AND ReportType = @Type;
SET @RawName = PARSENAME(@Source, 1);
IF @RawName IS NULL OR PARSENAME(@Source, 2) <> 'CFG' OR @RawName NOT LIKE 'DHS[_]AData[_]Raw[_]Data[_]%'
   OR OBJECT_ID(N'CFG.' + QUOTENAME(@RawName), 'U') IS NULL
BEGIN RAISERROR('No raw data table for %s / %s.', 16, 1, @Owner, @Type); RETURN 1; END
SET @ViewName = REPLACE(@RawName, 'DHS_AData_Raw_Data_', 'DHS_AData_Raw_View_');

-- 1. the result columns (older raw tables were created without them)
IF COL_LENGTH(N'CFG.' + QUOTENAME(@RawName), 'DataValidation') IS NULL
BEGIN SET @sql = N'ALTER TABLE CFG.' + QUOTENAME(@RawName) + N' ADD DataValidation varchar(2000) NULL;'; EXEC sp_executesql @sql; END
IF COL_LENGTH(N'CFG.' + QUOTENAME(@RawName), 'DataValidationStatus') IS NULL
BEGIN SET @sql = N'ALTER TABLE CFG.' + QUOTENAME(@RawName) + N' ADD DataValidationStatus varchar(10) NULL;'; EXEC sp_executesql @sql; END

-- 2. the named-column view: DataValidation first, the raw table's own columns, then C00001... as their mapped names
SELECT @cols = STRING_AGG(CAST(c.col AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY c.ord, c.colid)
FROM (
    SELECT col = QUOTENAME(name) COLLATE DATABASE_DEFAULT, ord = CASE name WHEN 'DataValidation' THEN 0 WHEN 'DataValidationStatus' THEN 1 ELSE 2 END, colid = column_id
    FROM   sys.columns WHERE object_id = OBJECT_ID(N'CFG.' + QUOTENAME(@RawName)) AND name NOT LIKE 'C[0-9][0-9][0-9][0-9][0-9]'
    UNION ALL
    SELECT (QUOTENAME(m.DHRAWColumnName) + N' AS ' + QUOTENAME(m.DesiredTitle)) COLLATE DATABASE_DEFAULT, 3, MIN(m.SourceColumnNumber)
    FROM   CFG.DHS_ConfigDataColumnMap m
    WHERE  m.ReportOwner = @Owner AND m.ReportType = @Type AND m.ForDataHub = 1 AND m.DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]'
    AND    COL_LENGTH(N'CFG.' + QUOTENAME(@RawName), m.DHRAWColumnName) IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM sys.columns s WHERE s.object_id = OBJECT_ID(N'CFG.' + QUOTENAME(@RawName)) AND s.name COLLATE DATABASE_DEFAULT = m.DesiredTitle)
    AND    m.SourceColumnNumber = (SELECT MIN(x.SourceColumnNumber) FROM CFG.DHS_ConfigDataColumnMap x
                                   WHERE x.ReportOwner = m.ReportOwner AND x.ReportType = m.ReportType AND x.ForDataHub = 1 AND x.DesiredTitle = m.DesiredTitle)
    GROUP  BY m.DHRAWColumnName, m.DesiredTitle
) c;
SET @sql = N'CREATE OR ALTER VIEW CFG.' + QUOTENAME(@ViewName) + N' AS SELECT ' + @cols + N' FROM CFG.' + QUOTENAME(@RawName) + N';';
EXEC sp_executesql @sql;

-- 3. clear the last run
SET @sql = N'UPDATE CFG.' + QUOTENAME(@RawName) + N' SET DataValidation = NULL, DataValidationStatus = NULL WHERE DataValidation IS NOT NULL OR DataValidationStatus IS NOT NULL;';
EXEC sp_executesql @sql;

-- 4. the rules: for each code the most specific rule (type, then owner, then general) - which must be Implemented
DECLARE @Code varchar(10), @Name varchar(100), @Check varchar(50), @OnDetect varchar(50), @F1 varchar(100), @F2 varchar(100),
        @Thr decimal(18,4), @Blank bit, @UType varchar(50), @UF1 varchar(100), @ucond nvarchar(max), @uc nvarchar(300), @cond nvarchar(max), @c1 nvarchar(300), @c2 nvarchar(300), @avg float, @sd float, @skip varchar(200);
DECLARE @Rules TABLE (Code varchar(10), Ord int, Name varchar(100), CheckType varchar(50), OnDetect varchar(50), F1 varchar(100), F2 varchar(100), Thr decimal(18,4), Blank bit, UType varchar(50), UF1 varchar(100));
INSERT @Rules
SELECT r.RuleCode, r.RuleOrder, r.RuleName, ct.kName, od.kName, r.Field1, r.Field2, r.Threshold, r.BlankFails, ut.kName, r.UnlessField1
FROM  (SELECT *, pick = ROW_NUMBER() OVER (PARTITION BY RuleCode ORDER BY CASE WHEN ReportType IS NOT NULL THEN 0 WHEN ReportOwner IS NOT NULL THEN 1 ELSE 2 END)
       FROM   CFG.DHS_ConfigValidationRules
       WHERE  (ReportOwner IS NULL OR ReportOwner = @Owner) AND (ReportType IS NULL OR ReportType = @Type)) r
JOIN   CFG.Keywords st ON st.KeywordsID = r.StatusID
JOIN   CFG.Keywords ct ON ct.KeywordsID = r.CheckTypeID
JOIN   CFG.Keywords od ON od.KeywordsID = r.OnDetectionID
LEFT JOIN CFG.Keywords ut ON ut.KeywordsID = r.UnlessCheckTypeID
WHERE  r.pick = 1 AND st.kName = 'Implemented';

DECLARE rl CURSOR LOCAL FAST_FORWARD FOR SELECT Code, Name, CheckType, OnDetect, F1, F2, Thr, Blank, UType, UF1 FROM @Rules ORDER BY Ord, Code;
OPEN rl; FETCH NEXT FROM rl INTO @Code, @Name, @Check, @OnDetect, @F1, @F2, @Thr, @Blank, @UType, @UF1;
WHILE @@FETCH_STATUS = 0
BEGIN
    -- 21/11/26: a rule's field is found ignoring _ and case, so Invoice_Date finds a field the person named InvoiceDate
    SELECT @F1 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'CFG.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@F1, '_', '')), @F1),
           @F2 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'CFG.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@F2, '_', '')), @F2),
           @UF1 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'CFG.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@UF1, '_', '')), @UF1);
    SELECT @cond = NULL, @skip = NULL, @n = NULL, @c1 = N'v.' + QUOTENAME(@F1), @c2 = N'v.' + QUOTENAME(@F2);
    IF COL_LENGTH(N'CFG.' + QUOTENAME(@ViewName), @F1) IS NULL SET @skip = CONCAT('no column ', @F1, ' in this data');
    ELSE IF @Check = 'DateBefore' AND COL_LENGTH(N'CFG.' + QUOTENAME(@ViewName), ISNULL(@F2, '')) IS NULL SET @skip = CONCAT('no column ', @F2, ' in this data');

    IF @skip IS NULL
    BEGIN
        SET @cond = CASE @Check
            WHEN 'Missing'        THEN N'NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL'
            WHEN 'NotDate'        THEN N'(NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NOT NULL AND ' + CFG.DHS_SqlDateExpr(@c1) + N' IS NULL)'
                                      + CASE WHEN @Blank = 1 THEN N' OR NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL' ELSE N'' END
            WHEN 'NotNumber'      THEN N'(NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NOT NULL AND ' + CFG.DHS_SqlNumberExpr(@c1) + N' IS NULL)'
                                      + CASE WHEN @Blank = 1 THEN N' OR NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL' ELSE N'' END
            WHEN 'DateBefore'     THEN CFG.DHS_SqlDateExpr(@c1) + N' < ' + CFG.DHS_SqlDateExpr(@c2)
            WHEN 'ZeroOrNegative' THEN CFG.DHS_SqlNumberExpr(@c1) + N' <= 0'
            WHEN 'Negative'       THEN CFG.DHS_SqlNumberExpr(@c1) + N' < 0'
            WHEN 'Outlier'        THEN N'ABS(' + CFG.DHS_SqlNumberExpr(@c1) + N' - @avg) > @thr * @sd'
            WHEN 'Duplicate'      THEN N'v.' + QUOTENAME('DupCount') + N' > 1'
        END;
        IF @cond IS NULL SET @skip = CONCAT('unknown check type ', @Check);
    END

    -- the 'unless' condition: a row is exempt only when it is clearly true (CASE ... = 1), so an empty value never exempts it
    IF @skip IS NULL AND @UType IS NOT NULL
    BEGIN
        SELECT @uc = N'v.' + QUOTENAME(@UF1), @ucond = NULL;
        IF COL_LENGTH(N'CFG.' + QUOTENAME(@ViewName), ISNULL(@UF1, '')) IS NULL SET @skip = CONCAT('no column ', @UF1, ' in this data (unless condition)');
        ELSE SET @ucond = CASE @UType
            WHEN 'Missing'        THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NULL'
            WHEN 'NotDate'        THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NOT NULL AND ' + CFG.DHS_SqlDateExpr(@uc) + N' IS NULL'
            WHEN 'NotNumber'      THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NOT NULL AND ' + CFG.DHS_SqlNumberExpr(@uc) + N' IS NULL'
            WHEN 'ZeroOrNegative' THEN CFG.DHS_SqlNumberExpr(@uc) + N' <= 0'
            WHEN 'Negative'       THEN CFG.DHS_SqlNumberExpr(@uc) + N' < 0'
        END;
        IF @skip IS NULL AND @ucond IS NULL SET @skip = CONCAT('unless condition ', @UType, ' is not available');
        IF @skip IS NULL SET @cond = N'(' + @cond + N') AND (CASE WHEN ' + @ucond + N' THEN 1 ELSE 0 END) = 0';
    END
    IF @skip IS NULL AND @Check = 'Outlier'
    BEGIN
        SET @sql = N'SELECT @avg = AVG(x), @sd = STDEV(x) FROM (SELECT x = ' + CFG.DHS_SqlNumberExpr(@c1) + N' FROM CFG.' + QUOTENAME(@ViewName) + N' v) t WHERE x IS NOT NULL;';
        EXEC sp_executesql @sql, N'@avg float OUTPUT, @sd float OUTPUT', @avg = @avg OUTPUT, @sd = @sd OUTPUT;
        IF ISNULL(@sd, 0) = 0 SET @skip = 'not enough values to judge';
    END

    IF @skip IS NULL
    BEGIN
        IF @Check = 'Duplicate'      -- counted within each source file (successive exports repeat the same invoices)
            SET @sql = N'WITH v AS (SELECT DataValidation, DataValidationStatus' + CASE WHEN @UType IS NOT NULL THEN N', ' + QUOTENAME(@UF1) ELSE N'' END + N', DupCount = COUNT(*) OVER (PARTITION BY SourceFileName, LTRIM(RTRIM(' + QUOTENAME(@F1) + N')))'
                     + N' FROM CFG.' + QUOTENAME(@ViewName) + N' WHERE NULLIF(LTRIM(RTRIM(' + QUOTENAME(@F1) + N')), '''') IS NOT NULL)'
                     + N' UPDATE v SET DataValidation = LEFT(CONCAT(v.DataValidation, ''['' + @code + ''] '' + @name + ''; ''), 2000),'
                     + N' DataValidationStatus = CASE WHEN @on = ''Reject'' OR v.DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END'
                     + N' WHERE ' + @cond + N'; SET @n = @@ROWCOUNT;';
        ELSE
            SET @sql = N'UPDATE v SET DataValidation = LEFT(CONCAT(v.DataValidation, ''['' + @code + ''] '' + @name + ''; ''), 2000),'
                     + N' DataValidationStatus = CASE WHEN @on = ''Reject'' OR v.DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END'
                     + N' FROM CFG.' + QUOTENAME(@ViewName) + N' v WHERE ' + @cond + N'; SET @n = @@ROWCOUNT;';
        EXEC sp_executesql @sql, N'@code varchar(10), @name varchar(100), @on varchar(50), @avg float, @sd float, @thr float, @n int OUTPUT',
                           @code = @Code, @name = @Name, @on = @OnDetect, @avg = @avg, @sd = @sd, @thr = @Thr, @n = @n OUTPUT;
    END

    INSERT CFG.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
    VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Rule', @Code, @Name, @OnDetect, @n,
            CASE WHEN @skip IS NOT NULL THEN 'Skipped: ' + @skip
                 WHEN @UType IS NOT NULL THEN CONCAT('unless ', @UType, ' on ', @UF1)
                 WHEN @Check = 'Outlier' THEN CONCAT('average ', FORMAT(@avg, 'N2'), ', std dev ', FORMAT(@sd, 'N2'), ', threshold ', @Thr) END);
    FETCH NEXT FROM rl INTO @Code, @Name, @Check, @OnDetect, @F1, @F2, @Thr, @Blank, @UType, @UF1;
END
CLOSE rl; DEALLOCATE rl;

-- 4b. the column map's own checks (20/11/26)
--     Load if not null = NO: a row with that field empty is rejected (kept out of the store)
--     De-duplicate = YES: those fields together are the duplicate key; every row whose key appears more than once is
--     warned (no field YES = no duplicate check)
DECLARE @mapCond nvarchar(max), @mapNames varchar(500);
SELECT @mapCond = STRING_AGG(CAST(N'NULLIF(LTRIM(RTRIM(' + QUOTENAME(DHRAWColumnName) + N')), '''') IS NULL' AS nvarchar(max)), N' OR '),
       @mapNames = LEFT(STRING_AGG(CAST(DesiredTitle AS varchar(max)), ', '), 450)
FROM   CFG.DHS_ConfigDataColumnMap
WHERE  ReportOwner = @Owner AND ReportType = @Type AND ColumnType = 'Report' AND UPPER(LoadIfNotNULL) = 'NO'
AND    DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]' AND COL_LENGTH(N'CFG.' + QUOTENAME(@RawName), DHRAWColumnName) IS NOT NULL;
IF @mapCond IS NOT NULL
BEGIN
    SET @sql = N'UPDATE CFG.' + QUOTENAME(@RawName) + N' SET DataValidation = LEFT(CONCAT(DataValidation, ''[NUL] A required field is empty; ''), 2000),'
             + N' DataValidationStatus = ''Rejected'' WHERE ' + @mapCond + N'; SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    INSERT CFG.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
    VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Rule', 'NUL', 'A required field is empty', 'Reject', @n, 'Load if not null = NO: ' + @mapNames);
END
SELECT @mapCond = NULL, @mapNames = NULL;
SELECT @mapCond = STRING_AGG(CAST(N'LTRIM(RTRIM(' + QUOTENAME(DHRAWColumnName) + N'))' AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY SourceColumnNumber),
       @mapNames = LEFT(STRING_AGG(CAST(DesiredTitle AS varchar(max)), ', ') WITHIN GROUP (ORDER BY SourceColumnNumber), 450)
FROM   CFG.DHS_ConfigDataColumnMap
WHERE  ReportOwner = @Owner AND ReportType = @Type AND ColumnType = 'Report' AND UPPER(DeDuplicateField) = 'YES'
AND    DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]' AND COL_LENGTH(N'CFG.' + QUOTENAME(@RawName), DHRAWColumnName) IS NOT NULL;
IF @mapCond IS NOT NULL
BEGIN
    -- 21/11/26 (Rab): every row whose duplicate key appears more than once is warned (group by the key, count > 1)
    SET @sql = N'WITH v AS (SELECT DataValidation, DataValidationStatus, Copies = COUNT(*) OVER (PARTITION BY ' + @mapCond + N')'
             + N' FROM CFG.' + QUOTENAME(@RawName) + N')'
             + N' UPDATE v SET DataValidation = LEFT(CONCAT(DataValidation, ''[DUP] Duplicate record ('', Copies, '' rows with this key); ''), 2000),'
             + N' DataValidationStatus = CASE WHEN DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END WHERE Copies > 1; SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    INSERT CFG.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
    VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Rule', 'DUP', 'Duplicate record', 'Warn', @n, 'De-duplicate fields: ' + @mapNames);
END

-- 5. the summary
DECLARE @Checked int, @Rejected int, @Warned int;
SET @sql = N'SELECT @c = COUNT(*), @r = SUM(CASE WHEN DataValidationStatus = ''Rejected'' THEN 1 ELSE 0 END),'
         + N' @w = SUM(CASE WHEN DataValidationStatus = ''Warned'' THEN 1 ELSE 0 END) FROM CFG.' + QUOTENAME(@RawName) + N';';
EXEC sp_executesql @sql, N'@c int OUTPUT, @r int OUTPUT, @w int OUTPUT', @c = @Checked OUTPUT, @r = @Rejected OUTPUT, @w = @Warned OUTPUT;
INSERT CFG.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RowsCounted)
VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Checked',  @Checked),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Rejected', ISNULL(@Rejected, 0)),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Warned',   ISNULL(@Warned, 0)),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Passed',   @Checked - ISNULL(@Rejected, 0) - ISNULL(@Warned, 0));

SELECT Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments FROM CFG.DHS_LogValidation WHERE RunID = @RunID ORDER BY ID;
RETURN 0;
GO


---------------------------------------------------------------------------------------------- 7. DHS_DataStoreBuild (Rab Bassi; changed: result columns on the store, runs the validation at the end)
CREATE OR ALTER PROCEDURE CFG.[DHS_DataStoreBuild]
	@inReportOwner			varchar(50)		,
	@inReportType			varchar(50)		,
	@inReportScope			varchar(50)		= null,
	@inCommand				varchar(50)     = null  --- specify REBUILDSTORE  to delete the data store
as
--- DataHub table build
--- Author : R Bassi (27/10/2017)
--- 10/11/2026  Rab / Claude  the store carries DataValidation / DataValidationStatus; ends by running DHS_BuildDataValidation
 
set nocount on

declare		@SQLCmd				varchar(max),
			@oReportOwner		varchar(50), 
			@oReportType		varchar(50), 
			@oReportScope		varchar(50), 
			@SourceTable		varchar(100), 
			@DHRAWColumnName	varchar(100), 
			@iDesiredTitle		varchar(100),
			@iDesiredType		varchar(100),
			@iDesiredLength		varchar(50),
			@DesiredDataType	varchar(50),
			@LastSourceTable	varchar(100),

			@DataStoreName		varchar(150),
			@SQLCmdline			varchar(max),
			@SQLReturnCode		int			,
			@SQLReturnText		varchar(max)	

select @oReportOwner=LTRIM(rtrim(@inReportOwner)), @oReportType=ltrim(rtrim(@inReportType)), @oReportScope=ltrim(rtrim(@inReportScope))

select @DataStoreName='CFG.DHS_AData_Store_' + @oReportOwner + '_' + @oReportType

--- check for REBUILDSTORE command processing 
if CHARINDEX('REBUILDSTORE', @inCommand )>0 BEGIN -- rebuild datastore command 
	select @SQLCmdline='drop table ' + @DataStoreName 
	exec CFG.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
END -- rebuild datastore command 

---- Check if datastore exists 
if not EXISTS (select name from sys.objects where name=@DataStoreName and type='u') BEGIN
	print 'creating table ' + @DataStoreName
	--- create the DHS_DataStore Table if it does not already exist
	select @SQLCmdline='create table ' + @DataStoreName + ' (LoadDate datetime, TransformDate datetime, ReportOwner varchar(50), ReportType varchar(50),  SourceTable varchar(100), SourceFileName varchar(200), SourceProcessDate	datetime)'
	exec CFG.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
end

--- drop table #ColumnNames

--- now get a list of columns that need to be added 
---drop table #ColumnNames

select	ReportOwner,SourceTable, ColumnType, ColumnNumber, DesiredTitle , DesiredType, DesiredLength 
into #ColumnNames
from (
	select ColumnType, min(ColumnNumber) as 'ColumnNumber',	ReportOwner, SourceTable, DesiredTitle,	DesiredType,	DesiredLength
	from 
	(
		select	distinct ColumnType, SourceColumnNumber as 'ColumnNumber', 'ReportOwner' as 'ReportOwner',	'DHS_ConfigDataColumnMap_System' as 'SourceTable',	DesiredTitle as 'DesiredTitle',		DesiredType,		DesiredLength
		from	CFG.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		and		ColumnType='System'
		union
		select	distinct ColumnType, SourceColumnNumber as 'ColumnNumber', 'ReportOwner' as 'ReportOwner',	'DHS_ConfigDataColumnMap_Report' as 'SourceTable',	DesiredTitle as 'DesiredTitle',		DesiredType,		DesiredLength
		from	CFG.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		and		ColumnType='Report'
		union
		select	DISTINCT 'CustomFields', FieldOrder as 'ColumnNumber',	'ReportOwner',						'DHS_ConfigCustomFields' as 'SourceTable',		replace(FieldName,' ','') as 'DesiredTitle',	FieldType,	FieldLength
		from	CFG.DHS_ConfigCustomFields
		where 	ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
	) as ResA
	group by ReportOwner, SourceTable, ColumnType, DesiredTitle,	DesiredType,	DesiredLength
) as RES1
where DesiredTitle not in (
	select	c.name
	from	sys.objects o
	join	sys.columns c on o.object_id=c.object_id
	where	o.type='U'
	and		o.name=@DataStoreName
	)
order by SourceTable desc,ColumnType, ColumnNumber

/*
select * from #ColumnNames
order by SourceTable desc,ColumnType, ColumnNumber
*/



---###
--- Now go through the list of columns that need setting up 
DECLARE		CSR_DataFieldsForTable CURSOR  
FOR			select		ReportOwner,	SourceTable,	DesiredTitle,		DesiredType,		DesiredLength 
			from		#ColumnNames
			order  by	ReportOwner, SourceTable desc, ColumnNumber,	DesiredTitle
			
OPEN CSR_DataFieldsForTable
FETCH NEXT FROM CSR_DataFieldsForTable INTO @oReportOwner, @SourceTable, @iDesiredTitle, @iDesiredType, @iDesiredLength
WHILE (@@FETCH_STATUS=0) BEGIN  -- read through Columns to be added

	select	@oReportOwner=		rtrim(@oReportOwner), 
			@SourceTable=		rtrim(@SourceTable) , 
			@iDesiredTitle=		rtrim(@iDesiredTitle), 
			@iDesiredType=		rtrim(@iDesiredType) , 
			@iDesiredLength=	rtrim(@iDesiredLength)


	select @DesiredDataType=
			case	when @iDesiredType='CHAR' OR 
						 @iDesiredType='Varchar'	then 'varchar(' + @iDesiredLength + ')'
					when @iDesiredType='INT'		then 'INT'
					when @iDesiredType='DATETIME'	then 'DATETIME'
					when @iDesiredType='DATE'		then 'DATETIME'
					when @iDesiredType='REAL'		then 'REAL'
					when @iDesiredType='Number'		then 'REAL'
					when @iDesiredType='Money'		then 'Money'
					else  'varchar(100)'
			END

	select @SQLCmdline='Alter Table ' + @DataStoreName + ' ADD ' + rtrim(@iDesiredTitle) + ' ' + @DesiredDataType + ' null'
--- select '###>', @SQLCmdline
	exec CFG.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output 
--- select '###>', @SQLCmdline, 	@SQLReturnCode
	FETCH NEXT FROM CSR_DataFieldsForTable INTO @oReportOwner, @SourceTable, @iDesiredTitle, @iDesiredType, @iDesiredLength
END -- read through Columns to be added
CLOSE		CSR_DataFieldsForTable
DEALLOCATE	CSR_DataFieldsForTable

drop table #ColumnNames

--- the store keeps each row's validation result (warnings are loaded; rejected rows are not)
if COL_LENGTH(@DataStoreName, 'DataValidation') is null BEGIN
	select @SQLCmdline='alter table ' + @DataStoreName + ' add DataValidation varchar(2000) null, DataValidationStatus varchar(10) null'
	exec CFG.DHS_RunSQL @SQLCmdline=@SQLCmdline, @SQLReturnCode=@SQLReturnCode output, @SQLReturnText=@SQLReturnText output
END

--- check the raw data against the validation rules (CFG.DHS_ConfigValidationRules)
exec CFG.DHS_BuildDataValidation @inReportOwner=@inReportOwner, @inReportType=@inReportType
GO

---------------------------------------------------------------------------------------------- 8. DHS_DataStoreLoad (Rab Bassi; changed: skips Rejected rows, carries the results, reads dates with DHS_SqlDateExpr, logs rows loaded)
CREATE OR ALTER PROCEDURE CFG.DHS_DataStoreLoad
	@inReportOwner			varchar(70)		,
	@inReportType			varchar(70)		,
	@inReportScope			varchar(70)		= null,
	@inCommand				varchar(70)     = null,  --- specify REBUILDSTORE  to delete the data store
	@Debugmode				varchar(5)		='No'
	as
--- DataHub table build
--- Author : R Bassi (27/10/2017)
--- 10/11/2026  Rab / Claude  rows the validation Rejected are not loaded; DataValidation / DataValidationStatus are carried
---                            into the store; dates read with CFG.DHS_SqlDateExpr (dd/mm/yyyy, yyyy-mm-dd, Excel day numbers);
---                            rows loaded logged in CFG.DHS_LogValidation
 
set nocount on
set dateformat dmy

select @Debugmode='Yes'

declare		@SQLCmd				varchar(max),
			@TargetTable		varchar(100),
			@ColumnType			varchar(10),
			@ReportOwner		varchar(70), 
			@SourceTable		varchar(70), 
			@DHRAWColumnName	varchar(100), 
			@iDesiredTitle		varchar(100),
			@iDesiredType		varchar(100),
			@iDesiredLength		varchar(50),
			@DesiredDataType	varchar(MAX),
			@DeDuplicateField	varchar(70),
			@LoadIfNotNULL		varchar(10),
			@LastSourceTable	varchar(100),
			@LastTargetTable	varchar(100),
			@LastReportOwner varchar(100),


			@Insertfields		varchar(max),
			@selectfields		varchar(max),
			@DeDeupFields		varchar(max),
			@NewFieldCheck		varchar(70),
			@MSGPrefix			varchar(70),
			@MsgText			varchar(max),
			@ModuleName			varchar(70),
			@TotalRowCount		int,

			@LoadReportOwner	varchar(70),
			@oReportOwner		varchar(70), 
			@oReportType		varchar(70), 
			@oReportScope		varchar(70), 
			@DataStoreName		varchar(150),
			@SQLCmdline			varchar(max),
			@SQLReturnCode		int			,
			@SQLReturnText		varchar(max)	



select	@LastTargetTable='',@LastSourceTable='',  @LastReportOwner='' , @SQLCmd='', 
		@ModuleName		=rtrim(OBJECT_NAME(@@PROCID))

select @oReportOwner=LTRIM(rtrim(@inReportOwner)), @oReportType=ltrim(rtrim(@inReportType)), @oReportScope=ltrim(rtrim(@inReportScope))

select @DataStoreName='CFG.DHS_AData_Store_' + @oReportOwner + '_' + @oReportType


select	@MSGPrefix		=' ', @Debugmode='YES'


if @Debugmode='Yes' BEGIN --- write processing the info to the log
	select @MsgText=@MSGPrefix + '===> Processing ' + @ModuleName + ' LoadReportOwnerSource=' + @LoadReportOwner 
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
END  --- write processing the info to the log



--- get a list of the data fields that needs to be copied across and add a trailer line
DECLARE		CSR_DataFieldsForTable CURSOR  
FOR		select	@DataStoreName as 'TargetTable', ColumnType,  ReportOwner, SourceTable, DHRAWColumnName, 	replace(DesiredTitle,' ','') as 'DesiredTitle',	DesiredType,	DesiredLength,	DeDuplicateField, LoadIfNotNULL 
		from	CFG.DHS_ConfigDataColumnMap
		where	ForDataHub=1
		and		ReportOwner=@oReportOwner
		and		ReportType=@oReportType 
		union
		select	@DataStoreName as 'TargetTable', null, null, 'ZZZENDOFLISTZZZ' as 'SourceTable' , null, 	null, null,	null, null, null
		order by SourceTable, ColumnType desc


		
OPEN CSR_DataFieldsForTable
FETCH NEXT FROM CSR_DataFieldsForTable INTO   @TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
WHILE (@@FETCH_STATUS=0) BEGIN  -- read through Columns to be added
	if @Debugmode='Yes' BEGIN --- write processing the info to the log
		select @MsgText=@MSGPrefix + '---- Processing Column : ReportOwner=' + RTRIM(@ReportOwner) + ', Target table=' + rtrim(@TargetTable) +', for field	' + rtrim(@SourceTable) + '.'+ rtrim(@DHRAWColumnName)
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	END  --- write processing the info to the log

	if @LastSourceTable<>@SourceTable BEGIN  --- Sourcetable change
		--- A new source table  so copy the data over to the datastore
		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '-->> Process Table : ' + @LastSourceTable+ ' + so copy data from ' + rtrim(@LastSourceTable) + ' to ' +  rtrim(@LastTargetTable)
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log

		if @Insertfields<>'' AND (@LoadReportOwner is null OR @LoadReportOwner=@LastReportOwner) BEGIN --- insert data if this table has been selected or by default all 	

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix +  '---> ReportOwner Data loaded : Requested LoadSupplierName= ' + rtrim(@LoadReportOwner) + ',  This ReportOwner=' + rtrim(@LastReportOwner) 
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log


			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '----  Fields to be loaded ' + rtrim(@Insertfields) 
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '----  Delete data from ' + rtrim(@LastTargetTable) + ' for data from ' +  rtrim(@LastSourceTable) 
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

			--- First delete the data from the store
			select @SQLCmd='delete ' + @LastTargetTable + ' where SourceTable = ''' + @LastSourceTable + ''''
			exec (@SQLCmd)
			select @TotalRowCount=@@ROWCOUNT

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + '---  ' + @SQLCmd
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log

		
			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- copy Data for table ' + @LastTargetTable
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log
			select @SQLCmd='insert into ' + @LastTargetTable + ' ' + SUBSTRING(@Insertfields,1,LEN(@Insertfields)-1) + ') '
			select  @SQLCmd=@SQLCmd + ' select ''' + rtrim(@LastSourceTable)+ ''' as ' + SUBSTRING(@selectfields,1,len(@selectfields)-1) + ' from ' + @LastSourceTable + ' where isnull(DataValidationStatus, '''') not in (''Rejected'', ''Excluded'')'   -- 20/11/26: Excluded = a user kept the row out
			exec (@SQLCmd)
/*
select '###',@SQLCmd
select @Insertfields
select @selectfields
select @LastSourceTable
*/

			select @TotalRowCount=@@ROWCOUNT
			insert CFG.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RowsCounted)
			values (newid(), getdate(), @oReportOwner, @oReportType, @LastSourceTable, 'Load', 'Loaded', @TotalRowCount)
			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + '---  ' + @SQLCmd
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log


			if @DeDeupFields <>'' BEGIN --- Now process desup if it is needed
				if @ReportOwner='HPE'  select '==>>>****=',@DeDeupFields 	
				
			END --- Now process desup if it is needed


		END --- insert data
		ELSE BEGIN --- ReportOwner not specified no Data loaded

			if @Debugmode='Yes' BEGIN --- write processing the info to the log
				select @MsgText=@MSGPrefix + '---* ReportOwner not specified no Data loaded : Requested LoadSupplierName= ' + rtrim(@LoadReportOwner) + ',  This ReportOwner=' + rtrim(@LastReportOwner)
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
			END  --- write processing the info to the log
		END --- ReportOwner not s01pecified no Data loaded


		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '-->> END Process Table : ' + @LastSourceTable+ ' now re-initilise the variables' 
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log

		--- now re-initilise the variables
		select  @Insertfields='(SourceTable, ReportOwner, SourceFileName,SourceProcessDate,LoadDate,DataValidation,DataValidationStatus,', 
				@selectfields='SourceTable, ReportOwner, SourceFilename, ProcessDate,getdate() as ''LoadDate'',DataValidation,DataValidationStatus,',
				@DeDeupFields=''
		select @LastSourceTable=rtrim(@SourceTable), @LastTargetTable=Rtrim(@TargetTable), @LastReportOwner=@ReportOwner

	END		--- Sourcetable change

	select @DesiredDataType=
		case	when @iDesiredType='CHAR'					then 'varchar(' + @iDesiredLength + ')'
				when @iDesiredType='varchar'				then 'varchar(' + @iDesiredLength + ')'
				when @iDesiredType='INT'					then 'Int'
				when @iDesiredType='Date'					then 'DateTime'
				when @iDesiredType='Datetime'				then 'DateTime'
				when @iDesiredType in ('REAL','Number') 	then 'real'
				when @iDesiredType='Money'					then 'money'
				else  'varchar(100)'
		END

	if @Debugmode='Yes' BEGIN --- write processing the info to the log
		select @MsgText=@MSGPrefix + '---- Defined Desired Type attributes :' + @DesiredDataType
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	END  --- write processing the info to the log


	select	@NewFieldCheck=c.name 
	from	sys.objects o  
	join	sys.columns c on o.object_ID=c.Object_ID
	where	o.name = rtrim(SUBSTRING(@DataStoreName,charindex('.',@DataStoreName)+1,999))
	and		c.name = @iDesiredTitle
	
	if 	@NewFieldCheck is null BEGIN --- check if this is a new field 
		--- Add the field to the DataStore
		if @Debugmode='Yes' print '---  Adding new field ' +  @iDesiredTitle + ' '+ @DesiredDataType + ' NULL' 
		select  @SQLCmd='ALTER TABLE ' + @LastTargetTable + ' ADD '+ @iDesiredTitle + ' '+ @DesiredDataType + ' NULL' 
		exec (@SQLCmd)
		select @TotalRowCount=@@ROWCOUNT

		if @Debugmode='Yes' BEGIN --- write processing the info to the log
			select @MsgText=@MSGPrefix + '---- Rows Affected :' + cast(@TotalRowCount as varchar(8)) + 'SQLCMD=' +  @SQLCmd
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END  --- write processing the info to the log
	END --- check if this is a new field 


 
	--- now build cast command for select command 
	select @DesiredDataType=
			case	when @iDesiredType='CHAR' OR 	@iDesiredType='varchar'	then 'cast(' + @DHRAWColumnName  + ' as ' + 'varchar(' + @iDesiredLength + '))'
					when @iDesiredType='INT'					then 'cast(' + @DHRAWColumnName  + ' as Int )'
					when @iDesiredType in ('Date','Datetime')	then CFG.DHS_SqlDateExpr(@DHRAWColumnName)
					when @iDesiredType in ('REAL','Number','Money') 	then 'case
																		when Try_Cast(replace(trim( '+ @DHRAWColumnName	+ ' ),'' '','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),'' '','''' ) as real)
																		when Try_Cast(replace(trim( '+ @DHRAWColumnName	+ ' ),'','','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),'','','''' ) as real)
																		when Try_Cast(replace(rtrim(ltrim( '+ @DHRAWColumnName	+ ' )),''-'','''') as real) is not null then cast(replace(rtrim(ltrim(  '+ @DHRAWColumnName	+ '  )),''-'','''' ) as real)
																		when '+ @DHRAWColumnName	+ ' is null then cast(0 as real)
																		when TRY_CAST( '+ @DHRAWColumnName	+ ' as real ) is not null then cast('+ @DHRAWColumnName	+ ' as real)
																		else NULL
																	end' 
					when @iDesiredType='Money'					then 'case when TRY_PARSE('+ @DHRAWColumnName+' as money)		is not null  then  cast(' + @DHRAWColumnName  + ' as money ) ELSE null END'
					else  'cast(' + @DHRAWColumnName  + ' as ' + 'varchar(max))'
					
			END
--- select '###in>',@TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
--- select '###fields>',charindex(@iDesiredTitle, @Insertfields),@iDesiredTitle,@Insertfields
	--- check if this field is already in the list of fields
---  tester when a filed ended with the same name select concat('',@iDesiredTitle,','), @Insertfields, charindex(concat('',@iDesiredTitle,','), @Insertfields)
	if charindex(concat('',@iDesiredTitle,','), @Insertfields)=0 BEGIN  -- new field to be added to the insert list

		select	@Insertfields	=@Insertfields + ''+@iDesiredTitle+'' + ',' ,
				@selectfields	=@selectfields + @DesiredDataType + ','

		select @MsgText=@MSGPrefix + '---- Adding to INSERT field list :' + @Insertfields
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

		select @MsgText=@MSGPrefix + '---- Adding to SELECT field list :' + @selectfields
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


		if @DeDuplicateField ='Yes' BEGIN  -- Check is this is dedup field
			select @DeDeupFields	=@DeDeupFields + @DHRAWColumnName + ','

			select @MsgText=@MSGPrefix + '---- Adding to DEDUP field list :' + @DeDeupFields
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

		END -- Check is this is dedup field


	end -- new field to be added to the insert list

	
	FETCH NEXT FROM CSR_DataFieldsForTable INTO  @TargetTable,	@ColumnType, @ReportOwner, @SourceTable, @DHRAWColumnName, @iDesiredTitle, @iDesiredType, @iDesiredLength, @DeDuplicateField, @LoadIfNotNULL
END -- read through Columns to be added

CLOSE		CSR_DataFieldsForTable
DEALLOCATE	CSR_DataFieldsForTable
GO

---------------------------------------------------------------------------------------------- 9. DHS_ImportFile (Rab Bassi; changed: new RAW tables get the two result columns)
CREATE OR ALTER PROCEDURE CFG.[DHS_ImportFile]
	@inFileName				varchar(200),
	@inReportOwner			varchar(70)		= null,
	@inReportType			varchar(70)		= null,
	@inReportScope			varchar(70)		= null,
	@inPeriodStart			date			= null,
	@inPeriodEnd			date			= null,
	@inFieldsep				varchar(1)		='~',
	@inReportScopeKeyField	varchar(3)		='No',
	@inDataHeaderLine		int				= 1,
	@DebugMode				int				= 0,
	@DataPoint1Value		varchar(500)	=null,
	@DataPoint2Value		varchar(500)	=null,  
	@inFileQueuePath		varchar(100)	= 'C:\Temp\OutTrac\import',
	@inCommand				varchar(50)		= null,		--- BULKIMPORT: read the file from @inFileQueuePath with BULK INSERT (the scripted imports)
														--- otherwise: read the lines the portal staged in <raw table>_Temp (LineNumber, LineText)
	@inOrganisationID		nvarchar(20)	= null,		--- the organisation the data belongs to (written on every raw row)
	@inOrganisationName		nvarchar(200)	= null,
	@inDataDate				date			= null,		--- the date the data relates to (e.g. the extract or transaction date), given by the user
	@inFileDate				datetime		= null		--- the file's own date (last modified)

as
--- 20/11/2026  Rab / Claude  every raw row carries OrganisationsID, OrganisationName, SourceDataDate and SourceFileDate (system
---                            columns, also in the column map); the column check reports every mismatch and every missing
---                            column (it used to stop at the first), and a file that fails adds nothing to the column map.
--- 13/11/2026  Rab / Claude  @inCommand: BULKIMPORT reads the file as before; without it the header and data lines come from the
---                            staging table <raw table>_Temp that the portal filled (CFG.Data_Upload STAGE), split on @inFieldsep,
---                            so no bulk rights or file access are needed (and it works on Azure SQL). The table is dropped afterwards.
---                            An earlier import of the same file (ReportOwner, ReportType, SourceFileName) is replaced, not added to.

-----------------------------------------------------------------------------------------------------------------
--- DataHub Importer of variable column files   
--- Import file from source file folder and copies data to the RAW tables
---
--- 1) Source data files are deposited in a specific location SasDataHub\DataFiles
--- 2) They need to be in CSV format with a delimiter of ~
--- 3) The Import module will pick up source files analyse the header 
--- 4) Create a RAW Table for the RepType and template if it does not already exisit
--- 5) Import the data into the RAW table 
--- 6) Update the Master Column Map to list the row header that were imported
---
--- Referenced objects 
--- DHS_LogEvent						- Log messages of activity
--- DHS_AData_Raw_DataTemp_HeaderLine			- Temp table for Header of file to be imported
--- DHS_AData_Raw_DataTemp_DataLine			- Temp table for date in the file to be imported
--- DHS_LogDataProcessing				- Process status result 
---	DHS_ConfigDataColumnMap				- List of Fields imported from file to be imported
--- DHS_AData_Raw_Data_*						- Data from file to be imported

---
--- Author : R Bassi (27/10/2017)
-----------------------------------------------------------------------------------------------------------------
---  Date        Version     Author         Decription
--- ----------   -------     -----------    -----------------------------------------------------------------------
--- 10/01/2019   V2.0        R Bassi        Added documentation lines
--- 10/11/2026   V2.1        Rab / Claude   new RAW tables get DataValidation varchar(2000) and DataValidationStatus varchar(10) 



-----------------------------------------------------------------------------------------------------------------


set dateformat dmy
--- Declare the working variables 
declare	@oReportOwner					varchar(50),
		@oSourceFileName				varchar(500),
		@oReportType					varchar(50),
		@oReportScope					varchar(50),
		@oSourcePeriodStart				datetime, 
		@oSourcePeriodEnd				datetime, 
		@oSourceTable					varchar(100),
		@oSourceView					varchar(100),
		@oDataKey						varchar(200),
		@oSourceColumnNumber			int,
		@oSourceColumnName				varchar(500),
		@oSourceColumnType				varchar(50),
		@oSourceColumnLength			varchar(50),
		@oDHRAWColumnName				varchar(100),
		@oDHColumnName					varchar(100),
		@oTransformationTitle			varchar(100),

		@oForDataHub					bit,
		@oDesiredTitle					varchar(50),
		@oDeDuplicateField				varchar(50),
		@oDesiredType					varchar(10),
		@oDesiredLength					int,
		@oLoadIfNotNULL					varchar(10),
		@oForHubAutoDetect				varchar(50),

		--------------------------------------------
		@cForDataHubChk					int,
		@cForDataHub					bit,
		@cDesiredTitle					varchar(50),
		@cDeDuplicateField				varchar(50),
		@cDesiredType					varchar(10),
		@cDesiredLength					int,
		@cLoadIfNotNULL					varchar(10),
		@cForHubAutoDetect				varchar(50),

		--------------------------------------------  
		@ModuleName						varchar(50),
		@MSGPrefix						varchar(50),
		@MsgText						varchar(max),
		@ProcessDate					datetime,
		@inFile							varchar(200),
		@SQLCmd							varchar(max),
		@ProcessingDate					varchar(19),
		@ProcessRawRecords				int,
		
		@SQLAllCreateFieldList			varchar(max),
		@SQLNewFieldList				varchar(max),
		@SQLViewFieldList				varchar(max),
		@SQLAllFieldList				varchar(max),

		@InHeader						varchar(max),
		@InBlankColumnCounter			int,
		@WorkHeader						varchar(max),
		@ColCnt							int,
		@Cpos							int,
		@CheckFlag						varchar(100),
		@ErrorFlag						varchar(200),
		@ErrorCode						int,
		@ProcessFlag					varchar(100),
		@ReportOwnerChk					varchar(100),
		@SourceColumnNameCHK			varchar(500),
		@MaxColumnsCnt					int,
		@DesiredDataType				varchar(100),
		@ReportOwnerCreateRawFileFields varchar(1000),
		@ReportOwnerRawFileFields		varchar(1000),
		@ReportScopeKeyFieldValue		varchar(3),
		@ColumnMapRawFields				varchar(1000),
		@TotalFileRecords				bigint,
		@TotalRepTypeRAWRecords		bigint,

		@DataPoint1String			varchar(max) ,
		@DataPoint2String			varchar(max) 

 
select @DebugMode=5  ---- <<<<<<<<<<<<<<<<
set nocount on

--- Initilise Set some needed variables
select	@inReportScope			=REPLACE(ltrim(rtrim(@inReportScope)),' ','_'),
		@inReportType			=REPLACE(ltrim(rtrim(@inReportType)),' ','_'),
		@inReportOwner			=REPLACE(ltrim(rtrim(@inReportOwner)),' ','_'),
		@oSourceFileName		=ltrim(rtrim(@inFileName)), 
		@oSourcePeriodStart		=@inPeriodStart,
		@oSourcePeriodEnd		=@inPeriodEnd,

		@ModuleName				=OBJECT_NAME(@@PROCID),
		@MSGPrefix				='',
		@ErrorFlag				='',
		@ErrorCode				=0,
		@ProcessDate			=getdate(),
		---@inFile					=concat(rtrim(@inFileQueuePath),'\',rtrim(@inFileName)),
		@inFile					=concat(rtrim(@inFileQueuePath),'\',rtrim(@InReportOwner), '\', rtrim(@InReportType),'\', rtrim(@oSourceFileName)),
		@ReportOwnerCreateRawFileFields	=		'ProcessDate datetime, ReportOwner varchar(50), ReportType varchar(50), ReportScope varchar(50), SourceFileName varchar(200), SourcePeriodStart datetime, SourcePeriodEnd datetime, DataPoint1 varchar(500), DataPoint2 varchar(max),  ',
		@ReportOwnerRawFileFields		=		'ProcessDate, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, DataPoint1, DataPoint2, ',
		@ColumnMapRawFields				=		'ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, DataPoint1, DataPoint2, SourceTable, SourceView, DataKey, SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength, DHRAWColumnName, DHColumnName, ForDataHub, DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL',
		@TotalFileRecords		=0,
		@TotalRepTypeRAWRecords=0,
		@InBlankColumnCounter	=0

if @inReportScopeKeyField ='Yes'	select @ReportScopeKeyFieldValue	=	rtrim(@inReportScope)
else								select @ReportScopeKeyFieldValue		=	'%'

--- the organisation and dates every raw row carries (system columns; also added to an existing raw table)
--- 21/11/2026: and SourceRowNumber, the row the record was on in the file (as Excel numbers rows: the header is row 1);
--- the portal stages each record under that number. BULKIMPORT leaves it empty.
declare	@SysCreateFields	varchar(400)	= 'OrganisationsID nvarchar(20) null, OrganisationName nvarchar(200) null, SourceDataDate date null, SourceFileDate datetime null, SourceRowNumber int null, ',
		@SysFields			varchar(200)	= 'OrganisationsID, OrganisationName, SourceDataDate, SourceFileDate, ',
		@SysValues			nvarchar(800)	= concat(
			case when @inOrganisationID is null then 'null' else concat('N''', replace(@inOrganisationID, '''', ''''''), '''') end, ',',
			case when @inOrganisationName is null then 'null' else concat('N''', replace(@inOrganisationName, '''', ''''''), '''') end, ',',
			case when @inDataDate is null then 'null' else concat('''', convert(varchar(10), @inDataDate, 23), '''') end, ',',
			case when @inFileDate is null then 'null' else concat('''', convert(varchar(23), @inFileDate, 126), '''') end, ','),
		@MissingCols		int

--- set the file format 
select  @oReportType=@inReportType, @oReportOwner=rtrim(@inReportOwner), @oReportScope=rtrim(@inReportScope)
select 	@oSourceTable			=CONCAT('CFG.DHS_AData_Raw_Data_',concat(RTRIM(@oReportOwner),'_',rtrim(@oReportType)))
select	@oSourceView			=CONCAT('CFG.DHS_AllData_Data_View_',concat(RTRIM(@oReportOwner),'_',rtrim(@oReportType)))

--- write processing the info to the log
select @MsgText='=== --------------------------------------------------------------------------- '
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


--- write processing the info to the log
select @MsgText='=== Processing File: ' + @inFileName
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText

--- write processing the info to the log
select @MsgText='--- Initilise Set some needed variables'
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


--- write processing the info to the log
select @MsgText=concat('--- Processing File:',@inFileName,
				' ReportOwner:',rtrim(@oReportOwner),
				' ReportType:',rtrim(@oReportType),
				' ReportScope:', rtrim(@oReportScope),
				' Period:',	rtrim( CONVERT(varchar(10), @inPeriodStart,	120)),
				'/',		rtrim( CONVERT(varchar(10), @inPeriodEnd,	120)),
				' RAWDestination:' + @oSourceTable ,
				' Full path:',@InFile,
				'ReportScopeKeyFieldValue:',rtrim(@ReportScopeKeyFieldValue) )
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText

--- write processing the info to the log
select @MsgText='--- Drop the old RAW headerline working tables'
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText

--- Drop the old RAW headerline working tables
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_HeaderLine' and s.name		=	'CFG')   drop  table CFG.DHS_AData_Raw_DataTemp_HeaderLine
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_DataLines' and s.name		=	'CFG')   drop  table CFG.DHS_AData_Raw_DataTemp_DataLines

--- put in place the record into the Processlog to show we started processing a file -------------------------------------------------------------------------
select @ProcessingDate=convert(varchar(19), getdate(),109)
select @SQLCmd='insert into CFG.DHS_LogDataProcessing ('  + RTRIM(@ReportOwnerRawFileFields) + 
						'ProcessStatus, FileRecords, FileRawRecords) ' +
					' select '''+ rtrim(@ProcessingDate) + ''',''' + rtrim(@oReportOwner) + ''','''+ rtrim(@oReportType) + ''',''' + rtrim(@oReportScope) +  ''','''+  rtrim(@oSourceFileName) +''',''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + ''',''' +  rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) + ''' ,' 
if @DataPoint1Value is not null select @DataPoint1String='''' + rtrim(@DataPoint1Value) + ''','
ELSE select @DataPoint1String = 'null,'

if @DataPoint2Value is not null select @DataPoint2String='''' + rtrim(@DataPoint2Value) + ''','
ELSE select @DataPoint2String = 'null,'

--- add it to the sql command like 
select @SQLCmd = @SQLCmd + @DataPoint1String
select @SQLCmd = @SQLCmd + @DataPoint2String
select @SQLCmd=@SQLCmd + '-99,-99, -99'
																																																																		
exec (@SQLCmd) 			
-- write processing the info to the log
select @MsgText='--- Writing DataProcessing Event place holder SQLCMD:' + @SQLCmd
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


-----------------------------------------------------------------   Get the header from the file   ----------------------------------------------------------
--- get the first line of the files which is assumed to be a column header line 
--- write processing the info to the log
select @MsgText='--- create the raw headerline table '
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText


--- create the raw headerline table 
create table CFG.DHS_AData_Raw_DataTemp_HeaderLine (HeaderNames varchar(max));
-- build bcp command to bcp in the first line of the file 

--- write processing the info to the log
select @MsgText='--- Import from file to temp headerline table from '+  rtrim(@InFile) 
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=3, @MsgText=@MsgText


if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) > 0 BEGIN --- read the header from the file
	select @SQLCmd='bulk insert CFG.DHS_AData_Raw_DataTemp_HeaderLine from ''' + rtrim(@inFile) + ''' with (FirstRow = ' + cast(@inDataHeaderLine as varchar(4)) + ' , LastRow = ' + cast(@inDataHeaderLine as varchar(4)) + ', FieldTerminator = ''' + @inFieldsep +''', RowTerminator = ''\n'')'
END
ELSE BEGIN --- read the header from the lines the portal staged
	if OBJECT_ID(@oSourceTable + '_Temp') is null BEGIN
		select @ErrorCode=50001, @ErrorFlag='ERR No staged lines in ' + @oSourceTable + '_Temp (upload the file first, or use @inCommand=BULKIMPORT)'
		exec CFG.DHS_LogEvent @MsgSource=@ModuleName, @MsgLevel=1, @MsgText=@ErrorFlag
		raiserror('%s', 16, 1, @ErrorFlag)
		return 1
	END
	select @SQLCmd='insert into CFG.DHS_AData_Raw_DataTemp_HeaderLine (HeaderNames) select LineText from ' + @oSourceTable + '_Temp where LineNumber = ' + cast(@inDataHeaderLine as varchar(4))
END

--- write the info to the log
select @MsgText='--- Bulk Insert Header SQLCmd:' + @SQLCmd
exec CFG.DHS_LogEvent @MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
--- Execute the bcp command
exec (@SQLCmd)


-- Okay now the raw table contains the header line , now we need to relabel the headlines to valid DB columns names
select	@InHeader=rtrim(HeaderNames)
from	CFG.DHS_AData_Raw_DataTemp_HeaderLine

-----------------------------------------------------------------   Process headerline from the file   ----------------------------------------------------------
-- Replace characters that are not ro be permitted in the header
-- removed as column header may have a leading or training blank - wee now be done later        select 	@InHeader=replace(@InHeader,' ','_') 
select	@InHeader=replace(@InHeader,'.','')
select	@InHeader=replace(@InHeader,'-','')	
select	@InHeader=replace(@InHeader,':','')	
select	@InHeader=replace(@InHeader,'á','')	
select	@InHeader=replace(@InHeader,'(','')	
select	@InHeader=replace(@InHeader,')','')	
select	@InHeader=replace(@InHeader,'[','')	
select	@InHeader=replace(@InHeader,']','')	
select	@InHeader=replace(@InHeader,'/','')	
select	@InHeader=replace(@InHeader,'?','')	
select	@InHeader=replace(@InHeader,'"','')	
select	@InHeader=replace(@InHeader,'#','')	
select	@InHeader=replace(@InHeader,'!','')	
select	@InHeader=replace(@InHeader,'+','')	
select	@InHeader=replace(@InHeader,'#','')	
select	@InHeader=replace(@InHeader,'''','')	
select	@InHeader=replace(@InHeader,'ÔÇé','')	
select	@InHeader=replace(@InHeader,'ª','')
select	@InHeader=replace(@InHeader,'ÔÇÖ','')
select	@InHeader=replace(@InHeader,'ÔÇô','')
select	@InHeader=replace(@InHeader,',','')
select	@InHeader=replace(@InHeader,'á','')
select	@InHeader=replace(@InHeader,'û','')
select	@InHeader=replace(@InHeader,'Æ','')
select	@InHeader=replace(@InHeader,'IÆm','')
select	@InHeader=replace(@InHeader,0X09,'')
select	@InHeader=replace(@InHeader,0X0A,'')
select	@InHeader=replace(@InHeader,':','_')
select	@InHeader=replace(@InHeader,'?','')

--- write the info to the log
select @MsgText='--- @Inheader=' + @InHeader
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

if substring(@inHeader,1,3)='n++' select	@InHeader=rtrim(substring(@InHeader,4,len(@InHeader)))

--- write the info to the log
select @MsgText='--- @Inheader=' + @InHeader
exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
  
select @WorkHeader=trim(@InHeader), @Colcnt=0, @ErrorFlag=null, @ProcessFlag='', 
					@DesiredDataType='', @SQLAllCreateFieldList='', @SQLNewFieldList='', @SQLViewFieldList='', @SQLAllFieldList=''

-- now build the column name in @SQLBuildImportDataTable
WHILE	len(@WorkHeader)>0 AND @ErrorCode in (0, 100) BEGIN -- break out the headerline (100 = a column mismatch: carry on, to report them all)
	
	--- debug select '>>>>>',  len(@WorkHeader) , Len(@InHeader), @WorkHeader, @InHeader
	select @Cpos=charindex(@inFieldsep,@WorkHeader), @Colcnt=@Colcnt+1, @CheckFlag=null
	select @oSourceColumnNumber=@ColCnt
		
	if @Cpos>0 BEGIN --- there are multiple field names left in the workheader
		select	@oSourceColumnName		= replace(trim(substring(@WorkHeader,1,@Cpos-1)),' ','_'), 
				@WorkHeader	= trim(substring(@WorkHeader,@Cpos+1,len(@Inheader)))
	END --- there are multiple field names left in the workheader
	ELSE BEGIN --- This is the last fieldname
		select	@oSourceColumnName		= replace(trim(@WorkHeader),' ','_'), @WorkHeader	= ''
	END --- This is the last fieldname

	if @oSourceColumnName='' BEGIN -- Column name not found 
		--- could not see a column name - so set it as Blank column number
		select @InBlankColumnCounter=@InBlankColumnCounter+1
		select @oSourceColumnName=CONCAT('BlankColumn', ltrim(rtrim(cast(@InBlankColumnCounter as varchar(5)))))
		---select @ErrorCode=102, @ErrorFlag='*** No Column name found Column Number:' + CAST(@ColCnt as varchar(6))

	END -- Column name not found 


	--- --- change any disallowed characters
	---select @oSourceColumnName=REPLACE(@oSourceColumnName,',','_')
	


	select	@oDHRAWColumnName	=concat('C',format(@Colcnt, '00000'))
	--- Make a note of this field name 
	select	@oDataKey			=concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName)

	--- check if this reportowner and reporttype is already known in the column map
	select	@ReportOwnerChk	=ReportOwner
	from	CFG.DHS_ConfigDataColumnMap 
	where	ReportOwner		=@oReportOwner
	and		ReportType		=@oReportType
	and		ReportScope		like @ReportScopeKeyFieldValue
	and		ColumnType		='Report'

	select @DesiredDataType=
		case 
			when	@oDesiredType='money'								then	'money'
			when	@oDesiredType='datetime'							then	'datetime'
			when	@oDesiredType='number'								then	'float'
			when	@oDesiredType='integer'								then	'int'
			when	@oDesiredType='char'	and @oDesiredLength>4000	then	'varchar(' + rtrim(cast(@oDesiredLength as varchar(4))) + ')'
			when	@oDesiredType='char'								then	'varchar(max)' 
			else  'varchar(max)' 
		END
	
	select	@SQLAllCreateFieldList	=concat(@SQLAllCreateFieldList,		' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')
	select	@SQLAllFieldList		=concat(@SQLAllFieldList,			' [' , rtrim(@oDHRAWColumnName), '],')

	select	distinct @cForDataHubChk=count(*)
	from	CFG.DHS_ConfigDataColumnMap
	where	ReportOwner			=@oReportOwner
	and		ReportType			=@oReportType
	and		SourceColumnName	=@oSourceColumnName
	and		ForDataHub=1

	select  @cForHubAutoDetect=
	case 
		when @cForDataHubChk=1	then	'AUTO Matched'
		when @cForDataHubChk>1	then	'NO distict matches (>1) '
		else							'NO matches'
	end

	if @cForHubAutoDetect='AUTO Matched' BEGIN --- field has been automatched 

		--- get the automatched values
		select	distinct	@cForDataHub=ForDataHub,		@cDesiredTitle=DesiredTitle,		@cDeDuplicateField=DeDuplicateField,
							@cDesiredType=DesiredType,		@cDesiredLength=DesiredLength
		from	CFG.DHS_ConfigDataColumnMap
		where	ReportOwner			=@oReportOwner
		and		ReportType			=@oReportType
		and		SourceColumnName	=@oSourceColumnName
		and		ForDataHub=1
		--- automatched values have been set
	END --- field has been automatched 
	ELSE BEGIN --- field was NOT able to be automatched 
		--- set the default values 
		select @cForDataHub	=0,	@cDesiredTitle=@oSourceColumnName,	@cDesiredType='varchar',	@cDesiredLength	='8000'
	END --- field was NOT able to be automatched 


	--- set the output variables
	select	@oForDataHub=@cForDataHub, @oDesiredTitle=@cDesiredTitle,  @oDeDuplicateField=@cDeDuplicateField, @oDesiredType=@cDesiredType, 
			@oDesiredLength=@cDesiredLength, @oLoadIfNotNULL=@cLoadIfNotNULL, @oForHubAutoDetect=@cForHubAutoDetect

	if @ProcessFlag<>'NewRepType' AND @ReportOwnerChk is not null BEGIN --- This is not a new RepType so check if the column matches 

		--- This is an exisitng RepType 
		if	@ProcessFlag ='' BEGIN --- prime vars first time arround
			select @ProcessFlag='ExistingRepType'
		END--- prime vars first time arround

		--- check if this field key matches an existing column
		select	@SourceColumnNameChk=SourceColumnName
		from	CFG.DHS_ConfigDataColumnMap 
		where	ReportOwner			=@oReportOwner
		and		ReportType			=@oReportType
		and		ReportScope			like @ReportScopeKeyFieldValue
		and		SourceColumnNumber =@oSourceColumnNumber
		and		ColumnType		='Report'


		select	@MaxColumnsCnt=max(SourceColumnNumber)
		from	CFG.DHS_ConfigDataColumnMap 
		where	ReportOwner		=@oReportOwner
		and		ReportType		=@oReportType
		and		ReportScope		like @ReportScopeKeyFieldValue
		and		ColumnType		='Report'



		if @oSourceColumnNumber>@MaxColumnsCnt BEGIN --- this is a new column for a existing RepType

			--- write processing the info to the log
			select @MsgText='--- Existing RepType, File and DB Check - New Column, Add to the Data Map Column: ' + @oSourceColumnName
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
	
					
			--- Add this field to the Data Map (not when the file has already failed the check: it is not imported)
			if @ErrorCode = 0
			insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,	ReportType,		ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)
			select									'Report',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect

				--- build the command to add new fields 
				select	@SQLNewFieldList		=concat(@SQLNewFieldList,	' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')
		END --- this is a new column for a existing RepType
		ELSE BEGIN -- Check if this column matches the previous imported column

			if	@SourceColumnNameChk is null OR @SourceColumnNameChk<>@oSourceColumnName BEGIN -- This field does not match previous imports
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - column mismatch : Column '+ rtrim(CAST(@Colcnt as varchar(5))) + ' in file is ' +  RTRIM(@oSourceColumnName) + ' but in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				--- write the info to the log
				select @MsgText=@ErrorFlag
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText

				--- write the info to the log
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - column mismatch :  in file is ' +  RTRIM(@oSourceColumnName) + ' but in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				select @MsgText=@ErrorFlag
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText

				--- write the info to the log
				select @ErrorCode=100, @ErrorFlag='*** File and DB Check - in DB is ' + rtrim(cast(@SourceColumnNameChk as varchar(max))) 
				select @MsgText=@ErrorFlag
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=1, @MsgText=@MsgText



			END --- There is a column mismatch
			ELSE BEGIN --- the field is already known
				select @MsgText='--- File and DB Check - column pre-matched : Column '+ rtrim(CAST(@Colcnt as varchar(5))) + ' is ' +  RTRIM(@oSourceColumnName) + ' mateched DB ' + @SourceColumnNameChk
				--- write the info to the log
				exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
			END --- the field is already known
		END -- Check if this column matches the previous imported column
	END --- This is not a new RepType so check if the column matches 
	ELSE BEGIN -- this is a new RepType so process columns

		if	@ProcessFlag ='' BEGIN --- prime vars first time arround
			select @ProcessFlag='NewRepType'
		END--- prime vars first time arround


		--- Add this field to the Data Map
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'Report',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 
			
		select @ErrorCode=@@ERROR
		if @ErrorCode<>0 Begin
			select @ErrorFlag='*** New RepType: Unable to add new column to column map ' + rtrim(@oSourceFileName) +' Source Column:'+ rtrim(@oSourceColumnName) + ' (Number:' + CAST(@oSourceColumnNumber as varchar(6)) + ')'
			--- write processing the info to the log
			select @MsgText=@ErrorFlag
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END 
		ELSE BEGIN
			--- write processing the info to the log
			select @MsgText='--- New RepType: File and DB Check - New Column, Add to the Data Map Column: ' +  @oSourceColumnName +' (====' + cast(@ColCnt as varchar(5)) +')'
			exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=3, @MsgText=@MsgText
		END
		
		select @SQLNewFieldList = concat(@SQLNewFieldList,		' [' , rtrim(@oDHRAWColumnName), '] varchar(max),')

	END -- this is a new RepType so process columns

END -- break out the headerline

--- 20/11/2026: columns the data set has that the file does not (the check above only sees the file's columns)
if @ProcessFlag = 'ExistingRepType' and @ErrorCode in (0, 100) BEGIN
	select @MissingCols = count(*) from CFG.DHS_ConfigDataColumnMap
	where  ReportOwner = @oReportOwner and ReportType = @oReportType and ReportScope like @ReportScopeKeyFieldValue
	and    ColumnType = 'Report' and SourceColumnNumber > @Colcnt
	if @MissingCols > 0 BEGIN
		declare @MissingMsg varchar(max)
		select @MissingMsg = string_agg(cast(concat('*** File and DB Check - missing column : Column ', SourceColumnNumber, ' (', SourceColumnName, ') is in the DB but not in the file') as varchar(max)), '|')
		from   CFG.DHS_ConfigDataColumnMap
		where  ReportOwner = @oReportOwner and ReportType = @oReportType and ReportScope like @ReportScopeKeyFieldValue
		and    ColumnType = 'Report' and SourceColumnNumber > @Colcnt
		declare @OneMsg varchar(1000)
		declare csrMissing cursor local fast_forward for select value from string_split(@MissingMsg, '|')
		open csrMissing fetch next from csrMissing into @OneMsg
		while @@FETCH_STATUS = 0 BEGIN
			exec CFG.DHS_LogEvent @MsgSource=@ModuleName, @MsgLevel=1, @MsgText=@OneMsg
			fetch next from csrMissing into @OneMsg
		END
		close csrMissing deallocate csrMissing
		select @ErrorCode = 100, @ErrorFlag = '*** File and DB Check - missing columns'
	END
END
----------------------------------------------------------------------------------------------------------

if @ErrorCode=0 BEGIN ---  import the data into the raw table DHS_AData_Raw_DataTemp_DataLines
	---build the raw data table
	--- write processing the info to the log
	select @MsgText='--- Create table CFG.DHS_AData_Raw_DataTemp_DataLines'
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, @MsgLevel=3, @MsgText=@MsgText


	select @SQLCmd='Create table CFG.DHS_AData_Raw_DataTemp_DataLines (' + SUBSTRING(@SQLAllCreateFieldList, 1, LEN(@SQLAllCreateFieldList)-1) + ' )'

	exec (@SQLCmd) 

	--- write the info to the log
	select @MsgText='--- Create RAW file Error=' + rtrim(@@ERROR) + ' : @SQLCmd=' + @SQLCmd
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- write the info to the log
	select @MsgText='--- Now BCP the data in from the file into the Raw data table'
	select @MsgText=@MsgPrefix + @MsgText
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- Now BCP the data in from the file into the Raw data table
	if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) > 0
		select @SQLCmd='bulk insert CFG.DHS_AData_Raw_DataTemp_DataLines from ''' + rtrim(@InFile) + ''' with (FirstRow = ' + cast(@inDataHeaderLine+1 as varchar(4)) + ' , FieldTerminator = ''' + @inFieldsep + ''', RowTerminator = ''\n'');'
	ELSE BEGIN --- the staged lines, split on the separator as BULK INSERT does: empty values are NULL, the last column takes any extra fields
		declare @StagedCols varchar(max), @StagedVals varchar(max), @StagedN int
		select	@StagedN	= count(*),
				@StagedCols	= string_agg(cast(quotename(name) as varchar(max)), ',') within group (order by column_id)
		from	sys.columns where object_id = object_id('CFG.DHS_AData_Raw_DataTemp_DataLines')
		select	@StagedVals	= string_agg(cast(case when column_id < @StagedN
											then concat('max(case when s.ordinal = ', column_id, ' then nullif(s.value, '''') end)')
											else concat('nullif(string_agg(case when s.ordinal >= ', column_id, ' then s.value end, ''', @inFieldsep, ''') within group (order by s.ordinal), '''')') end
										as varchar(max)), ',') within group (order by column_id)
		from	sys.columns where object_id = object_id('CFG.DHS_AData_Raw_DataTemp_DataLines')
		--- the row number in the file: the line number the portal staged the record under
		exec ('alter table CFG.DHS_AData_Raw_DataTemp_DataLines add SourceRowNumber int null')
		select @StagedCols = @StagedCols + ',SourceRowNumber', @StagedVals = @StagedVals + ',t.LineNumber'
		select @SQLCmd='insert into CFG.DHS_AData_Raw_DataTemp_DataLines (' + @StagedCols + ') select ' + @StagedVals +
					   ' from ' + @oSourceTable + '_Temp t cross apply string_split(t.LineText, ''' + @inFieldsep + ''', 1) s' +
					   ' where t.LineNumber > ' + cast(@inDataHeaderLine as varchar(4)) + ' group by t.LineNumber'
	END
	--- write the info to the log
	select @MsgText='--- Bulk Insert RAW Data SQLCmd:' + @SQLCmd
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText


	--- Execute the bcp command
	exec (@SQLCmd) 
	if @@ERROR>0 BEGIN --- bulk command error
		select @ErrorCode=@@ERROR, @ErrorFlag=@@ERROR
		--- write the info to the log
		select @MsgText='*** Import data into RAW data SQLCmd:' + @SQLCmd
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag
	END --- bulk command error
	--- BULK INSERT has no row numbers: the column is there, empty, so the copy below is the same for both routes
	if COL_LENGTH('CFG.DHS_AData_Raw_DataTemp_DataLines', 'SourceRowNumber') is null
		exec ('alter table CFG.DHS_AData_Raw_DataTemp_DataLines add SourceRowNumber int null')

END ---  import the data into the raw table CFG.DHS_AData_Raw_DataTemp_DataLines

if @ErrorCode=0 BEGIN --- Copy data from Import RAW to RepType Raw
	
	---- first make sure the RepType Raw table exists already----------------------------------------------------------------
	--select @CheckFlag=''
	--select @CheckFlag=name from sys.objects where name=RTRIM(@oSourceTable)
	if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	RTRIM(SUBSTRING(@oSourceTable,CHARINDEX('.',@oSourceTable)+1,999)) and s.name		=	'CFG')   
		select @CheckFlag='Exisits' ELSE Select @CheckFlag=NULL
	
	if @Checkflag is NULL BEGIN --- create the RepType RAW table
		--- write the info to the log
		select @MsgText='--- create the RepType RAW table'
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

		select @SQLCmd='Create table ' + RTRIM(@oSourceTable) +' (' + rtrim(@ReportOwnerCreateRawFileFields) + ' ' + @SysCreateFields + substring(@SQLAllCreateFieldList, 1 , len(@SQLAllCreateFieldList)-1) + ', DataValidation varchar(2000) null, DataValidationStatus varchar(10) null)'
		--- write the info to the log
		select @MsgText='--- Create RepType RAW table SQLCmd:' + @SQLCmd
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Execute the bcp command
		exec (@SQLCmd) 

		--- Initilise the column map fields for the processing data 

		select	@oSourceColumnName='ReportOwner', @oDesiredType='varchar', @oDesiredLength=50, @ColCnt=1 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		/*
		insert into CFG.DHS_ConfigDataColumnMap	(	ColumnType, ReportOwner,		ReportType,		ReportScope,	SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub, DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength)		
		select									'System',	@oReportOwner,		@oReportType,	@oReportScope,	@oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		@oDesiredType,			@oDesiredLength,	@oDHRAWColumnName,		@oDHColumnName,	0,			@oDesiredTitle,		null,				@oDesiredType,	@oDesiredLength
		*/		--- Add this field to the Data Map
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 





		select	@oSourceColumnName='ReportType', @oDesiredType='varchar', @oDesiredLength=50, @ColCnt=2 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourceFileName', @oDesiredType='varchar', @oDesiredLength=100, @ColCnt=3 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourcePeriodStart', @oDesiredType='datetime', @oDesiredLength=0, @ColCnt=4
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='SourcePeriodEnd', @oDesiredType='datetime', @oDesiredLength=0, @ColCnt=5 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		select	@oSourceColumnName='DataPoint1', @oDesiredType='varchar', @oDesiredLength=300, @ColCnt=6 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 
		
		select	@oSourceColumnName='DataPoint2', @oDesiredType='varchar', @oDesiredLength=300, @ColCnt=7 
		select	@oDHRAWColumnName=@oSourceColumnName , @oDesiredTitle=@oSourceColumnName ,	@oDataKey	= concat(RTRIM(@oReportOwner),'_', RTRIM(@oReportType) ,'_', @oDHRAWColumnName), @CheckFlag=0
		insert into CFG.DHS_ConfigDataColumnMap  (	ColumnType, ReportOwner,		ReportType,	ReportScope, SourceFileName,		SourcePeriodStart,		SourcePeriodEnd,		SourceView,		SourceTable,	DataKey,	SourceColumnNumber, SourceColumnName,		SourceColumnType,		SourceColumnLength,	DHRAWColumnName,		DHColumnName,	ForDataHub,		DesiredTitle,		DeDuplicateField,	DesiredType,	DesiredLength,		LoadIfNotNULL,		ForHubAutoDetect)		
		select									'System',	@oReportOwner,	@oReportType,	@oReportScope, @oSourceFileName,	@oSourcePeriodStart,	@oSourcePeriodEnd,		@oSourceView,	@oSourceTable,	@oDataKey,	@ColCnt,			@oSourceColumnName,		'Char',					8000,			@oDHRAWColumnName,			null,			@oForDataHub,	@oDesiredTitle,		@oDeDuplicateField,	@oDesiredType,	@oDesiredLength,	@oLoadIfNotNULL,	@oForHubAutoDetect 

		
		--- 13/11/2026: the System rows are added each time the raw table is created; keep the first of each (with any
		--- settings made since) so dropping and re-importing a data set does not list them twice
		;with dup as (select ID, rn = row_number() over (partition by DataKey order by ID) from CFG.DHS_ConfigDataColumnMap
		              where ReportOwner = @oReportOwner and ReportType = @oReportType and ColumnType = 'System')
		delete dup where rn > 1

	END --- create the Suplpier RAW table

--print '--->' + @SQLNewFieldList
	if @ProcessFlag='ExistingRepType' AND @SQLNewFieldList<>'' BEGIN --- add columns to RepType RAW table
		--- write the info to the log
		select @MsgText='--- add columns to RepType RAW table ' + @SQLNewFieldList
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Add any new Columns to the suppier raw table 
		select @SQLCmd='Alter table ' + RTRIM(@oSourceTable) + ' ADD ' + substring(@SQLNewFieldList, 1 , len(@SQLNewFieldList)-1)
		--- write the info to the log
		select @MsgText=@MsgPrefix + 'Add columns to RepType Raw table SQLCmd:' + @SQLCmd
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		--- Execute the bcp command
		exec (@SQLCmd) 

	END --- add columns to RepType RAW table

	--- 20/11/2026: the organisation and date columns, on a raw table made before they existed, and in the column map
	if COL_LENGTH(@oSourceTable, 'SourceDataDate') is null BEGIN
		select @SQLCmd = 'alter table ' + @oSourceTable + ' add ' + left(@SysCreateFields, len(@SysCreateFields) - 1)
		exec (@SQLCmd)
	END
	if COL_LENGTH(@oSourceTable, 'SourceRowNumber') is null BEGIN
		select @SQLCmd = 'alter table ' + @oSourceTable + ' add SourceRowNumber int null'
		exec (@SQLCmd)
	END
	insert into CFG.DHS_ConfigDataColumnMap (ColumnType, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd, SourceView, SourceTable,
				DataKey, SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength, DHRAWColumnName, DHColumnName, ForDataHub, DesiredTitle,
				DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL, ForHubAutoDetect)
	select	'System', @oReportOwner, @oReportType, @oReportScope, @oSourceFileName, @oSourcePeriodStart, @oSourcePeriodEnd, @oSourceView, @oSourceTable,
			concat(rtrim(@oReportOwner), '_', rtrim(@oReportType), '_', s.Col), s.Num, s.Col, 'Char', 8000, s.Col, null, 1, s.Col,
			null, s.DType, s.DLen, null, 'NO matches'
	from	(values ('OrganisationsID', 8, 'varchar', 20), ('OrganisationName', 9, 'varchar', 200), ('SourceDataDate', 10, 'datetime', 0), ('SourceFileDate', 11, 'datetime', 0), ('SourceRowNumber', 12, 'int', 0)) s (Col, Num, DType, DLen)
	where	not exists (select 1 from CFG.DHS_ConfigDataColumnMap m where m.ReportOwner = @oReportOwner and m.ReportType = @oReportType
						and m.DataKey = concat(rtrim(@oReportOwner), '_', rtrim(@oReportType), '_', s.Col))

	---- now copy the data across----------------------------------------------------------------------------------------------------

	--- First delete any records from this file in the RepType RAW table 

	--- 13/11/2026: by file name, so importing the same file again replaces it (the old test compared ReportScope = '%'
	--- and so never deleted anything; every re-import added a second copy)
	select @SQLCmd='delete from ' + @oSourceTable + ' where ReportOwner=''' + rtrim(@oReportOwner) +
			''' and ReportType=''' + RTRIM(@oReportType) +
			''' and SourceFileName=''' + replace(RTRIM(@oSourceFileName), '''', '''''') + ''''

	--- write the info to the log
	select @MsgText='--- Delete previous records in RepType Raw table SQLCmd:' + @SQLCmd
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
	exec (@SQLCmd) 
---print @SQLCmd

	--- Now delete the blank rows that may have got pulled in fromthe raw file
	select @SQLCmd='delete from CFG.DHS_AData_Raw_DataTemp_DataLines where ' + substring(@SQLAllFieldList,1,CHARINDEX(',',@SQLAllFieldList)-1) + ' is null'
	--- 20/11/2026: the staged rows (portal upload) are in the column map order, so the first column can be empty in a real
	--- row: only a row with every column empty is blank
	if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) = 0
		select @SQLCmd='delete from CFG.DHS_AData_Raw_DataTemp_DataLines where coalesce(' + SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) + ', null) is null'

	--- write the info to the log
	select @MsgText='--- Delete null rows in RAW import table SQLCmd:' + @SQLCmd
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
		exec (@SQLCmd) 

	select @TotalFileRecords=COUNT(*) from CFG.DHS_AData_Raw_DataTemp_DataLines
		--- Now copy the records from this file 
	select @SQLCmd='insert into ' + @oSourceTable +' (' +  @ReportOwnerRawFileFields + @SysFields + SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) + ', SourceRowNumber)' +
				 ' select '''+ rtrim(@ProcessingDate) + ''',''' + rtrim(@oReportOwner) + ''','''+ rtrim(@oReportType) + ''',''' +  rtrim(@oReportScope) + ''',''' +  rtrim(@oSourceFileName) +''',''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + ''',''' +  rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) + ''',' +
							+ @DataPoint1String + @DataPoint2String + @SysValues +
							SUBSTRING(@SQLAllFieldList,1,LEN(@SQLAllFieldList)-1) +', SourceRowNumber  from CFG.DHS_AData_Raw_DataTemp_DataLines'
	--- write the info to the log
	select @MsgText=@MsgPrefix + '--- Copy records from Import Raw to RepType RAW : ' + @SQLCmd
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText
	--- Execute the bcp command
	exec (@SQLCmd) 
	select @ErrorCode=@@ERROR

	

	if @ErrorCode<>0 BEGIN --- Error copying records
		--- write the info to the log
		select @ErrorFlag='ERR Error copying record from Import to RepType RAW ' + RTRIM(@oSourceFileName) + ' Target '+  @oSourceTable
		select @MsgText=@MsgPrefix + ' '+ @ErrorFlag
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

		select @SQLCmd='update	CFG.DHS_LogDataProcessing ' + 
						'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+ 
								'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ', ' +   
								'FileRawRecords=' + rtrim(cast(@TotalRepTypeRAWRecords as varchar(6))) + ','  + 
								'Comments=''' + rtrim(@ErrorFlag)   +'''' + 
						' where ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
						' and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
						' and	ReportType=''' + rtrim(@oReportType) + '''' + 
						' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
						' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
						' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
						' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

		--- Execute the SQL command
		exec (@SQLCmd) 	 	
		--- write the info to the log
		select @MsgText='ERR Updating CFG.DHS_LogDataProcessing table following error  SQLCmd:' + @SQLCmd
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

	END --- Error copying records
	ELSE BEGIN --- now update the processing log

		--- update the placeholder in processlog with correct values 
		select @SQLCmd='update	CFG.DHS_LogDataProcessing ' + 
						'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+
								'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ',' +  
								'FileRawRecords=(select count(*) ' +
										'from	'+ rtrim(@oSourceTable) + ' '+
										'where	ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
										'and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
										'and	ReportType=''' + rtrim(@oReportType) + '''' + 
										'and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
										'and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
										'and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  '''' +
									') ' +
						' where	ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
						' and ReportOwner=''' + rtrim(@oReportOwner) + '''' +
						' and	ReportType=''' + rtrim(@oReportType) + '''' + 
						' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
						' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
						' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
						' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

		exec (@SQLCmd) 			
		select @ErrorCode=@@ERROR	
		--- write the info to the log
		select @MsgText='--- Updating CFG.DHS_LogDataProcessing table @ErrorCode=' + cast(@ErrorCode as varchar(15)) + '  SQLCmd:' + @SQLCmd 
		exec CFG.DHS_LogEvent	@MsgSource=@ModuleName , 	@MsgLevel=1, @MsgText=@ErrorFlag

	END --- now update the processing log

END --- Copy data from Import RAW to RepType Raw


if @ErrorCode<>0 BEGIN --- an error occurred 

	--- write the info to the log
	select @MsgText='***' + @ErrorFlag + ' SQL='+  @SQLCmd
	select @MsgText=@MsgPrefix + ' ' + @MsgText
	exec CFG.DHS_LogEvent	@MsgSource=@ModuleName, 	@MsgLevel=4, @MsgText=@MsgText

	select @SQLCmd='update	CFG.DHS_LogDataProcessing ' + 
					'set	ProcessStatus=' + rtrim(cast(@ErrorCode as varchar(6))) + ','+ 
							'FileRecords='+ rtrim(cast(@TotalFileRecords as varchar(6))) + ', ' +   
							'FileRawRecords=' + rtrim(cast(@TotalRepTypeRAWRecords as varchar(6))) + ','  + 
							'Comments=''' + rtrim(@ErrorFlag)   +'''' + 
					' where ProcessDate=''' + rtrim(@ProcessingDate) + '''' +
					' and	ReportOwner=''' + rtrim(@oReportOwner) + '''' +
					' and	ReportType=''' + rtrim(@oReportType) + '''' + 
					' and	ReportScope=''' + rtrim(@ReportScopeKeyFieldValue) + '''' + 
					' and	SourceFileName=''' + rtrim(@oSourceFileName) + '''' +
					' and	SourcePeriodStart=''' + rtrim(convert(varchar(19),@oSourcePeriodStart,109)) + '''' +
					' and	SourcePeriodEnd='''	+ rtrim(convert(varchar(19),@oSourcePeriodEnd,109)) +  ''''

	--- Execute the SQL command
	exec (@SQLCmd) 	 	

END --- an error occurred 



--- Drop the old RAW headerline working tables
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_HeaderLine' and s.name		=	'CFG')   drop  table CFG.DHS_AData_Raw_DataTemp_HeaderLine
if exists (select o.name from sys.objects o		join	sys.schemas s		on  s.schema_id	=	o.schema_id where o.name	=	'DHS_AData_Raw_DataTemp_DataLines' and s.name		=	'CFG')   drop  table CFG.DHS_AData_Raw_DataTemp_DataLines
--- and the lines the portal staged, once they are in the raw table
if CHARINDEX('BULKIMPORT', isnull(@inCommand, '')) = 0 and @ErrorCode = 0 and OBJECT_ID(@oSourceTable + '_Temp') is not null BEGIN
	select @SQLCmd = 'drop table ' + @oSourceTable + '_Temp'
	exec (@SQLCmd)
END

--- now move the processed file to the process queue
GO
