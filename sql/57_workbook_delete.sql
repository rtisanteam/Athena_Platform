/*  57_workbook_delete.sql  (Athena-CE, CFGC, QwikWins, 1 Dec 2026)

    Rab, 1 Dec 2026: "As app admin can I have the ability to delete a workbook and related items to reset after testing
    with it? ... maybe as the admin for the org as well. Just give them a couple of are you sure as it will delete data".
    The procedure is sql/cfgc/code/19_Workbook_Delete.sql (install-code.ps1, each schema). This script gives the portal
    permission: Workbook_Delete PREVIEW / DELETE for organisation administrators (Portal Admins pass that too).
    Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Workbook_Delete'', ''PREVIEW'', ''OrgAdmin'', ''What deleting a workbook would remove (the first "are you sure")''),
              (''Workbook_Delete'', ''DELETE'',  ''OrgAdmin'', ''Delete a workbook with its answers, documents, uploaded data and file checks'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT 'ACE' s, ProcName, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName = 'Workbook_Delete'
UNION ALL SELECT 'CFG', ProcName, Command, Requirement FROM CFG.Security_Permissions WHERE ProcName = 'Workbook_Delete'
UNION ALL SELECT 'QWS', ProcName, Command, Requirement FROM QWS.Security_Permissions WHERE ProcName = 'Workbook_Delete';
