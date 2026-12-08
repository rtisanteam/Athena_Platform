/*  move_playbook.sql  (Athena-CE, CFGC, QwikWins; 7 Dec 2026)

    Moves a Library playbook (and every workbook made from it in the same organisation) from one organisation to
    another of the same product, with everything that hangs off them: their rows in every playbook table (questions,
    answers, items, rules, dimensions, summaries, public page settings), and every session of them with its responses
    and results (all attributed to the new organisation). Written for Rab, 7 Dec 2026: "move it from AthenaCE to
    ACE-DemoClient" (the Cyber Leadership Health Check), after 81_change_blockers_diagnostic.sql did the same in QWS.
    Refused when the new organisation already has a Library playbook of that name. Safe to run again (what has moved
    is left as it is). Take a copy-only backup first.

      sqlcmd -S <server> -E -C -d Rtisan_Live -f 65001 -i move_playbook.sql -v Schema=ACE FromCode=ACEADMIN ToCode=ACEDEMO Name="Cyber Leadership Health Check"
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @From nvarchar(20) = (SELECT OrganisationsID FROM $(Schema).Organisations WHERE oLoginCode = '$(FromCode)'),
        @To   nvarchar(20) = (SELECT OrganisationsID FROM $(Schema).Organisations WHERE oLoginCode = '$(ToCode)'),
        @Name nvarchar(200) = N'$(Name)', @Lib nvarchar(20) = $(Schema).KW('PlaybookLevel', 'Library'),
        @sql nvarchar(max) = N'', @id nvarchar(20), @n int, @Note nvarchar(400);
IF @From IS NULL OR @To IS NULL BEGIN RAISERROR('Organisation $(FromCode) or $(ToCode) was not found in $(Schema).', 16, 1); RETURN; END
SET @Note = CONCAT(N'Moved from ', (SELECT oName FROM $(Schema).Organisations WHERE OrganisationsID = @From), N' to ',
                   (SELECT oName FROM $(Schema).Organisations WHERE OrganisationsID = @To), N', with its sessions and results.');

CREATE TABLE #M (PlaybooksID nvarchar(20) COLLATE DATABASE_DEFAULT PRIMARY KEY);   -- the server's tempdb has another collation
INSERT #M SELECT PlaybooksID FROM $(Schema).Playbooks WHERE ShortName = @Name AND LevelID = @Lib AND OrganisationsID = @From;
IF NOT EXISTS (SELECT 1 FROM #M) BEGIN
    IF EXISTS (SELECT 1 FROM $(Schema).Playbooks WHERE ShortName = @Name AND LevelID = @Lib AND OrganisationsID = @To)
    BEGIN PRINT 'Already moved: nothing to do.'; RETURN; END
    RAISERROR('No Library playbook called "%s" in $(FromCode).', 16, 1, @Name); RETURN;
END
IF EXISTS (SELECT 1 FROM $(Schema).Playbooks WHERE ShortName = @Name AND LevelID = @Lib AND OrganisationsID = @To)
BEGIN RAISERROR('$(ToCode) already has a Library playbook called "%s": nothing moved.', 16, 1, @Name); RETURN; END
INSERT #M SELECT p.PlaybooksID FROM $(Schema).Playbooks p
WHERE  p.SourcePlaybooksID IN (SELECT PlaybooksID FROM #M) AND p.OrganisationsID = @From AND p.PlaybooksID NOT IN (SELECT PlaybooksID FROM #M);
SELECT @n = COUNT(*) FROM #M;

BEGIN TRAN;
-- every table with a row of them (sessions too)
SELECT @sql += N'UPDATE $(Schema).' + QUOTENAME(t.name) + N' SET OrganisationsID = @To WHERE OrganisationsID <> @To AND PlaybooksID IN (SELECT PlaybooksID FROM #M);' + CHAR(10)
FROM   sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE  s.name = '$(Schema)' AND t.name NOT LIKE 'Transactions[_]%'
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'PlaybooksID')
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'OrganisationsID');
-- the sessions' responses and results
SELECT @sql += N'UPDATE x SET OrganisationsID = @To FROM $(Schema).' + QUOTENAME(t.name) + N' x JOIN $(Schema).Workbook_Sessions w ON w.Workbook_SessionsID = x.Workbook_SessionsID '
             + N'WHERE x.OrganisationsID <> @To AND w.PlaybooksID IN (SELECT PlaybooksID FROM #M);' + CHAR(10)
FROM   sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE  s.name = '$(Schema)' AND t.name NOT LIKE 'Transactions[_]%' AND t.name <> 'Workbook_Sessions'
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'Workbook_SessionsID')
AND    EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = t.object_id AND c.name = 'OrganisationsID');
EXEC sp_executesql @sql, N'@To nvarchar(20)', @To;
UPDATE p SET PublisherOrganisationsID = @To, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   $(Schema).Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID WHERE p.PublisherOrganisationsID = @From;

DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT PlaybooksID FROM #M;
OPEN c; FETCH c INTO @id;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC $(Schema).Notes_Log 'Playbooks', @id, @Note, NULL, 'Setup';
    FETCH c INTO @id;
END
CLOSE c; DEALLOCATE c;
COMMIT;

SELECT CONCAT('PLAYBOOK|', $(Schema).KWName(p.LevelID), '|', o.oLoginCode, '|', p.PlaybooksID) FROM $(Schema).Playbooks p JOIN #M m ON m.PlaybooksID = p.PlaybooksID
JOIN $(Schema).Organisations o ON o.OrganisationsID = p.OrganisationsID;
SELECT CONCAT('SESSIONS|', o.oLoginCode, '|', COUNT(*)) FROM $(Schema).Workbook_Sessions s JOIN #M m ON m.PlaybooksID = s.PlaybooksID
JOIN $(Schema).Organisations o ON o.OrganisationsID = s.OrganisationsID GROUP BY o.oLoginCode;
SELECT CONCAT('ROWS|', 'questions ', (SELECT COUNT(*) FROM $(Schema).Playbooks_Questions q JOIN #M m ON m.PlaybooksID = q.PlaybooksID WHERE q.OrganisationsID = @To),
              ' / dimensions ', (SELECT COUNT(*) FROM $(Schema).Playbooks_Dimensions d JOIN #M m ON m.PlaybooksID = d.PlaybooksID WHERE d.OrganisationsID = @To),
              ' / summaries ', (SELECT COUNT(*) FROM $(Schema).Playbooks_Summaries x JOIN #M m ON m.PlaybooksID = x.PlaybooksID WHERE x.OrganisationsID = @To),
              ' / left in $(FromCode): ', (SELECT COUNT(*) FROM $(Schema).Playbooks_Questions q JOIN #M m ON m.PlaybooksID = q.PlaybooksID WHERE q.OrganisationsID = @From));
