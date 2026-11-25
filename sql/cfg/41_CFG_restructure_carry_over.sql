/*  41_CFG_restructure_carry_over.sql  (CFGC: the restructured engine's content moves from CFGC into CFG, 25 Nov 2026)

    Run after 40_CFG_restructure_retire_v2.sql and build_cfgc.ps1 -Schema CFG. Copies every row of the new engine's
    tables, and their history (Transactions_), from the CFGC schema into CFG, keeping each record's ID and row number
    (ID, PlaybooksID, Playbooks_RulesID ...), so every link between them still holds. CFG's new tables must be empty
    of other records (they are, straight after the build). The IDs came from CFG's own ID
    generator (CFGC reached it through a synonym), so they cannot clash with anything already in CFG.
    Only rows not already in CFG are copied: safe to run again. 42_CFG_drop_cfgc_schema.sql then removes CFGC.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF SCHEMA_ID('CFGC') IS NULL BEGIN PRINT 'No CFGC schema - nothing to carry over.'; RETURN; END
IF COL_LENGTH('CFG.Playbooks', 'LevelID') IS NULL BEGIN RAISERROR('CFG.Playbooks is not the new engine table yet - run 40 and build_cfgc.ps1 -Schema CFG first.', 16, 1); RETURN; END

DECLARE @Tables TABLE (Seq int, T sysname);
INSERT @Tables VALUES (1, 'Playbooks'), (2, 'Playbooks_Questions'), (3, 'Playbooks_Answers'), (4, 'Playbooks_AnswerData'),
                      (5, 'Playbooks_Rules'), (6, 'Playbooks_RuleLines'), (7, 'Screen_Instructions');

DECLARE @T sysname, @Cols nvarchar(max), @sql nvarchar(max), @n int, @Before int, @After int;
BEGIN TRAN;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT T FROM @Tables ORDER BY Seq;
OPEN c; FETCH c INTO @T;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF OBJECT_ID('CFGC.' + @T, 'U') IS NULL OR OBJECT_ID('CFG.' + @T, 'U') IS NULL
    BEGIN SET @sql = CONCAT('Table ', @T, ' is missing in CFGC or CFG.'); THROW 50000, @sql, 1; END

    ---------------------------------------------------------------- the table: every column both have, the identity too
    -- The MasterTrigger gives every inserted row a new ID, so it is switched off for the copy (inside this transaction)
    -- and the rows keep both ID and <Table>ID. A row number already used in CFG stops the copy.
    SELECT @Cols = STRING_AGG(CAST(QUOTENAME(s.name) AS nvarchar(max)), ', ') WITHIN GROUP (ORDER BY s.column_id)
    FROM   sys.columns s
    JOIN   sys.columns d ON d.object_id = OBJECT_ID('CFG.' + @T) AND d.name = s.name
    WHERE  s.object_id = OBJECT_ID('CFGC.' + @T) AND s.is_computed = 0;

    SET @sql = N'SELECT @n = COUNT(*) FROM CFG.' + QUOTENAME(@T) + N' d JOIN CFGC.' + QUOTENAME(@T) + N' s ON s.ID = d.ID
                 WHERE d.' + QUOTENAME(@T + 'ID') + N' <> s.' + QUOTENAME(@T + 'ID');
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @Before OUTPUT;
    IF @Before > 0 BEGIN SET @sql = CONCAT(@T, ': ', @Before, ' row number(s) already used in CFG by other records - nothing was copied.'); THROW 50001, @sql, 1; END

    SET @sql = N'DISABLE TRIGGER CFG.' + QUOTENAME(@T + '_MasterTrigger') + N' ON CFG.' + QUOTENAME(@T) + N';
                 SET IDENTITY_INSERT CFG.' + QUOTENAME(@T) + N' ON;
                 INSERT INTO CFG.' + QUOTENAME(@T) + N' (' + @Cols + N') SELECT ' + @Cols + N' FROM CFGC.' + QUOTENAME(@T) + N' s
                 WHERE NOT EXISTS (SELECT 1 FROM CFG.' + QUOTENAME(@T) + N' d WHERE d.' + QUOTENAME(@T + 'ID') + N' = s.' + QUOTENAME(@T + 'ID') + N')
                 ORDER BY s.ID;
                 SET @n = @@ROWCOUNT;
                 SET IDENTITY_INSERT CFG.' + QUOTENAME(@T) + N' OFF;
                 ENABLE TRIGGER CFG.' + QUOTENAME(@T + '_MasterTrigger') + N' ON CFG.' + QUOTENAME(@T) + N';';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;

    -- every record must now be in CFG under its own ID
    SET @sql = N'SELECT @n = COUNT(*) FROM CFGC.' + QUOTENAME(@T) + N' s
                 WHERE NOT EXISTS (SELECT 1 FROM CFG.' + QUOTENAME(@T) + N' d WHERE d.' + QUOTENAME(@T + 'ID') + N' = s.' + QUOTENAME(@T + 'ID') + N' AND d.ID = s.ID)';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @After OUTPUT;
    IF @After > 0 BEGIN SET @sql = CONCAT(@T, ': ', @After, ' record(s) did not keep their ID - nothing was copied.'); THROW 50002, @sql, 1; END
    PRINT CONCAT(@T, ': ', @n, ' row(s) copied with their IDs.');

    ---------------------------------------------------------------- its history
    IF OBJECT_ID('CFGC.Transactions_' + @T, 'U') IS NOT NULL AND OBJECT_ID('CFG.Transactions_' + @T, 'U') IS NOT NULL
    BEGIN
        SELECT @Cols = STRING_AGG(CAST(QUOTENAME(s.name) AS nvarchar(max)), ', ') WITHIN GROUP (ORDER BY s.column_id)
        FROM   sys.columns s
        JOIN   sys.columns d ON d.object_id = OBJECT_ID('CFG.Transactions_' + @T) AND d.name = s.name AND d.is_identity = 0
        WHERE  s.object_id = OBJECT_ID('CFGC.Transactions_' + @T) AND s.is_identity = 0 AND s.is_computed = 0;
        -- each history row once (same record, same action, same moment)
        SET @sql = N'INSERT INTO CFG.' + QUOTENAME('Transactions_' + @T) + N' (' + @Cols + N')
                     SELECT ' + @Cols + N' FROM CFGC.' + QUOTENAME('Transactions_' + @T) + N' s
                     WHERE NOT EXISTS (SELECT 1 FROM CFG.' + QUOTENAME('Transactions_' + @T) + N' d
                                       WHERE d.' + QUOTENAME(@T + 'ID') + N' = s.' + QUOTENAME(@T + 'ID') + N' AND d.ActionDate = s.ActionDate
                                       AND d.ActionType = s.ActionType);
                     SET @n = @@ROWCOUNT;';
        EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
        PRINT CONCAT('  history: ', @n, ' row(s) copied.');
    END
    FETCH c INTO @T;
END
CLOSE c; DEALLOCATE c;
COMMIT;

SELECT T = 'Playbooks', CFGC = (SELECT COUNT(*) FROM CFGC.Playbooks), CFG = (SELECT COUNT(*) FROM CFG.Playbooks)
UNION ALL SELECT 'Playbooks_Questions',  (SELECT COUNT(*) FROM CFGC.Playbooks_Questions),  (SELECT COUNT(*) FROM CFG.Playbooks_Questions)
UNION ALL SELECT 'Playbooks_Answers',    (SELECT COUNT(*) FROM CFGC.Playbooks_Answers),    (SELECT COUNT(*) FROM CFG.Playbooks_Answers)
UNION ALL SELECT 'Playbooks_AnswerData', (SELECT COUNT(*) FROM CFGC.Playbooks_AnswerData), (SELECT COUNT(*) FROM CFG.Playbooks_AnswerData)
UNION ALL SELECT 'Playbooks_Rules',      (SELECT COUNT(*) FROM CFGC.Playbooks_Rules),      (SELECT COUNT(*) FROM CFG.Playbooks_Rules)
UNION ALL SELECT 'Playbooks_RuleLines',  (SELECT COUNT(*) FROM CFGC.Playbooks_RuleLines),  (SELECT COUNT(*) FROM CFG.Playbooks_RuleLines)
UNION ALL SELECT 'Screen_Instructions',  (SELECT COUNT(*) FROM CFGC.Screen_Instructions),  (SELECT COUNT(*) FROM CFG.Screen_Instructions);
