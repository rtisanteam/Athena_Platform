/*  68_forms_builder.sql  (QwikWins stage 3, with Athena-CE and CFGC, 3 Dec 2026)

    The forms builder (docs/qwikwins-journeys-design.md, stage 3): Form_Design (sql/cfgc/code/47) and the views
    Portal_Form_Questions / _Options / _Dimensions (48-50), installed with install-code.ps1. This script: the portal's
    permissions. Every command: the organisation's administrators (they design its Library). Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Form_Design'', ''*'', ''OrgAdmin'', ''The forms builder: design a course or form in the Library, and bring its workbooks up to date'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT ProcName, Command, Requirement FROM QWS.Security_Permissions WHERE ProcName = 'Form_Design';
