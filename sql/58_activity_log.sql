/*  58_activity_log.sql  (Athena-CE, CFGC, QwikWins, 1 Dec 2026)

    Rab, 1 Dec 2026: "We should keep an audit history of actions in the org. Just so we can track mis-use." ... "Yes,
    build the activity log". For every schema with a portal (ACE, CFG, QWS):
        1. <Schema>.Activity_Log: one row per action taken in the portal (every procedure the portal runs, except ones that
           only read), with who (and whom they were viewing as), the organisation, what, on what, and how it ended:
           Done, Stopped (the procedure said no, e.g. a missing reason), Refused (not allowed: a permission check) or Error.
           Written by Activity_Record (sql/cfgc/code/35), which the portal calls after each action (AceDb).
           Kept for good: a trigger refuses any change or deletion of a row (disable it deliberately to purge).
        2. the instructions of the Workbooks screen speak of workbooks (they said "playbooks in use"), and the new
           Activity log screen's instructions
    The procedure and the screen's view are templates: install-code.ps1 with sql/cfgc/code (35, 36; 30 Portal_Playbooks 1.1).
    Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max);
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Playbooks') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    ------------------------------------------------------------------------------------------ 1. the table
    IF OBJECT_ID(@s + '.Activity_Log') IS NULL BEGIN
        SET @sql = REPLACE(N'
CREATE TABLE #S#.Activity_Log (
    ID              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_#S#_Activity_Log PRIMARY KEY,
    ActivityDate    datetime2(0)   NOT NULL CONSTRAINT DF_#S#_Activity_Log_Date DEFAULT (sysdatetime()),
    OrganisationsID nvarchar(20)   NULL,       -- the organisation the person was working in
    OrgName         nvarchar(200)  NULL,
    UsersID         nvarchar(20)   NULL,       -- the person signed in (not whom they were viewing as)
    UserID          varchar(60)    NULL,       -- their login
    UserName        nvarchar(200)  NULL,
    Role            varchar(50)    NULL,       -- PortalAdmin, OrgAdmin, ...
    ViewingAs       nvarchar(200)  NULL,       -- a persona: whom they were viewing as
    ProcName        sysname        NOT NULL,   -- what ran, e.g. Workbook_Delete
    Command         varchar(40)    NULL,       -- e.g. DELETE
    Description     nvarchar(400)  NULL,       -- in words (Security_Permissions.Notes)
    TargetID        nvarchar(20)   NULL,       -- what it was done to
    TargetName      nvarchar(300)  NULL,
    Outcome         varchar(10)    NOT NULL,   -- Done | Stopped | Refused | Error
    Message         nvarchar(1000) NULL,       -- why it stopped, or the error
    Details         nvarchar(2000) NULL,       -- the values given (secrets masked)
    Portal          varchar(40)    NULL
);
CREATE INDEX IX_#S#_Activity_Log_Org ON #S#.Activity_Log (OrganisationsID, ActivityDate DESC);
CREATE INDEX IX_#S#_Activity_Log_Date ON #S#.Activity_Log (ActivityDate DESC);
', '#S#', @s);
        EXEC (@sql);
    END
    -- a plain index (a filtered one breaks procedures created with QUOTED_IDENTIFIER OFF)
    IF INDEXPROPERTY(OBJECT_ID(@s + '.Activity_Log'), 'IX_' + @s + '_Activity_Log_Target', 'IndexID') IS NULL BEGIN
        SET @sql = REPLACE(N'CREATE INDEX IX_#S#_Activity_Log_Target ON #S#.Activity_Log (TargetID);', '#S#', @s);
        EXEC (@sql);
    END
    SET @sql = REPLACE(N'
CREATE OR ALTER TRIGGER #S#.Activity_Log_KeepForGood ON #S#.Activity_Log INSTEAD OF UPDATE, DELETE AS
-- the activity log is a record of what people did: rows are never changed or removed (Rab, 1 Dec 2026)
BEGIN
    IF EXISTS (SELECT 1 FROM deleted) RAISERROR(''The activity log is kept for good: its rows cannot be changed or deleted.'', 16, 1);
END', '#S#', @s);
    EXEC (@sql);

    ------------------------------------------------------------------------------------------ 2. screen instructions
    IF OBJECT_ID(@s + '.Screen_Instructions') IS NOT NULL BEGIN
        SET @sql = REPLACE(N'
DECLARE @Sys nvarchar(20) = #S#.GETOrganisationID(''GETID'', ''/System''),
        @Active nvarchar(20) = #S#.GETKeywordID(''GETID'', ''/System'', ''RecordState'', ''Active''), @ID nvarchar(20);
DECLARE @T TABLE (ScreenKey varchar(60), ScreenName nvarchar(100), LookingAt nvarchar(2000), WhatYouCanDo nvarchar(2000));
INSERT @T VALUES
 (''Workbooks'', N''Workbooks'',
  N''Your organisation''''s workbooks: each one is a copy of a playbook from your Library that your team works through, answering its questions and adding the evidence. A workbook keeps the playbook version it was created with, so its results never change underneath you. Created and Last action show the date and time; point at them to see who.'',
  N''Select a workbook to work in it. Actions: move a workbook nobody has started yet to a newer version of its playbook, or delete a workbook (organisation administrators: it asks twice, and the deletion is recorded in the activity log). To start a new workbook, go to your Library and choose Create workbook.''),
 (''ActivityLog'', N''Activity log'',
  N''What people have done in the portal for your organisation, newest first: who (and whom they were viewing as), what, on what, and how it ended. Done = it was carried out; Stopped = the portal said no (e.g. something missing); Refused = the person was not allowed to; Error = something went wrong. The log is kept for good and cannot be changed.'',
  N''Narrow it by period, person, outcome or a word in what was done or what it was done to. Point at a row''''s details to see the values given (passwords and codes are never shown). Portal Admins can see every organisation.'');
DECLARE t CURSOR LOCAL FAST_FORWARD FOR SELECT ScreenKey FROM @T;
DECLARE @Key varchar(60);
OPEN t; FETCH t INTO @Key;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @ID = (SELECT TOP 1 Screen_InstructionsID FROM #S#.Screen_Instructions WHERE ScreenKey = @Key);
    IF @ID IS NULL
        INSERT #S#.Screen_Instructions (StatusID, OrganisationsID, ScreenKey, ScreenName, LookingAt, WhatYouCanDo, IsShown, Created, CreatedBy)
        SELECT @Active, @Sys, ScreenKey, ScreenName, LookingAt, WhatYouCanDo, 1, GETDATE(), ''Setup'' FROM @T WHERE ScreenKey = @Key;
    ELSE IF EXISTS (SELECT 1 FROM #S#.Screen_Instructions i JOIN @T x ON x.ScreenKey = i.ScreenKey
                    WHERE i.Screen_InstructionsID = @ID AND (ISNULL(i.LookingAt, '''') <> x.LookingAt OR ISNULL(i.WhatYouCanDo, '''') <> x.WhatYouCanDo)) BEGIN
        UPDATE i SET LookingAt = x.LookingAt, WhatYouCanDo = x.WhatYouCanDo, Modified = GETDATE(), ModifiedBy = ''Setup''
        FROM #S#.Screen_Instructions i JOIN @T x ON x.ScreenKey = i.ScreenKey WHERE i.Screen_InstructionsID = @ID;
        EXEC #S#.Notes_Log ''Screen_Instructions'', @ID, N''Instructions rewritten: they speak of workbooks, and of Created / Last action and deleting (1 Dec 2026).'', NULL, ''Setup'';
    END
    FETCH t INTO @Key;
END
CLOSE t; DEALLOCATE t;', '#S#', @s);
        EXEC (@sql);
    END
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT s = OBJECT_SCHEMA_NAME(object_id), name FROM sys.tables WHERE name = 'Activity_Log';
