/*  03_QWS_identity_seed.sql  (QwikWins foundation - settings, permissions, audit triggers, company codes, the admin organisation)

    Runs after 00 (base), 01 (tables) and 02 (modules). Safe to run again: everything is added only when missing.
    1. Keywords on the System organisation: branding, sign-in and session settings, roles, RACI, default groups,
       QwikWins organisation types (Wayfinder, Community, Client), and the Store owner (Library / Owner)
    2. Security_Permissions for every portal procedure (the same rules as Athena-CE and CFGC)
    3. Task queue: the session and task purge types and their daily schedules
    4. MasterTriggers (audit to Transactions_) for the identity tables, from the CodeStore template
    5. Company codes start with QWS: the System organisation is QWSSYS; a CHECK constraint refuses any other prefix
    6. QWS_Admin (QWSADMIN): the platform. It holds the super admins, runs the Store and is the app admin organisation.
    7. Super admin (PortalAdmin) in QWS_Admin: Rab Bassi.
    The demo organisations and people are in 04; sign-ins and temporary passwords are set separately, never in a script.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

DECLARE @Sys nvarchar(20) = QWS.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
IF @Sys IS NULL OR @Active IS NULL BEGIN RAISERROR('QWS.Organisations needs the System organisation and its RecordState keywords first (00_QWS_base.sql).', 16, 1); RETURN; END

---------------------------------------------------------------------------------------------- 1. keywords
DECLARE @kw TABLE (Cat nvarchar(50), Name nvarchar(50), Descr nvarchar(50), Ord int, Val real, Field nvarchar(200));
INSERT @kw VALUES
    ('Audit',        'All',                  '1 = write Transactions_ archive rows, 0 = off',   1, 1,    'Transactions_*'),
    ('Branding',     'ProductName',          'QwikWins',                                        1, NULL, 'Portal'),
    ('Branding',     'Tagline',              'When Experience Mentors, you accelerate',                             2, NULL, 'Portal'),
    ('Branding',     'DefaultLogo',          '/images/qwikwins-logo.webp',                            3, NULL, 'Portal'),
    ('Security',     'SessionIdleMinutes',   'Minutes of inactivity before a session ends',     1, 30,   'QWS.Sessions'),
    ('Security',     'SessionMaxHours',      'Hours before a session ends regardless',          2, 12,   'QWS.Sessions'),
    ('Security',     'PortalAppName',        'QwikWins Portal',                                 3, NULL, 'QWS.Sessions'),
    ('Security',     'SessionRetentionDays', 'Days to keep ended sessions before deleting',     4, 90,   'QWS.Sessions'),
    ('Security',     'SessionPurgeHours',    'Hours between automatic session purges',          5, 24,   'QWS.Sessions'),
    ('Security',     'TaskQRetentionDays',   'Days to keep finished tasks before deleting',     6, 30,   'QWS.TaskQ'),
    ('Security',     'PasswordMinLength',    'Minimum number of characters in a password',      7, 10,   'QWS.Logins'),
    ('Security',     'AppAdminOrganisation', 'QWSADMIN',                                        8, NULL, 'QWS.GetAccessLevel'),
    ('Library',      'Owner',                'QWSADMIN',                                        1, NULL, 'Store_OwnerID'),
    ('UserRole',     'PortalAdmin',          'Rtisan portal administrator',                     1, NULL, 'Users.uRoleID'),
    ('UserRole',     'OrgAdmin',             'Manages users, groups and settings',              2, NULL, 'Users.uRoleID'),
    ('UserRole',     'User',                 'Works with the organisation''s content',          3, NULL, 'Users.uRoleID'),
    ('RACI',         'R',                    'Responsible',                                     1, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'A',                    'Accountable',                                     2, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'C',                    'Consulted',                                       3, NULL, 'Groups_Members.gmRACI'),
    ('RACI',         'I',                    'Informed',                                        4, NULL, 'Groups_Members.gmRACI'),
    ('DefaultGroup', 'Management',           'Runs the organisation',                           1, NULL, 'Groups.gName'),
    ('DefaultGroup', 'Subscribers',          'Pathfinders: people who take the content',        2, NULL, 'Groups.gName'),
    ('OrgType',      'Wayfinder',            'A Wayfinder: authors and publishes content',      5, NULL, 'Organisations.oTypeID'),
    ('OrgType',      'Community',            'A community of individuals (a client)',           6, NULL, 'Organisations.oTypeID'),
    ('OrgType',      'Client',               'A business that takes a Wayfinder''s content',    7, NULL, 'Organisations.oTypeID');

INSERT INTO QWS.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @Sys, @Active, k.Field, k.Cat, k.Name, k.Descr, k.Ord, k.Val, GETDATE(), 'System'
FROM   @kw k
WHERE  NOT EXISTS (SELECT 1 FROM QWS.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = k.Cat AND x.kName = k.Name);
DECLARE @n int = @@ROWCOUNT;
PRINT CONCAT('Keywords added: ', @n);
GO

---------------------------------------------------------------------------------------------- 2. permissions
MERGE QWS.Security_Permissions AS t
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
DECLARE @n int = @@ROWCOUNT;
PRINT CONCAT('Permissions added: ', @n);
GO

---------------------------------------------------------------------------------------------- 3. task queue
MERGE QWS.TaskQ_Types AS t
USING (VALUES ('SessionPurge', 'Task_SessionPurge', 'Close abandoned sessions and delete old ended ones', 3, 15),
              ('TaskQPurge',   'Task_TaskQPurge',   'Delete finished tasks older than TaskQRetentionDays', 3, 15)) AS s (TaskType, ProcName, Description, MaxAttempts, RetryMinutes)
ON t.TaskType = s.TaskType
WHEN NOT MATCHED THEN INSERT (TaskType, ProcName, Description, MaxAttempts, RetryMinutes, Enabled)
                      VALUES (s.TaskType, s.ProcName, s.Description, s.MaxAttempts, s.RetryMinutes, 1);

MERGE QWS.TaskQ_Schedules AS t
USING (VALUES ('Daily session purge', 'SessionPurge', 1440, '02:00'),
              ('Daily task purge',    'TaskQPurge',   1440, '02:15')) AS s (ScheduleName, TaskType, EveryMinutes, AtTime)
ON t.ScheduleName = s.ScheduleName
WHEN NOT MATCHED THEN INSERT (ScheduleName, TaskType, EveryMinutes, NextRun, Enabled)
                      VALUES (s.ScheduleName, s.TaskType, s.EveryMinutes,
                              DATEADD(day, 1, CAST(CAST(GETDATE() AS date) AS datetime) + CAST(s.AtTime AS datetime)), 1);
GO

---------------------------------------------------------------------------------------------- 4. MasterTriggers
DECLARE @tpl nvarchar(max), @t sysname, @sql nvarchar(max), @n int = 0;
SELECT TOP 1 @tpl = CSCodeString FROM QWS.CodeStore
WHERE  CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' ORDER BY CSVersion DESC;
IF @tpl IS NULL BEGIN RAISERROR('No MasterTrigger template in QWS.CodeStore.', 16, 1); RETURN; END

DECLARE tg CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t
    WHERE  t.schema_id = SCHEMA_ID('QWS') AND t.name NOT LIKE 'Transactions[_]%'
    AND    OBJECT_ID('QWS.' + QUOTENAME('Transactions_' + t.name)) IS NOT NULL
    AND    COL_LENGTH('QWS.' + QUOTENAME(t.name), t.name + 'ID') IS NOT NULL
    AND    OBJECT_ID('QWS.' + QUOTENAME(t.name + '_MasterTrigger')) IS NULL
    ORDER  BY t.name;
OPEN tg; FETCH NEXT FROM tg INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'QWS'), '{@TableName}', @t);
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql;
    SET @n += 1;
    FETCH NEXT FROM tg INTO @t;
END
CLOSE tg; DEALLOCATE tg;
PRINT CONCAT('MasterTriggers created: ', @n);
GO

---------------------------------------------------------------------------------------------- 5. company codes
UPDATE QWS.Organisations SET oLoginCode = 'QWSSYS', Modified = GETDATE(), ModifiedBy = 'System'
WHERE  oName = 'System' AND ISNULL(oLoginCode, '') <> 'QWSSYS';
IF OBJECT_ID('QWS.CK_Organisations_LoginCode') IS NULL
    ALTER TABLE QWS.Organisations WITH CHECK ADD CONSTRAINT CK_Organisations_LoginCode CHECK (oLoginCode LIKE 'QWS%');
GO

---------------------------------------------------------------------------------------------- 6. the platform organisation
IF QWS.GETOrganisationID('GETID', '/QWS_Admin') IS NULL
    EXEC QWS.Organisations_Manage 'ADD', @inName = 'QWS_Admin', @inType = 'Admin', @inSchema = 'QWS', @inCode = 'QWSADMIN',
         @inNotes = 'The QwikWins platform: holds the super admins, runs the Store and approves what Wayfinders publish.';
GO

---------------------------------------------------------------------------------------------- 7. super admin
IF NOT EXISTS (SELECT 1 FROM QWS.Users WHERE uEmailAddress = 'rab@rtisan.co.uk')
    EXEC QWS.Users_Manage 'ADD', @inOrg = '/QWS_Admin', @inFirstName = 'Rab', @inLastName = 'Bassi',
         @inEmail = 'rab@rtisan.co.uk', @inJobTitle = 'Director', @inRole = 'PortalAdmin';
IF NOT EXISTS (SELECT 1 FROM QWS.Logins l JOIN QWS.Users u ON u.UsersID = l.UsersID WHERE u.uEmailAddress = 'rab@rtisan.co.uk')
    EXEC QWS.Logins_Manage 'CREATE', @inOrg = 'QWSADMIN', @inUser = 'rab@rtisan.co.uk';
GO

UPDATE QWS.Organisations SET oLogoPath = '/images/qwikwins-logo.webp', Modified = GETDATE(), ModifiedBy = 'System'
WHERE  oLoginCode = 'QWSADMIN' AND ISNULL(oLogoPath, '') = '';
GO
