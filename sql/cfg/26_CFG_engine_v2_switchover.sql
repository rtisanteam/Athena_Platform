/*  26_CFG_engine_v2_switchover.sql  (CFGC 6.11.13.002 - the switch-over to playbook engine v2)

    Runs after the shared engine (sql/shared) and its seed (25_CFG_engine_v2_seed.sql). The CFGC portal now reads only the
    version 2 views (Portal_Library, Portal_Playbooks*, Portal_Workbooks_V2, Portal_Workbook_* ...), so:
      1. version 1 playbook data is cleared (library, collection, workbooks and their questions and answers) with its
         Transactions_ archives; the empty version 1 tables stay until they are removed from both products together
      2. the version 1 library list view (Library_List_View) is removed
    The Data Harvester (DHS_*, Portal_Data_*) is not touched. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
DECLARE @t sysname, @sql nvarchar(max);
DECLARE @Tables TABLE (Ord int IDENTITY, Name sysname);
INSERT @Tables (Name) VALUES ('Workbooks_Assignments'), ('PlayBooks_Collection_Questions_Workflows'), ('PlayBooks_Collection_Questions_Responses'),
    ('PlayBooks_Collection_Questions_Categories'), ('PlayBooks_Collection_Questions'), ('Playbooks_Collection'), ('Playbooks_Library_Catalog'),
    ('Playbooks_Library_Question_Rules'), ('PlayBooks_Library_Questions_Workflows'), ('PlayBooks_Library_Questions_Responses'),
    ('PlayBooks_Library_Questions_Categories'), ('PlayBooks_Library_Questions'), ('Playbooks_Library');
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Name FROM @Tables ORDER BY Ord;
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF OBJECT_ID('CFG.' + QUOTENAME(@t)) IS NOT NULL BEGIN SET @sql = N'DELETE CFG.' + QUOTENAME(@t); EXEC sp_executesql @sql; END
    IF OBJECT_ID('CFG.' + QUOTENAME('Transactions_' + @t)) IS NOT NULL BEGIN SET @sql = N'DELETE CFG.' + QUOTENAME('Transactions_' + @t); EXEC sp_executesql @sql; END
    FETCH NEXT FROM c INTO @t;
END
CLOSE c; DEALLOCATE c;
DELETE CFG.Workbooks WHERE PlaybooksID IS NULL;
DELETE CFG.Transactions_Workbooks WHERE PlaybooksID IS NULL;
DROP VIEW IF EXISTS CFG.Library_List_View;
PRINT 'Version 1 playbook data cleared.';
GO
SELECT Kind, Organisation, Playbook = DisplayName, Questions, Workbooks FROM CFG.Playbooks_View ORDER BY Kind DESC, Organisation;
SELECT o.oName, w.WorkBookName, w.TotalQuestions, w.CompletedQuestions FROM CFG.Workbooks w JOIN CFG.Organisations o ON o.OrganisationsID = w.OrganisationsID;
SELECT v1_left = (SELECT COUNT(*) FROM CFG.Workbooks WHERE PlaybooksID IS NULL) + (SELECT COUNT(*) FROM CFG.Playbooks_Library) + (SELECT COUNT(*) FROM CFG.Playbooks_Collection);
GO
