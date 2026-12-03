/*  66_qws_journeys.sql  (QwikWins, with Athena-CE and CFGC, 2 Dec 2026)

    Stage 1 of docs/qwikwins-journeys-design.md: courses and forms people take one by one. Tables (install-table.ps1,
    sql/cfgc/tables): Playbooks 2.2, Playbooks_Questions 2.4, Playbooks_Answers 2.1, Playbooks_Dimensions,
    Workbook_Sessions, Workbook_Responses, Workbook_Results. Code (install-code.ps1): Playbook_CopyTree 1.9, Session_Manage.
    This script: the portal's permissions (3 Dec: also Playbook_Manage and Playbook_Edit, missing in QWS, so its administrators
    can create workbooks). START, RESPOND and SUBMIT: anyone in the organisation (the procedure keeps each
    person to their own session); RESCORE: administrators. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Session_Manage'', ''START'',   ''Any'',      ''Start a course or form (a session of your own)''),
              (''Session_Manage'', ''RESPOND'', ''Any'',      ''Answer a question in your own session''),
              (''Session_Manage'', ''SUBMIT'',  ''Any'',      ''Submit your own session; its results are worked out''),
              (''Session_Manage'', ''RESCORE'', ''OrgAdmin'', ''Work a session''''s results out again''),
              (''Playbook_Manage'', ''*'',      ''OrgAdmin'', ''Manage playbooks: create workbooks, new versions, submit to the Store''),
              (''Playbook_Edit'',   ''*'',      ''OrgAdmin'', ''Edit a playbook''''s content'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT ProcName, Command, Requirement FROM QWS.Security_Permissions WHERE ProcName = 'Session_Manage' ORDER BY Command;
