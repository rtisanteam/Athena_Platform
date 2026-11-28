/*  33_CFG_file_checks.sql  (28 Nov 2026: Tools > Check a file, phase 1 - docs/file-check-utility-plan.md)

    A file check runs a client's file through the data import's own steps without touching the workbook's data: it is a
    data set of its own (a Data_Sets row with a CheckName, ReportType CHK_000001 ...), so its raw table, store, processed
    data and column map are its own. At most 4 per organisation (Data_Check).
        1. Data_Sets: CheckName, CheckPlaybookID, CheckSeries (the table's definition in CodeStore, as sql/cfg/28)
        2. the index on organisation and kind is no longer unique (a check has the same kind as the organisation's data set)
        3. permissions: Data_Check NEW / DELETE (Portal admins, for now)
        4. the instructions of the two screens (Check a file, File check)
    Then the code (sql/cfg/code: Data_Sources_View 1.3, Portal_Data_Checks, Data_Check, Data_Upload 2.9, Data_Process 1.1).
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
---------------------------------------------------------------------------------------------- 1. Data_Sets: the check's columns
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Line nvarchar(400) = N'    [FileKind] varchar(30) NOT NULL DEFAULT (`Transactions`), -- the kind of file (keyword DataFileKind): an organisation has a data set per kind',
        @Add nvarchar(1000) = N'
    [CheckName] nvarchar(100) NULL,                     -- a file check (Tools > Check a file, sql/cfg/33): its name; NULL = the organisation''s own data set
    [CheckPlaybookID] nvarchar(20) NULL,                -- a file check: the workbook whose checks and calculations it uses
    [CheckSeries] bit NULL,                             -- a file check: part of a series of files (merged before the checks)';
UPDATE CFG.CodeStore SET CSCodeString = REPLACE(CSCodeString, @Line, @Line + @Add), Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = 'Data_Sets' AND CSVersion = 1.0
AND    CHARINDEX('[CheckName]', CSCodeString) = 0 AND CHARINDEX(@Line, CSCodeString) > 0;
IF NOT EXISTS (SELECT 1 FROM CFG.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = 'Data_Sets' AND CHARINDEX('[CheckName]', CSCodeString) > 0)
    THROW 50000, 'The Data_Sets definition in CodeStore was not as expected: add the check columns by hand (see sql/cfg/28).', 1;
EXEC CFG.CodeStore_InstallTable 'Data_Sets';
GO
---------------------------------------------------------------------------------------------- 2. indexes
-- one data set per organisation and kind of file, not counting checks: kept by Data_Upload (it makes one only when there is
-- none) and Data_Check (a check's name is unique for the organisation). Not a filtered unique index: the procedures and the
-- trigger that write to Data_Sets were created with QUOTED_IDENTIFIER OFF, and a filtered index would make their writes fail.
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Data_Sets_OrgKind') DROP INDEX UX_Data_Sets_OrgKind ON CFG.Data_Sets;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Sets_OrgKind') CREATE INDEX IX_Data_Sets_OrgKind ON CFG.Data_Sets (OrganisationsID, FileKind);
GO
---------------------------------------------------------------------------------------------- 3. permissions
MERGE CFG.Security_Permissions AS t
USING (VALUES ('Data_Check', 'NEW',    'PortalAdmin', 'Start a file check (Tools > Check a file)'),
              ('Data_Check', 'DELETE', 'PortalAdmin', 'Delete a file check, with its tables')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = 'System'
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
SELECT ProcName, Command, Requirement FROM CFG.Security_Permissions WHERE ProcName = 'Data_Check';
GO
---------------------------------------------------------------------------------------------- 4. the screens' instructions
DECLARE @Sys nvarchar(20) = (SELECT TOP 1 OrganisationsID FROM CFG.Screen_Instructions WHERE ScreenKey = 'Workbooks'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Now datetime = GETDATE();
INSERT INTO CFG.Screen_Instructions (StatusID, OrganisationsID, ScreenKey, ScreenName, LookingAt, WhatYouCanDo, IsShown, Notes_History, Created, CreatedBy)
SELECT @Active, @Sys, v.K, v.N, v.L, v.W, 1, CONCAT(FORMAT(@Now, 'dd MMM yyyy HH:mm:ss'), N' · Setup', CHAR(10), N'Instructions added.', CHAR(10), REPLICATE('-', 40)), @Now, 'Setup'
FROM  (VALUES
       ('CheckFiles', 'Check a file',
        N'The file checks: each one runs a client''s file through the same steps as the workbook (column map, checks, load and the processed data) in a space of its own, so the workbook''s data is never touched. Up to 4 at once.',
        N'Start a New check: name it, choose the workbook whose checks and calculations to use and the kind of file, then upload the file on its page. Open a check to carry on with it; delete one (Actions) to make space for another.'),
       ('CheckFile', 'File check',
        N'One file check: its file and the workbook''s steps for it, in tabs. Its column map started as a copy of the workbook''s, and changes made here stay in the check.',
        N'Upload the file with its data date, then follow the tabs: run the checks, confirm the column map and load, then download the processed data (tab 5). To check another file, start a new check.')
) v (K, N, L, W)
WHERE  @Sys IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CFG.Screen_Instructions s WHERE s.ScreenKey = v.K);
PRINT CONCAT('Screen instructions added: ', @@ROWCOUNT);
