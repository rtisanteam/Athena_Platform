/*  71_drop_cfg_zbak.sql  (CFG, 4 Dec 2026)

    Rab, 3 Dec 2026 (the database tidy-up): "drop them too". The zBak_ tables in CFG are copies taken by hand on 13 and
    20 November 2026, before the Data Harvester re-runs of the EXN, Nova Forge and Seismic AR data and the column map
    changes (about 2.1 million rows). Nothing uses them. A copy-only backup of Rtisan_Live was taken first
    (Rtisan_Live_pre_tidy_up_20261204.bak). Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @t sysname, @sql nvarchar(400), @n int = 0;
BEGIN TRAN;
DECLARE z CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t WHERE t.schema_id = SCHEMA_ID('CFG') AND t.name LIKE 'zBak[_]%' ORDER BY t.name;
OPEN z; FETCH z INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = N'DROP TABLE CFG.' + QUOTENAME(@t); EXEC (@sql); SET @n += 1;
    FETCH z INTO @t;
END
CLOSE z; DEALLOCATE z;
COMMIT;
SELECT CONCAT('DROPPED|', @n, ' zBak tables');
