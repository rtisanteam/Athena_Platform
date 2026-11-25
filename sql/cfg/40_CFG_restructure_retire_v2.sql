/*  40_CFG_restructure_retire_v2.sql  (CFGC: making room for the restructured playbook engine in CFG, 25 Nov 2026)

    CFGC moves to the restructured engine in place, as Athena-CE did with sql\48, so the CFGC schema is no longer needed.
    Two of its tables have the same names as the version 2 engine's: Playbooks and Playbooks_Questions. They are kept,
    renamed, so nothing is lost and the move can be undone:
        CFG.Playbooks                         -> CFG.Playbooks_v2               (and Transactions_Playbooks -> Transactions_Playbooks_v2)
        CFG.Playbooks_Questions               -> CFG.Playbooks_Questions_v2     (and its archive)
    Their MasterTriggers are dropped (the renamed tables are a frozen copy), and their CodeStore table definitions are
    renamed to match, so the build installs the new definitions under the old names.
    The other version 2 tables (Playbooks_Sections, Playbooks_Answer_Options, Playbooks_Question_RACI ..., Workbooks*)
    keep their names and data; the new engine does not use them. They are dropped once the new structure is accepted.
    Then:  powershell -File sql\cfgc\build_cfgc.ps1 -Schema CFG   then   sql\cfg\41_CFG_restructure_carry_over.sql
    Safe to run again (does nothing once done).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRAN;
DECLARE @t TABLE (Old sysname, New sysname);
INSERT @t VALUES ('Playbooks', 'Playbooks_v2'), ('Playbooks_Questions', 'Playbooks_Questions_v2');
DECLARE @Old sysname, @New sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Old, New FROM @t;
OPEN c; FETCH c INTO @Old, @New;
WHILE @@FETCH_STATUS = 0 BEGIN
    -- only the version 2 table (it has the old engine's Name column; the new one has ShortName)
    IF OBJECT_ID('CFG.' + @New) IS NULL AND COL_LENGTH('CFG.' + @Old, CASE @Old WHEN 'Playbooks' THEN 'KindID' ELSE 'AnswerTypeID' END) IS NOT NULL BEGIN
        IF OBJECT_ID('CFG.' + @Old + '_MasterTrigger', 'TR') IS NOT NULL BEGIN
            SET @sql = N'DROP TRIGGER CFG.' + QUOTENAME(@Old + '_MasterTrigger'); EXEC (@sql);
        END
        SET @sql = N'CFG.' + @Old;                       EXEC sp_rename @sql, @New;
        IF OBJECT_ID('CFG.Transactions_' + @Old) IS NOT NULL BEGIN
            SET @sql = N'CFG.Transactions_' + @Old;      DECLARE @nn sysname = N'Transactions_' + @New; EXEC sp_rename @sql, @nn;
        END
        -- its primary key is named after the table: renamed too, so the new table can have its own
        IF OBJECT_ID('CFG.PK_' + @Old, 'PK') IS NOT NULL BEGIN
            SET @sql = N'CFG.PK_' + @Old; DECLARE @pk sysname = N'PK_' + @New; EXEC sp_rename @sql, @pk, 'OBJECT';
        END
        UPDATE CFG.CodeStore SET CSName = @New, Modified = GETDATE(), ModifiedBy = 'Restructure'
        WHERE  CSCategory = 'Table' AND CSName = @Old;
        PRINT CONCAT('CFG.', @Old, ' kept as CFG.', @New, '.');
    END
    FETCH c INTO @Old, @New;
END
CLOSE c; DEALLOCATE c;
-- the old engine's Playbooks_View read the old columns: the build makes the new one
IF OBJECT_DEFINITION(OBJECT_ID('CFG.Playbooks_View')) NOT LIKE '%PlaybookLevel%' DROP VIEW CFG.Playbooks_View;
COMMIT;
