/*  81_change_blockers_diagnostic.sql  (QwikWins, 6 Dec 2026)

    Rab, 6 Dec 2026: "We need to move the diagnostic as well, as it should be 'owned' by the JE RLS. Please feel free to
    attribute all results to JE RLS."
    The Change Blockers diagnostic (Library playbook and every workbook made from it) moves from John Elford (QWSJEO) to
    the JE-Recovery Learning System (QWSJERLS), as 80 did for the modules: the playbooks, their rows in every playbook
    table, their public page settings and summaries, and every session of them with its responses and results (all
    attributed to the JE-Recovery Learning System, including those of people in John Elford).
    Safe to run again: what has already moved is left as it is.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @JEO nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJEO'),
        @RLS nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJERLS'),
        @Lib nvarchar(20) = QWS.KW('PlaybookLevel', 'Library'), @sql nvarchar(max) = N'', @id nvarchar(20), @n int;
IF @JEO IS NULL OR @RLS IS NULL BEGIN RAISERROR('John Elford or the JE-Recovery Learning System was not found.', 16, 1); RETURN; END

-- the diagnostic: the Library playbook and the workbooks made from it
CREATE TABLE #M (PlaybooksID nvarchar(20) COLLATE DATABASE_DEFAULT PRIMARY KEY);   -- the server's tempdb has another collation
INSERT #M SELECT PlaybooksID FROM QWS.Playbooks
WHERE  ShortName = 'Change Blockers diagnostic' AND LevelID = @Lib AND OrganisationsID IN (@JEO, @RLS);
INSERT #M SELECT p.PlaybooksID FROM QWS.Playbooks p
WHERE  p.SourcePlaybooksID IN (SELECT PlaybooksID FROM #M) AND p.OrganisationsID IN (@JEO, @RLS)
AND    p.PlaybooksID NOT IN (SELECT PlaybooksID FROM #M);
SELECT @n = COUNT(*) FROM #M;
IF @n < 2 BEGIN RAISERROR('The Change Blockers diagnostic (Library playbook and workbook) was not found: nothing changed.', 16, 1); RETURN; END

BEGIN TRAN;
-- every playbook table with a row of it (sessions too: all results to the JE-Recovery Learning System)
SELECT @sql += N'UPDATE QWS.' + QUOTENAME(t.name) + N' SET OrganisationsID = @RLS WHERE OrganisationsID <> @RLS AND PlaybooksID IN (SELECT PlaybooksID FROM #M);' + CHAR(10)
FROM   sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE  s.name = 'QWS' AND t.name NOT LIKE 'Transactions[_]%'
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'PlaybooksID')
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'OrganisationsID');
-- the sessions' responses and results (keyed by the session)
SELECT @sql += N'UPDATE x SET OrganisationsID = @RLS FROM QWS.' + QUOTENAME(t.name) + N' x JOIN QWS.Workbook_Sessions w ON w.Workbook_SessionsID = x.Workbook_SessionsID '
             + N'WHERE x.OrganisationsID <> @RLS AND w.PlaybooksID IN (SELECT PlaybooksID FROM #M);' + CHAR(10)
FROM   sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE  s.name = 'QWS' AND t.name NOT LIKE 'Transactions[_]%' AND t.name <> 'Workbook_Sessions'
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'Workbook_SessionsID')
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'OrganisationsID');
EXEC sp_executesql @sql, N'@RLS nvarchar(20)', @RLS;
UPDATE p SET PublisherOrganisationsID = @RLS, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   QWS.Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID WHERE p.PublisherOrganisationsID = @JEO;

DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT PlaybooksID FROM #M;
OPEN c; FETCH c INTO @id;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC QWS.Notes_Log 'Playbooks', @id, N'Moved to the JE-Recovery Learning System, with all its sessions and results (Rab, 6 Dec 2026).', NULL, 'Setup';
    FETCH c INTO @id;
END
CLOSE c; DEALLOCATE c;
COMMIT;

SELECT CONCAT('PLAYBOOK|', QWS.KWName(p.LevelID), '|', o.oLoginCode) FROM QWS.Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID
JOIN QWS.Organisations o ON o.OrganisationsID = p.OrganisationsID;
SELECT CONCAT('SESSIONS|', o.oLoginCode, '|', COUNT(*)) FROM QWS.Workbook_Sessions s JOIN #M m ON m.PlaybooksID = s.PlaybooksID
JOIN QWS.Organisations o ON o.OrganisationsID = s.OrganisationsID GROUP BY o.oLoginCode;
SELECT CONCAT('RESULTS|', o.oLoginCode, '|', COUNT(*)) FROM QWS.Workbook_Results r JOIN QWS.Workbook_Sessions s ON s.Workbook_SessionsID = r.Workbook_SessionsID
JOIN #M m ON m.PlaybooksID = s.PlaybooksID JOIN QWS.Organisations o ON o.OrganisationsID = r.OrganisationsID GROUP BY o.oLoginCode;
