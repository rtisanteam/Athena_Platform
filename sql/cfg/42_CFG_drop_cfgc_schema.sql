/*  42_CFG_drop_cfgc_schema.sql  (CFGC: the parallel-run schema is removed, 25 Nov 2026)

    After 41 has carried CFGC's content into CFG, the CFGC schema is no longer needed: CFG runs the restructured engine
    itself. This drops everything in CFGC (its synonyms to CFG, views, procedures, functions, tables with their
    Transactions_ archives and triggers, its CodeStore) and then the schema. Nothing in CFG is touched.

        sqlcmd -S <server> -d Rtisan_Live -E -C -b -v Confirm=CFGC -i sql\cfg\42_CFG_drop_cfgc_schema.sql

    Refuses unless Confirm=CFGC and every CFGC playbook record is already in CFG. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF N'$(Confirm)' <> N'CFGC' BEGIN RAISERROR('Confirm must be CFGC - nothing was dropped.', 16, 1); RETURN; END
IF SCHEMA_ID('CFGC') IS NULL BEGIN PRINT 'The CFGC schema is already gone.'; RETURN; END

-- every CFGC record must already be in CFG
DECLARE @Missing int = 0;
IF OBJECT_ID('CFGC.Playbooks', 'U') IS NOT NULL
    SELECT @Missing += COUNT(*) FROM CFGC.Playbooks s WHERE NOT EXISTS (SELECT 1 FROM CFG.Playbooks d WHERE d.PlaybooksID = s.PlaybooksID);
IF OBJECT_ID('CFGC.Playbooks_Rules', 'U') IS NOT NULL
    SELECT @Missing += COUNT(*) FROM CFGC.Playbooks_Rules s WHERE NOT EXISTS (SELECT 1 FROM CFG.Playbooks_Rules d WHERE d.Playbooks_RulesID = s.Playbooks_RulesID);
IF OBJECT_ID('CFGC.Playbooks_RuleLines', 'U') IS NOT NULL
    SELECT @Missing += COUNT(*) FROM CFGC.Playbooks_RuleLines s WHERE NOT EXISTS (SELECT 1 FROM CFG.Playbooks_RuleLines d WHERE d.Playbooks_RuleLinesID = s.Playbooks_RuleLinesID);
IF @Missing > 0 BEGIN RAISERROR('%d CFGC record(s) are not in CFG yet - run 41_CFG_restructure_carry_over.sql first. Nothing was dropped.', 16, 1, @Missing); RETURN; END

DECLARE @sql nvarchar(max), @n int = 0;
BEGIN TRAN;
DECLARE o CURSOR LOCAL FAST_FORWARD FOR
    SELECT CASE type WHEN 'SN' THEN 'SYNONYM' WHEN 'V' THEN 'VIEW' WHEN 'P' THEN 'PROCEDURE' WHEN 'U' THEN 'TABLE' ELSE 'FUNCTION' END
           + ' CFGC.' + QUOTENAME(name)
    FROM   sys.objects
    WHERE  schema_id = SCHEMA_ID('CFGC') AND type IN ('SN', 'V', 'P', 'FN', 'IF', 'TF', 'U')
    ORDER  BY CASE type WHEN 'SN' THEN 0 WHEN 'V' THEN 1 WHEN 'P' THEN 2 WHEN 'U' THEN 4 ELSE 3 END, name;
OPEN o; FETCH o INTO @sql;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'DROP ' + @sql + N';';
    EXEC sp_executesql @sql;
    SET @n += 1;
    FETCH o INTO @sql;
END
CLOSE o; DEALLOCATE o;
IF EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID('CFGC'))
   OR EXISTS (SELECT 1 FROM sys.types WHERE schema_id = SCHEMA_ID('CFGC'))
BEGIN ROLLBACK; RAISERROR('Objects remain in CFGC - nothing was dropped.', 16, 1); RETURN; END
DROP SCHEMA CFGC;
COMMIT;
PRINT CONCAT('CFGC removed: ', @n, ' object(s) dropped, then the schema.');
