/*  62_linked_playbooks.sql  (Athena-CE, CFGC, QwikWins, 1 Dec 2026)

    Rab, 1 Dec 2026: a NIST playbook and a CMMC playbook, CMMC copying parts of NIST and keeping the link, so updates can
    be pulled in and workbooks synced; mappings between standards so an ISO 27001 aligned organisation can create a NIST
    workbook answered from its ISO answers. "Go with your suggestions on all three": started workbooks take wording and
    new questions (answers kept; changed answer lists or rules need a new workbook); translated answers arrive as
    Proposed, to be confirmed; the mappings are kept at Store level.
    Tables (install-table.ps1): Playbooks_Questions 2.3 (LinkSource, LinkKey, LinkVersion, ProposedFrom), Playbooks_Maps 1.0.
    Code (install-code.ps1, sql/cfgc/code): Playbook_CopyTree 1.8, Workbook_Respond 1.3 (CONFIRM), Playbook_Sync 1.0,
    Workbook_Prefill 1.0, Portal_Playbooks 1.2, Portal_Playbook_Content 1.5.
    This script, for every schema: the ResponseStatus keyword Proposed, and the portal's permissions. Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Playbooks_Questions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
DECLARE @Sys nvarchar(20) = #S#.GETOrganisationID(''GETID'', ''/System''), @Active nvarchar(20) = #S#.GETKeywordID(''GETID'', ''/System'', ''RecordState'', ''Active'');
IF NOT EXISTS (SELECT 1 FROM #S#.Keywords WHERE OrganisationsID = @Sys AND kCategoryName = ''ResponseStatus'' AND kName = ''Proposed'')
    INSERT INTO #S#.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
    VALUES (@Sys, @Active, ''Playbooks'', ''ResponseStatus'', ''Proposed'', ''Proposed from another workbook, to be confirmed'', 5, GETDATE(), ''Setup'');
MERGE #S#.Security_Permissions AS t
USING (VALUES (''Playbook_Sync'', ''SECTIONS'',       ''OrgAdmin'', ''The sections of a Store playbook, to copy from''),
              (''Playbook_Sync'', ''INCLUDE'',        ''OrgAdmin'', ''Copy sections of another playbook, keeping the link''),
              (''Playbook_Sync'', ''SOURCECHECK'',    ''OrgAdmin'', ''What has changed in the playbooks a playbook was copied from''),
              (''Playbook_Sync'', ''SOURCEUPDATE'',   ''OrgAdmin'', ''Update a playbook from the playbooks it was copied from''),
              (''Playbook_Sync'', ''WORKBOOKCHECK'',  ''OrgAdmin'', ''What moving a workbook to a newer version would change''),
              (''Playbook_Sync'', ''WORKBOOKUPDATE'', ''OrgAdmin'', ''Bring a workbook up to a newer version, keeping its answers''),
              (''Workbook_Prefill'', ''PREVIEW'',     ''OrgAdmin'', ''The answers other workbooks would propose''),
              (''Workbook_Prefill'', ''APPLY'',       ''OrgAdmin'', ''Propose answers from the organisation''''s other workbooks''),
              (''Workbook_Respond'', ''CONFIRM'',     ''Write'',    ''Confirm an answer proposed from another workbook'')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT 'ACE' s, ProcName, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName IN ('Playbook_Sync', 'Workbook_Prefill') OR (ProcName = 'Workbook_Respond' AND Command = 'CONFIRM')
ORDER BY 2, 3;

/*  2 Dec 2026: sample answers for a workbook (Workbook_SampleData FILL, organisation administrators). Playbooks 2.1 adds
    IsSample (install-table.ps1); Playbooks_View 2.1, Portal_Workbook_Report_Questions 1.0 (install-code.ps1). */
DECLARE @s2 sysname, @sql2 nvarchar(max);
DECLARE sc2 CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc2; FETCH sc2 INTO @s2;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql2 = REPLACE(N'
IF NOT EXISTS (SELECT 1 FROM #S#.Security_Permissions WHERE ProcName = ''Workbook_SampleData'' AND Command = ''FILL'')
    INSERT #S#.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
    VALUES (''Workbook_SampleData'', ''FILL'', ''OrgAdmin'', ''Fill a workbook with generated sample answers, to see the reports'', GETDATE(), ''System'');', '#S#', @s2);
    EXEC (@sql2);
    FETCH sc2 INTO @s2;
END
CLOSE sc2; DEALLOCATE sc2;
