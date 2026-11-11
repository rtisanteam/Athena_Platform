/*  03_CFG_identity_seed.sql  (CFGC foundation - settings, permissions, audit triggers, company codes, organisations, users)

    Runs after 01 (tables) and 02 (modules). Safe to run again: everything is added only when missing.

    CFGC = Cash for Growth Club.
    1. Keywords on the System organisation: branding, sign-in and session settings, roles, RACI, default groups
    2. Security_Permissions for every portal procedure (the same rules as Athena-CE)
    3. Task queue: the session and task purge types and their daily schedules
    4. MasterTriggers (audit to Transactions_) for the new tables, from the CodeStore template
    5. Company codes start with CFG: the System organisation becomes CFGSYS; a CHECK constraint refuses any other prefix
    6. Organisations, each at the top of its own tree: CFGC Administration (CFGADMIN, no clients below it), Cash for Growth
       Club (CFGCLUB, the app admins: setting Security / AppAdminOrganisation) and the demo clients Nova Forge (CFGNOVA),
       Seismic (CFGSEISMIC), EXN (CFGEXN)
    7. Super admin (PortalAdmin) in CFGC Administration: Rab Bassi (Nick Wright: see 05_CFG_cfgc_structure.sql).
    8. Logos: the CFGC logo for CFGC Administration, a simple one for each demo client (static files in the portal).
       Sign-ins (logins and passwords) are created separately - see README.md.
    (0. first repairs the seed rows that were copied from ACE with ACE's IDs.)
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 0. repair rows copied from ACE
-- The first CFG seed rows (System keywords, CodeStore templates) were copied from ACE and still pointed at ACE's System
-- organisation and ACE's 'Active' keyword. Re-point anything that refers to an organisation or status CFG does not have.
DECLARE @CfgSys nvarchar(20) = (SELECT OrganisationsID FROM CFG.Organisations WHERE oName = 'System');
UPDATE CFG.Keywords  SET OrganisationsID = @CfgSys WHERE OrganisationsID NOT IN (SELECT OrganisationsID FROM CFG.Organisations);
UPDATE CFG.CodeStore SET OrganisationsID = @CfgSys WHERE OrganisationsID NOT IN (SELECT OrganisationsID FROM CFG.Organisations);
DECLARE @CfgActive nvarchar(20) = (SELECT KeywordsID FROM CFG.Keywords
                                   WHERE OrganisationsID = @CfgSys AND kCategoryName = 'RecordState' AND kName = 'Active');
UPDATE CFG.Keywords      SET StatusID = @CfgActive WHERE StatusID NOT IN (SELECT KeywordsID FROM CFG.Keywords);
UPDATE CFG.CodeStore     SET StatusID = @CfgActive WHERE StatusID NOT IN (SELECT KeywordsID FROM CFG.Keywords);
UPDATE CFG.Organisations SET StatusID = @CfgActive WHERE StatusID NOT IN (SELECT KeywordsID FROM CFG.Keywords);
GO

DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
IF @Sys IS NULL OR @Active IS NULL BEGIN RAISERROR('CFG.Organisations needs the System organisation and its RecordState keywords first.', 16, 1); RETURN; END

---------------------------------------------------------------------------------------------- 1. keywords
DECLARE @kw TABLE (Cat nvarchar(50), Name nvarchar(50), Descr nvarchar(50), Ord int, Val real, Field nvarchar(200));
INSERT @kw VALUES
    ('Audit',        'All',                  '1 = write Transactions_ archive rows, 0 = off',   1, 1,    'Transactions_*'),
    ('Branding',     'ProductName',          'CFGC',                                            1, NULL, 'Portal'),
    ('Branding',     'Tagline',              'Cash for Growth Club',                            2, NULL, 'Portal'),
    ('Branding',     'DefaultLogo',          '/images/cfgc-logo.png',                           3, NULL, 'Portal'),
    ('Security',     'SessionIdleMinutes',   'Minutes of inactivity before a session ends',     1, 30,   'CFG.Sessions'),
    ('Security',     'SessionMaxHours',      'Hours before a session ends regardless',          2, 12,   'CFG.Sessions'),
    ('Security',     'PortalAppName',        'CFGC Portal',                                     3, NULL, 'CFG.Sessions'),
    ('Security',     'SessionRetentionDays', 'Days to keep ended sessions before deleting',     4, 90,   'CFG.Sessions'),
    ('Security',     'SessionPurgeHours',    'Hours between automatic session purges',          5, 24,   'CFG.Sessions'),
    ('Security',     'TaskQRetentionDays',   'Days to keep finished tasks before deleting',     6, 30,   'CFG.TaskQ'),
    ('Security',     'PasswordMinLength',    'Minimum number of characters in a password',      7, 10,   'CFG.Logins'),
    ('Security',     'AppAdminOrganisation', 'CFGCLUB',                                         8, NULL, 'CFG.GetAccessLevel'),
    ('UserRole',     'PortalAdmin',          'Rtisan portal administrator',                     1, NULL, 'Users.uRoleID'),
    ('UserRole',     'OrgAdmin',             'Manages users, groups and settings',              2, NULL, 'Users.uRoleID'),
    ('UserRole',     'User',                 'Works with the organisation''s data',             3, NULL, 'Users.uRoleID'),
    ('RACI',         'R',                    'Responsible',                                     1, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'A',                    'Accountable',                                     2, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'C',                    'Consulted',                                       3, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'I',                    'Informed',                                        4, NULL, 'Groups_Members.gmRACI'),
    ('DefaultGroup', 'Management',           'Directors and senior management',                 1, NULL, 'Groups.gName'),
    ('DefaultGroup', 'Finance',              'Finance team',                                    2, NULL, 'Groups.gName'),
    ('DefaultGroup', 'Credit Control',       'Collections and customer accounts',               3, NULL, 'Groups.gName'),
    ('DefaultGroup', 'Sales',                'Sales and account management',                    4, NULL, 'Groups.gName'),
    ('OrgType',      'Partner',              'Works with its own clients',                      4, NULL, 'Organisations.oTypeID');

INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @Sys, @Active, k.Field, k.Cat, k.Name, k.Descr, k.Ord, k.Val, GETDATE(), 'System'
FROM   @kw k
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = k.Cat AND x.kName = k.Name);
PRINT CONCAT('Keywords added: ', @@ROWCOUNT);
GO

---------------------------------------------------------------------------------------------- 2. permissions
MERGE CFG.Security_Permissions AS t
USING (VALUES
    ('CodeStore_Manage',     '*',             'Deny',        'scripts only'),
    ('Directory_Resolve',    '*',             'Public',      'sign-in step 0'),
    ('Groups_Manage',        '*',             'OrgAdmin',    NULL),
    ('Keywords_Manage',      '*',             'PortalAdmin', NULL),
    ('Keywords_Manage',      'LIST',          'Any',         NULL),
    ('Logins_Manage',        '*',             'OrgAdmin',    NULL),
    ('Logins_Manage',        'GETCREDENTIAL', 'Deny',        'sign-in procedures only'),
    ('Logins_Manage',        'LOGINRESULT',   'Deny',        'sign-in procedures only'),
    ('Logins_Manage',        'START2FA',      'Deny',        'sign-in procedures only'),
    ('Logins_Manage',        'VERIFY2FA',     'Deny',        'sign-in procedures only'),
    ('Notes_Save',           '*',             'OrgAdmin',    NULL),
    ('Organisations_Edit',   '*',             'OrgAdmin',    NULL),
    ('Organisations_Manage', '*',             'PortalAdmin', NULL),
    ('Organisations_SetLogo','SET',           'OrgAdmin',    NULL),
    ('TaskQ_Cancel',         '*',             'OrgAdmin',    NULL),
    ('TaskQ_Manager',        '*',             'Deny',        'task worker only'),
    ('TaskQ_Request',        '*',             'Deny',        NULL),
    ('TaskQ_Request',        'SessionPurge',  'PortalAdmin', NULL),
    ('TaskQ_Request',        'TaskQPurge',    'PortalAdmin', NULL),
    ('TaskQ_RunAll',         '*',             'Deny',        'task worker only'),
    ('Users_Manage',         '*',             'OrgAdmin',    NULL)
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
                      VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
PRINT CONCAT('Permissions added: ', @@ROWCOUNT);
GO

---------------------------------------------------------------------------------------------- 3. task queue
MERGE CFG.TaskQ_Types AS t
USING (VALUES ('SessionPurge', 'Task_SessionPurge', 'Close abandoned sessions and delete old ended ones', 3, 15),
              ('TaskQPurge',   'Task_TaskQPurge',   'Delete finished tasks older than TaskQRetentionDays', 3, 15)) AS s (TaskType, ProcName, Description, MaxAttempts, RetryMinutes)
ON t.TaskType = s.TaskType
WHEN NOT MATCHED THEN INSERT (TaskType, ProcName, Description, MaxAttempts, RetryMinutes, Enabled)
                      VALUES (s.TaskType, s.ProcName, s.Description, s.MaxAttempts, s.RetryMinutes, 1);

MERGE CFG.TaskQ_Schedules AS t
USING (VALUES ('Daily session purge', 'SessionPurge', 1440, '02:00'),
              ('Daily task purge',    'TaskQPurge',   1440, '02:15')) AS s (ScheduleName, TaskType, EveryMinutes, AtTime)
ON t.ScheduleName = s.ScheduleName
WHEN NOT MATCHED THEN INSERT (ScheduleName, TaskType, EveryMinutes, NextRun, Enabled)
                      VALUES (s.ScheduleName, s.TaskType, s.EveryMinutes,
                              DATEADD(day, 1, CAST(CAST(GETDATE() AS date) AS datetime) + CAST(s.AtTime AS datetime)), 1);
GO

---------------------------------------------------------------------------------------------- 4. MasterTriggers
DECLARE @tpl nvarchar(max), @t sysname, @sql nvarchar(max), @n int = 0;
SELECT TOP 1 @tpl = CSCodeString FROM CFG.CodeStore
WHERE  CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' ORDER BY CSVersion DESC;
IF @tpl IS NULL BEGIN RAISERROR('No MasterTrigger template in CFG.CodeStore.', 16, 1); RETURN; END

DECLARE tg CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t
    WHERE  t.schema_id = SCHEMA_ID('CFG') AND t.name NOT LIKE 'Transactions[_]%'
    AND    OBJECT_ID('CFG.' + QUOTENAME('Transactions_' + t.name)) IS NOT NULL
    AND    COL_LENGTH('CFG.' + QUOTENAME(t.name), t.name + 'ID') IS NOT NULL
    AND    OBJECT_ID('CFG.' + QUOTENAME(t.name + '_MasterTrigger')) IS NULL
    ORDER  BY t.name;
OPEN tg; FETCH NEXT FROM tg INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'CFG'), '{@TableName}', @t);
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql;
    SET @n += 1;
    FETCH NEXT FROM tg INTO @t;
END
CLOSE tg; DEALLOCATE tg;
PRINT CONCAT('MasterTriggers created: ', @n);
GO

---------------------------------------------------------------------------------------------- 5. company codes
UPDATE CFG.Organisations SET oLoginCode = 'CFGSYS', Modified = GETDATE(), ModifiedBy = 'System'
WHERE  oName = 'System' AND ISNULL(oLoginCode, '') <> 'CFGSYS';
IF OBJECT_ID('CFG.CK_Organisations_LoginCode') IS NULL
    ALTER TABLE CFG.Organisations WITH CHECK ADD CONSTRAINT CK_Organisations_LoginCode CHECK (oLoginCode LIKE 'CFG%');
GO

---------------------------------------------------------------------------------------------- 6. organisations
IF CFG.GETOrganisationID('GETID', '/CFGC Administration') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'CFGC Administration', @inType = 'Admin', @inSchema = 'CFG', @inCode = 'CFGADMIN',
         @inNotes = 'The operator: holds the CFGC super admins, and builds the Data Harvester templates.';
IF CFG.GETOrganisationID('GETID', '/Nova Forge') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'Nova Forge', @inType = 'Customer', @inSchema = 'CFG', @inCode = 'CFGNOVA',
         @inNotes = 'Demo client.';
IF CFG.GETOrganisationID('GETID', '/Seismic') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'Seismic', @inType = 'Customer', @inSchema = 'CFG', @inCode = 'CFGSEISMIC',
         @inNotes = 'Demo client.';
IF CFG.GETOrganisationID('GETID', '/EXN') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'EXN', @inType = 'Customer', @inSchema = 'CFG', @inCode = 'CFGEXN',
         @inNotes = 'Demo client.';
-- 11 Nov 2026: the Cash for Growth Club business - owns the master library of playbooks; its Org Admins are the app admins
IF CFG.GETOrganisationID('GETID', '/Cash for Growth Club') IS NULL
    EXEC CFG.Organisations_Manage 'ADD', @inName = 'Cash for Growth Club', @inType = 'Admin', @inSchema = 'CFG', @inCode = 'CFGCLUB',
         @inNotes = 'Cash for Growth Club (CFGC): owns the master library of playbooks (e.g. the Accounts Receivable Model).';
GO

---------------------------------------------------------------------------------------------- 7. super admins
DECLARE @admins TABLE (First varchar(50), Last varchar(50), Email varchar(100), Job varchar(100));
INSERT @admins VALUES ('Rab',  'Bassi',  'rab@rtisan.co.uk',                  'Director');
-- Nick Wright is an Org Admin in Cash for Growth Club (05_CFG_cfgc_structure.sql)

DECLARE @f varchar(50), @l varchar(50), @e varchar(100), @j varchar(100);
DECLARE ad CURSOR LOCAL FAST_FORWARD FOR SELECT First, Last, Email, Job FROM @admins;
OPEN ad; FETCH NEXT FROM ad INTO @f, @l, @e, @j;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF NOT EXISTS (SELECT 1 FROM CFG.Users WHERE uEmailAddress = @e)
        EXEC CFG.Users_Manage 'ADD', @inOrg = '/CFGC Administration', @inFirstName = @f, @inLastName = @l,
             @inEmail = @e, @inJobTitle = @j, @inRole = 'PortalAdmin';
    FETCH NEXT FROM ad INTO @f, @l, @e, @j;
END
CLOSE ad; DEALLOCATE ad;
GO

SELECT Organisation = o.oName, LoginCode = o.oLoginCode, ReportsInto = p.oName,
       People = (SELECT COUNT(*) FROM CFG.Users u WHERE u.OrganisationsID = o.OrganisationsID),
       Groups = (SELECT COUNT(*) FROM CFG.Groups g WHERE g.OrganisationsID = o.OrganisationsID)
FROM   CFG.Organisations o LEFT JOIN CFG.Organisations p ON p.OrganisationsID = o.ParentOrganisationsID
ORDER  BY CASE WHEN o.ParentOrganisationsID IS NULL THEN 0 ELSE 1 END, o.oName;
GO

---------------------------------------------------------------------------------------------- 8. logos (only where none is set)
UPDATE o SET oLogoPath = l.LogoPath, Modified = GETDATE(), ModifiedBy = 'System'
FROM   CFG.Organisations o
JOIN   (VALUES ('CFGADMIN', '/images/cfgc-logo.png'), ('CFGCLUB', '/images/cfgc-logo.png'), ('CFGNOVA', '/images/orgs/cfgnova.svg'),
               ('CFGSEISMIC', '/images/orgs/cfgseismic.svg'), ('CFGEXN', '/images/orgs/cfgexn.svg')) l (Code, LogoPath)
       ON l.Code = o.oLoginCode
WHERE  ISNULL(o.oLogoPath, '') = '';
GO
