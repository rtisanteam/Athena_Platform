/*  AthenaCE - schema changes required before loading library playbooks
    1. Adds pbqQuestionPlain (plain-English version of the question for non-auditors) to the
       Library and Collection question tables. The column is also added to the matching
       Transactions_ tables at the same position, because the MasterTriggers archive rows with
       "select @ActionType, @ActionDate, '...', *" and rely on the column order matching.
    2. Widens the primary key on the *_Questions_Workflows tables to include the question ID.
       The original key (OrganisationsID, pbqwResponsible, pbqwAccountable) allowed only one
       question per Responsible/Accountable pair per organisation.
    3. Widens Playbooks_Library_Catalog.pbDescription to varchar(4000) to match Playbooks_Library.
    Safe to re-run.
*/
SET XACT_ABORT ON;
BEGIN TRAN;

IF COL_LENGTH('ACE.PlayBooks_Library_Questions', 'pbqQuestionPlain') IS NULL
    ALTER TABLE ACE.PlayBooks_Library_Questions ADD pbqQuestionPlain varchar(600) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Library_Questions', 'pbqQuestionPlain') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Library_Questions ADD pbqQuestionPlain varchar(600) NULL;
IF COL_LENGTH('ACE.PlayBooks_Collection_Questions', 'pbqQuestionPlain') IS NULL
    ALTER TABLE ACE.PlayBooks_Collection_Questions ADD pbqQuestionPlain varchar(600) NULL;
IF COL_LENGTH('ACE.Transactions_PlayBooks_Collection_Questions', 'pbqQuestionPlain') IS NULL
    ALTER TABLE ACE.Transactions_PlayBooks_Collection_Questions ADD pbqQuestionPlain varchar(600) NULL;

DECLARE @tbl sysname, @qcol sysname, @pk sysname, @sql nvarchar(max);
DECLARE wf CURSOR LOCAL FAST_FORWARD FOR
    SELECT 'PlayBooks_Library_Questions_Workflows',    'PlayBooks_Library_QuestionsID'    UNION ALL
    SELECT 'PlayBooks_Collection_Questions_Workflows', 'PlayBooks_Collection_QuestionsID';
OPEN wf;
FETCH NEXT FROM wf INTO @tbl, @qcol;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @pk = kc.name
    FROM   sys.key_constraints kc
    WHERE  kc.parent_object_id = OBJECT_ID('ACE.' + @tbl) AND kc.type = 'PK';

    IF NOT EXISTS (SELECT 1 FROM sys.index_columns ic
                   JOIN sys.indexes i  ON i.object_id = ic.object_id AND i.index_id = ic.index_id AND i.is_primary_key = 1
                   JOIN sys.columns c  ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                   WHERE ic.object_id = OBJECT_ID('ACE.' + @tbl) AND c.name = @qcol)
    BEGIN
        SET @sql = N'ALTER TABLE ACE.' + QUOTENAME(@tbl) + N' DROP CONSTRAINT ' + QUOTENAME(@pk) + N';'
                 + N'ALTER TABLE ACE.' + QUOTENAME(@tbl) + N' ADD CONSTRAINT ' + QUOTENAME('PK_' + @tbl)
                 + N' PRIMARY KEY CLUSTERED (OrganisationsID, ' + QUOTENAME(@qcol) + N', pbqwResponsible, pbqwAccountable);';
        EXEC sp_executesql @sql;
        PRINT 'Re-keyed ' + @tbl;
    END
    FETCH NEXT FROM wf INTO @tbl, @qcol;
END
CLOSE wf; DEALLOCATE wf;

-- 3. The catalog is rebuilt from Playbooks_Library (pbDescription varchar(4000)) on every library
--    change, so its varchar(200) description column made any longer description fail the insert.
IF (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID('ACE.Playbooks_Library_Catalog') AND name = 'pbDescription') < 4000
    ALTER TABLE ACE.Playbooks_Library_Catalog ALTER COLUMN pbDescription varchar(4000) NULL;

COMMIT;
