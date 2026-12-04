/*  76_playbook_import.sql  (Athena-CE, CFGC and QwikWins, 4 Dec 2026)

    Rab, 4 Dec 2026: "an Excel file that allows them to build a playbook in the sheet and then import it".
    Playbook_Import (sql/cfgc/code/58, installed with install-code.ps1) reads the Excel playbook template
    (docs/templates/Playbook template.xlsx) into a new Draft playbook in the Library. This script: the portal's
    permission. Both commands (CHECK, IMPORT): the organisation's administrators (they look after its Library).
    Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Playbook_Import'', ''*'', ''OrgAdmin'', ''A new Library playbook from the Excel playbook template: check it, then import it'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT 'ACE' s, ProcName, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName = 'Playbook_Import'
UNION ALL SELECT 'CFG', ProcName, Command, Requirement FROM CFG.Security_Permissions WHERE ProcName = 'Playbook_Import'
UNION ALL SELECT 'QWS', ProcName, Command, Requirement FROM QWS.Security_Permissions WHERE ProcName = 'Playbook_Import';
