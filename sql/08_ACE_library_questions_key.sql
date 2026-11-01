/*  AthenaCE - allow several versions (or playbooks) with the same questions in the Library.
    PlayBooks_Library_Questions was keyed on (pbqSection, pbqQOrder, pbqQNumber, pbqQuestion) only, so loading
    e.g. ISO 27001 v1.1 alongside v1.0 failed on the first unchanged question. The key now starts with
    Playbooks_LibraryID, which becomes NOT NULL (the copy and load scripts always set it).
    Same fix as PlayBooks_Collection_Questions in 04. Safe to re-run.
*/
SET XACT_ABORT ON;

BEGIN TRAN;

IF NOT EXISTS (SELECT 1 FROM sys.index_columns ic
               JOIN sys.indexes i ON i.object_id = ic.object_id AND i.index_id = ic.index_id AND i.is_primary_key = 1
               JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
               WHERE ic.object_id = OBJECT_ID('ACE.PlayBooks_Library_Questions') AND c.name = 'Playbooks_LibraryID')
BEGIN
    IF EXISTS (SELECT 1 FROM ACE.PlayBooks_Library_Questions WHERE Playbooks_LibraryID IS NULL)
        RAISERROR('Library questions with no Playbooks_LibraryID exist - fix them before re-keying.', 16, 1);

    DECLARE @pk sysname = (SELECT name FROM sys.key_constraints
                           WHERE parent_object_id = OBJECT_ID('ACE.PlayBooks_Library_Questions') AND type = 'PK');
    DECLARE @sql nvarchar(max) =
          N'ALTER TABLE ACE.PlayBooks_Library_Questions DROP CONSTRAINT ' + QUOTENAME(@pk) + N';'
        + N'ALTER TABLE ACE.PlayBooks_Library_Questions ALTER COLUMN Playbooks_LibraryID nvarchar(20) NOT NULL;'
        + N'ALTER TABLE ACE.PlayBooks_Library_Questions ADD CONSTRAINT PK_PlayBooks_Library_Questions'
        + N' PRIMARY KEY CLUSTERED (Playbooks_LibraryID, pbqSection, pbqQOrder, pbqQNumber, pbqQuestion);';
    EXEC sp_executesql @sql;
    PRINT 'Re-keyed PlayBooks_Library_Questions';
END

COMMIT;
