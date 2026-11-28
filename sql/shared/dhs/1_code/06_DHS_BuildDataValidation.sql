-- Code: Procedure  DHS_BuildDataValidation  v1.0  Data Harvester: checks a raw table against the validation rules (DHS_ConfigValidationRules)
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER PROCEDURE {[SchemaName]}.DHS_BuildDataValidation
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
SELECT TOP 1 @Source = SourceTable FROM {[SchemaName]}.DHS_ConfigDataColumnMap WHERE ReportOwner = @Owner AND ReportType = @Type;
SET @RawName = PARSENAME(@Source, 1);
IF @RawName IS NULL OR PARSENAME(@Source, 2) <> '{[SchemaName]}' OR @RawName NOT LIKE 'DHS[_]AData[_]Raw[_]Data[_]%'
   OR OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@RawName), 'U') IS NULL
BEGIN RAISERROR('No raw data table for %s / %s.', 16, 1, @Owner, @Type); RETURN 1; END
SET @ViewName = REPLACE(@RawName, 'DHS_AData_Raw_Data_', 'DHS_AData_Raw_View_');

-- 1. the result columns (older raw tables were created without them)
IF COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@RawName), 'DataValidation') IS NULL
BEGIN SET @sql = N'ALTER TABLE {[SchemaName]}.' + QUOTENAME(@RawName) + N' ADD DataValidation varchar(2000) NULL;'; EXEC sp_executesql @sql; END
IF COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@RawName), 'DataValidationStatus') IS NULL
BEGIN SET @sql = N'ALTER TABLE {[SchemaName]}.' + QUOTENAME(@RawName) + N' ADD DataValidationStatus varchar(10) NULL;'; EXEC sp_executesql @sql; END

-- 2. the named-column view: DataValidation first, the raw table's own columns, then C00001... as their mapped names
SELECT @cols = STRING_AGG(CAST(c.col AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY c.ord, c.colid)
FROM (
    SELECT col = QUOTENAME(name) COLLATE DATABASE_DEFAULT, ord = CASE name WHEN 'DataValidation' THEN 0 WHEN 'DataValidationStatus' THEN 1 ELSE 2 END, colid = column_id
    FROM   sys.columns WHERE object_id = OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@RawName)) AND name NOT LIKE 'C[0-9][0-9][0-9][0-9][0-9]'
    UNION ALL
    SELECT (QUOTENAME(m.DHRAWColumnName) + N' AS ' + QUOTENAME(m.DesiredTitle)) COLLATE DATABASE_DEFAULT, 3, MIN(m.SourceColumnNumber)
    FROM   {[SchemaName]}.DHS_ConfigDataColumnMap m
    WHERE  m.ReportOwner = @Owner AND m.ReportType = @Type AND m.ForDataHub = 1 AND m.DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]'
    AND    COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@RawName), m.DHRAWColumnName) IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM sys.columns s WHERE s.object_id = OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@RawName)) AND s.name COLLATE DATABASE_DEFAULT = m.DesiredTitle)
    AND    m.SourceColumnNumber = (SELECT MIN(x.SourceColumnNumber) FROM {[SchemaName]}.DHS_ConfigDataColumnMap x
                                   WHERE x.ReportOwner = m.ReportOwner AND x.ReportType = m.ReportType AND x.ForDataHub = 1 AND x.DesiredTitle = m.DesiredTitle)
    GROUP  BY m.DHRAWColumnName, m.DesiredTitle
) c;
SET @sql = N'CREATE OR ALTER VIEW {[SchemaName]}.' + QUOTENAME(@ViewName) + N' AS SELECT ' + @cols + N' FROM {[SchemaName]}.' + QUOTENAME(@RawName) + N';';
EXEC sp_executesql @sql;

-- 3. clear the last run
SET @sql = N'UPDATE {[SchemaName]}.' + QUOTENAME(@RawName) + N' SET DataValidation = NULL, DataValidationStatus = NULL WHERE DataValidation IS NOT NULL OR DataValidationStatus IS NOT NULL;';
EXEC sp_executesql @sql;

-- 4. the rules: for each code the most specific rule (type, then owner, then general) - which must be Implemented
DECLARE @Code varchar(10), @Name varchar(100), @Check varchar(50), @OnDetect varchar(50), @F1 varchar(100), @F2 varchar(100),
        @Thr decimal(18,4), @Blank bit, @UType varchar(50), @UF1 varchar(100), @ucond nvarchar(max), @uc nvarchar(300), @cond nvarchar(max), @c1 nvarchar(300), @c2 nvarchar(300), @avg float, @sd float, @skip varchar(200);
DECLARE @Rules TABLE (Code varchar(10), Ord int, Name varchar(100), CheckType varchar(50), OnDetect varchar(50), F1 varchar(100), F2 varchar(100), Thr decimal(18,4), Blank bit, UType varchar(50), UF1 varchar(100));
INSERT @Rules
SELECT r.RuleCode, r.RuleOrder, r.RuleName, ct.kName, od.kName, r.Field1, r.Field2, r.Threshold, r.BlankFails, ut.kName, r.UnlessField1
FROM  (SELECT *, pick = ROW_NUMBER() OVER (PARTITION BY RuleCode ORDER BY CASE WHEN ReportType IS NOT NULL THEN 0 WHEN ReportOwner IS NOT NULL THEN 1 ELSE 2 END)
       FROM   {[SchemaName]}.DHS_ConfigValidationRules
       WHERE  (ReportOwner IS NULL OR ReportOwner = @Owner) AND (ReportType IS NULL OR ReportType = @Type)) r
JOIN   {[SchemaName]}.Keywords st ON st.KeywordsID = r.StatusID
JOIN   {[SchemaName]}.Keywords ct ON ct.KeywordsID = r.CheckTypeID
JOIN   {[SchemaName]}.Keywords od ON od.KeywordsID = r.OnDetectionID
LEFT JOIN {[SchemaName]}.Keywords ut ON ut.KeywordsID = r.UnlessCheckTypeID
WHERE  r.pick = 1 AND st.kName = 'Implemented';

DECLARE rl CURSOR LOCAL FAST_FORWARD FOR SELECT Code, Name, CheckType, OnDetect, F1, F2, Thr, Blank, UType, UF1 FROM @Rules ORDER BY Ord, Code;
OPEN rl; FETCH NEXT FROM rl INTO @Code, @Name, @Check, @OnDetect, @F1, @F2, @Thr, @Blank, @UType, @UF1;
WHILE @@FETCH_STATUS = 0
BEGIN
    -- 21/11/26: a rule's field is found ignoring _ and case, so Invoice_Date finds a field the person named InvoiceDate
    SELECT @F1 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@F1, '_', '')), @F1),
           @F2 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@F2, '_', '')), @F2),
           @UF1 = ISNULL((SELECT TOP 1 name FROM sys.columns WHERE object_id = OBJECT_ID(N'{[SchemaName]}.' + QUOTENAME(@ViewName)) AND REPLACE(name, '_', '') = REPLACE(@UF1, '_', '')), @UF1);
    SELECT @cond = NULL, @skip = NULL, @n = NULL, @c1 = N'v.' + QUOTENAME(@F1), @c2 = N'v.' + QUOTENAME(@F2);
    IF COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@ViewName), @F1) IS NULL SET @skip = CONCAT('no column ', @F1, ' in this data');
    ELSE IF @Check = 'DateBefore' AND COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@ViewName), ISNULL(@F2, '')) IS NULL SET @skip = CONCAT('no column ', @F2, ' in this data');

    IF @skip IS NULL
    BEGIN
        SET @cond = CASE @Check
            WHEN 'Missing'        THEN N'NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL'
            WHEN 'NotDate'        THEN N'(NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NOT NULL AND ' + {[SchemaName]}.DHS_SqlDateExpr(@c1) + N' IS NULL)'
                                      + CASE WHEN @Blank = 1 THEN N' OR NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL' ELSE N'' END
            WHEN 'NotNumber'      THEN N'(NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NOT NULL AND ' + {[SchemaName]}.DHS_SqlNumberExpr(@c1) + N' IS NULL)'
                                      + CASE WHEN @Blank = 1 THEN N' OR NULLIF(LTRIM(RTRIM(' + @c1 + N')), '''') IS NULL' ELSE N'' END
            WHEN 'DateBefore'     THEN {[SchemaName]}.DHS_SqlDateExpr(@c1) + N' < ' + {[SchemaName]}.DHS_SqlDateExpr(@c2)
            WHEN 'ZeroOrNegative' THEN {[SchemaName]}.DHS_SqlNumberExpr(@c1) + N' <= 0'
            WHEN 'Negative'       THEN {[SchemaName]}.DHS_SqlNumberExpr(@c1) + N' < 0'
            WHEN 'Outlier'        THEN N'ABS(' + {[SchemaName]}.DHS_SqlNumberExpr(@c1) + N' - @avg) > @thr * @sd'
            WHEN 'Duplicate'      THEN N'v.' + QUOTENAME('DupCount') + N' > 1'
        END;
        IF @cond IS NULL SET @skip = CONCAT('unknown check type ', @Check);
    END

    -- the 'unless' condition: a row is exempt only when it is clearly true (CASE ... = 1), so an empty value never exempts it
    IF @skip IS NULL AND @UType IS NOT NULL
    BEGIN
        SELECT @uc = N'v.' + QUOTENAME(@UF1), @ucond = NULL;
        IF COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@ViewName), ISNULL(@UF1, '')) IS NULL SET @skip = CONCAT('no column ', @UF1, ' in this data (unless condition)');
        ELSE SET @ucond = CASE @UType
            WHEN 'Missing'        THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NULL'
            WHEN 'NotDate'        THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NOT NULL AND ' + {[SchemaName]}.DHS_SqlDateExpr(@uc) + N' IS NULL'
            WHEN 'NotNumber'      THEN N'NULLIF(LTRIM(RTRIM(' + @uc + N')), '''') IS NOT NULL AND ' + {[SchemaName]}.DHS_SqlNumberExpr(@uc) + N' IS NULL'
            WHEN 'ZeroOrNegative' THEN {[SchemaName]}.DHS_SqlNumberExpr(@uc) + N' <= 0'
            WHEN 'Negative'       THEN {[SchemaName]}.DHS_SqlNumberExpr(@uc) + N' < 0'
        END;
        IF @skip IS NULL AND @ucond IS NULL SET @skip = CONCAT('unless condition ', @UType, ' is not available');
        IF @skip IS NULL SET @cond = N'(' + @cond + N') AND (CASE WHEN ' + @ucond + N' THEN 1 ELSE 0 END) = 0';
    END
    IF @skip IS NULL AND @Check = 'Outlier'
    BEGIN
        SET @sql = N'SELECT @avg = AVG(x), @sd = STDEV(x) FROM (SELECT x = ' + {[SchemaName]}.DHS_SqlNumberExpr(@c1) + N' FROM {[SchemaName]}.' + QUOTENAME(@ViewName) + N' v) t WHERE x IS NOT NULL;';
        EXEC sp_executesql @sql, N'@avg float OUTPUT, @sd float OUTPUT', @avg = @avg OUTPUT, @sd = @sd OUTPUT;
        IF ISNULL(@sd, 0) = 0 SET @skip = 'not enough values to judge';
    END

    IF @skip IS NULL
    BEGIN
        IF @Check = 'Duplicate'      -- counted within each source file (successive exports repeat the same invoices)
            SET @sql = N'WITH v AS (SELECT DataValidation, DataValidationStatus' + CASE WHEN @UType IS NOT NULL THEN N', ' + QUOTENAME(@UF1) ELSE N'' END + N', DupCount = COUNT(*) OVER (PARTITION BY SourceFileName, LTRIM(RTRIM(' + QUOTENAME(@F1) + N')))'
                     + N' FROM {[SchemaName]}.' + QUOTENAME(@ViewName) + N' WHERE NULLIF(LTRIM(RTRIM(' + QUOTENAME(@F1) + N')), '''') IS NOT NULL)'
                     + N' UPDATE v SET DataValidation = LEFT(CONCAT(v.DataValidation, ''['' + @code + ''] '' + @name + ''; ''), 2000),'
                     + N' DataValidationStatus = CASE WHEN @on = ''Reject'' OR v.DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END'
                     + N' WHERE ' + @cond + N'; SET @n = @@ROWCOUNT;';
        ELSE
            SET @sql = N'UPDATE v SET DataValidation = LEFT(CONCAT(v.DataValidation, ''['' + @code + ''] '' + @name + ''; ''), 2000),'
                     + N' DataValidationStatus = CASE WHEN @on = ''Reject'' OR v.DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END'
                     + N' FROM {[SchemaName]}.' + QUOTENAME(@ViewName) + N' v WHERE ' + @cond + N'; SET @n = @@ROWCOUNT;';
        EXEC sp_executesql @sql, N'@code varchar(10), @name varchar(100), @on varchar(50), @avg float, @sd float, @thr float, @n int OUTPUT',
                           @code = @Code, @name = @Name, @on = @OnDetect, @avg = @avg, @sd = @sd, @thr = @Thr, @n = @n OUTPUT;
    END

    INSERT {[SchemaName]}.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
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
FROM   {[SchemaName]}.DHS_ConfigDataColumnMap
WHERE  ReportOwner = @Owner AND ReportType = @Type AND ColumnType = 'Report' AND UPPER(LoadIfNotNULL) = 'NO'
AND    DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]' AND COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@RawName), DHRAWColumnName) IS NOT NULL;
IF @mapCond IS NOT NULL
BEGIN
    SET @sql = N'UPDATE {[SchemaName]}.' + QUOTENAME(@RawName) + N' SET DataValidation = LEFT(CONCAT(DataValidation, ''[NUL] A required field is empty; ''), 2000),'
             + N' DataValidationStatus = ''Rejected'' WHERE ' + @mapCond + N'; SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    INSERT {[SchemaName]}.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
    VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Rule', 'NUL', 'A required field is empty', 'Reject', @n, 'Load if not null = NO: ' + @mapNames);
END
SELECT @mapCond = NULL, @mapNames = NULL;
SELECT @mapCond = STRING_AGG(CAST(N'LTRIM(RTRIM(' + QUOTENAME(DHRAWColumnName) + N'))' AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY SourceColumnNumber),
       @mapNames = LEFT(STRING_AGG(CAST(DesiredTitle AS varchar(max)), ', ') WITHIN GROUP (ORDER BY SourceColumnNumber), 450)
FROM   {[SchemaName]}.DHS_ConfigDataColumnMap
WHERE  ReportOwner = @Owner AND ReportType = @Type AND ColumnType = 'Report' AND UPPER(DeDuplicateField) = 'YES'
AND    DHRAWColumnName LIKE 'C[0-9][0-9][0-9][0-9][0-9]' AND COL_LENGTH(N'{[SchemaName]}.' + QUOTENAME(@RawName), DHRAWColumnName) IS NOT NULL;
IF @mapCond IS NOT NULL
BEGIN
    -- 21/11/26 (Rab): every row whose duplicate key appears more than once is warned (group by the key, count > 1)
    SET @sql = N'WITH v AS (SELECT DataValidation, DataValidationStatus, Copies = COUNT(*) OVER (PARTITION BY ' + @mapCond + N')'
             + N' FROM {[SchemaName]}.' + QUOTENAME(@RawName) + N')'
             + N' UPDATE v SET DataValidation = LEFT(CONCAT(DataValidation, ''[DUP] Duplicate record ('', Copies, '' rows with this key); ''), 2000),'
             + N' DataValidationStatus = CASE WHEN DataValidationStatus = ''Rejected'' THEN ''Rejected'' ELSE ''Warned'' END WHERE Copies > 1; SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    INSERT {[SchemaName]}.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments)
    VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Rule', 'DUP', 'Duplicate record', 'Warn', @n, 'De-duplicate fields: ' + @mapNames);
END

-- 5. the summary
DECLARE @Checked int, @Rejected int, @Warned int;
SET @sql = N'SELECT @c = COUNT(*), @r = SUM(CASE WHEN DataValidationStatus = ''Rejected'' THEN 1 ELSE 0 END),'
         + N' @w = SUM(CASE WHEN DataValidationStatus = ''Warned'' THEN 1 ELSE 0 END) FROM {[SchemaName]}.' + QUOTENAME(@RawName) + N';';
EXEC sp_executesql @sql, N'@c int OUTPUT, @r int OUTPUT, @w int OUTPUT', @c = @Checked OUTPUT, @r = @Rejected OUTPUT, @w = @Warned OUTPUT;
INSERT {[SchemaName]}.DHS_LogValidation (RunID, ProcessDate, ReportOwner, ReportType, SourceTable, Step, RuleCode, RowsCounted)
VALUES (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Checked',  @Checked),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Rejected', ISNULL(@Rejected, 0)),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Warned',   ISNULL(@Warned, 0)),
       (@RunID, @Now, @Owner, @Type, @Source, 'Summary', 'Passed',   @Checked - ISNULL(@Rejected, 0) - ISNULL(@Warned, 0));

SELECT Step, RuleCode, RuleName, OnDetection, RowsCounted, Comments FROM {[SchemaName]}.DHS_LogValidation WHERE RunID = @RunID ORDER BY ID;
RETURN 0;
