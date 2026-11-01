/*  AthenaCE - application security, driven by settings in tables (no database roles, policies or extra accounts).

    HOW THE PORTAL USES IT
      Connection string: Application Name=AthenaCE Portal   (keyword Security / PortalAppName)
        Any connection with that name is a portal connection: every guarded procedure checks the session and
        ACE.Security_Permissions. Scripts, SSMS and the rebuild connect under other names and keep full access.
      Sign-in:
        1. EXEC ACE.Logins_Manage 'GETCREDENTIAL', @inOrg = 'OURC', @inLoginAccount = 'amorgan'   -> hash; portal verifies
           (no password yet -> EXEC ACE.Session_BeginSetup 'OURC', 'amorgan' for the invited-user flow)
        2. EXEC ACE.Session_Login 'OURC', 'amorgan', @inPasswordOk = 1|0, @inClientInfo = '<ip / browser>'
           -> SessionToken + Stage (ChangePassword / TwoFactor / Active). Keep the token in a secure cookie.
        3. Stage TwoFactor:      ACE.Session_Start2FA @token -> email + code to send;  ACE.Session_Verify2FA @token, @code
           Stage ChangePassword: ACE.Session_ChangePassword @token, @newHash
           Each returns the next stage; the session is usable only when Stage = Active.
      Every request: EXEC ACE.Session_Resume @token   - checks the token, timeouts and stage, and loads the session
                     (user, role, active organisation, access level) into SESSION_CONTEXT for that request.
      Partner staff: ACE.Session_ListOrganisations @token;  ACE.Session_SwitchOrganisation @token, 'OURC'
      Sign out:      ACE.Session_End @token
      Read data only through the ACE.Portal_* views (filtered to the session's organisation) and the procedures.

    SETTINGS
      Keywords /System, category Security: SessionIdleMinutes (30), SessionMaxHours (12), PortalAppName (AthenaCE Portal)
      ACE.Security_Permissions (ProcName, Command, Requirement) - '*' = any other command of that procedure:
        Public      no session needed (sign-in steps)
        Any         any active session, inside the active organisation
        Write       as Any, but not with Read-only partner access
        OrgAdmin    Org Admin of the active organisation, a Full partner, or a Portal Admin
        PortalAdmin Portal Admin only
        Deny        never from the portal
      Organisation settings (script 17): oPasswordExpiryDays, oTwoFactorDays, oForce2FA

    WHAT IS ENFORCED FOR PORTAL CONNECTIONS
      - each guarded procedure checks Security_Permissions, and that the object it acts on belongs to the session's
        active organisation (a partner grant's partner or client for Partner_Access_Manage)
      - who did it comes from the session: @inBy, Workbooks_Answer_Manage @inAnsweredBy, Partner_Access_Manage @inGrantedBy
      - sessions reach Active only after password, any required password change and any required 2FA
      - Portal Admins may switch into any organisation (Full); others only their own or a partner grant
    Sessions are stored as a hash of the token; ACE.Sessions has no MasterTrigger (it is updated on every request).
    Session events (start, 2FA, password change, switch, sign-out, timeout) go to ACE.Logins_AuditTrail.
    Safe to re-run: guarded procedures are re-checked and the guard is added if missing (rebuild recreates them).
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- settings
DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @SysOrg, @Active, 'ACE.Sessions', 'Security', k.kName, k.kDescription, k.kOrder, k.kValue, GETDATE(), 'System'
FROM   (VALUES ('SessionIdleMinutes', 'Minutes of inactivity before a session ends', 1, 30),
               ('SessionMaxHours',    'Hours before a session ends regardless',      2, 12),
               ('PortalAppName',      'AthenaCE Portal',                             3, NULL)) k (kName, kDescription, kOrder, kValue)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'Security' AND x.kName = k.kName);
GO

IF OBJECT_ID('ACE.Security_Permissions') IS NULL
CREATE TABLE ACE.Security_Permissions (
    ProcName        sysname       NOT NULL,
    Command         varchar(30)   NOT NULL,
    Requirement     varchar(20)   NOT NULL CONSTRAINT CK_Security_Permissions_Req CHECK (Requirement IN ('Public','Any','Write','OrgAdmin','PortalAdmin','Deny')),
    Notes           varchar(200)  NULL,
    Modified        datetime      NULL,
    ModifiedBy      varchar(20)   NULL,
    CONSTRAINT PK_Security_Permissions PRIMARY KEY CLUSTERED (ProcName, Command)
);
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES
    ('Playbooks_Library_Catalog_Manage', 'REFRESH',            'PortalAdmin', 'rebuild the library catalogue'),
    ('Playbooks_Library_Catalog_Manage', 'CopyL2C',            'OrgAdmin',    'copy a library playbook into the organisation'),
    ('Playbooks_Library_Catalog_Manage', 'CopyC2W',            'OrgAdmin',    'create a workbook'),
    ('Playbooks_Library_Catalog_Manage', 'SETTITLE',           'OrgAdmin',    NULL),
    ('Playbooks_Library_Catalog_Manage', 'ListSections',       'Any',         NULL),
    ('Playbooks_Library_Catalog_Manage', 'ListCategories',     'Any',         NULL),
    ('Workbooks_Answer_Manage',          '*',                  'Write',       'answer or clear a workbook question'),
    ('Groups_Manage',                    '*',                  'OrgAdmin',    NULL),
    ('Users_Manage',                     '*',                  'OrgAdmin',    NULL),
    ('Organisations_Manage',             '*',                  'PortalAdmin', 'set up and change organisations'),
    ('Collection_Manage',                'LISTBASES',          'Any',         NULL),
    ('Collection_Manage',                '*',                  'OrgAdmin',    'inclusion justifications'),
    ('Partner_Access_Manage',            '*',                  'OrgAdmin',    'partner or client Org Admin'),
    ('Logins_Manage',                    'GETCREDENTIAL',      'Public',      'sign-in step 1'),
    ('Logins_Manage',                    'LOGINRESULT',        'Deny',        'use Session_Login'),
    ('Logins_Manage',                    'START2FA',           'Deny',        'use Session_Start2FA'),
    ('Logins_Manage',                    'VERIFY2FA',          'Deny',        'use Session_Verify2FA'),
    ('Logins_Manage',                    '*',                  'OrgAdmin',    'create logins, resets, unlocks, settings')
) AS s (ProcName, Command, Requirement, Notes)
ON  t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
                      VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- sessions
IF OBJECT_ID('ACE.Sessions') IS NULL
CREATE TABLE ACE.Sessions (
    ID                      bigint IDENTITY(1,1) NOT NULL,
    SessionsID              nvarchar(20)  NULL,
    OrganisationsID         nvarchar(20)  NOT NULL,     -- the user's own organisation
    UsersID                 nvarchar(20)  NOT NULL,
    LoginsID                nvarchar(20)  NOT NULL,
    TokenHash               varbinary(32) NOT NULL,     -- SHA2_256 of the token; the token itself is never stored
    sStage                  varchar(20)   NOT NULL,     -- ChangePassword / TwoFactor / Active / Ended
    s2FADone                bit           NOT NULL CONSTRAINT DF_Sessions_2FADone DEFAULT 0,
    ActiveOrganisationsID   nvarchar(20)  NOT NULL,
    AccessLevel             varchar(10)   NOT NULL,     -- Own / Full / ReadOnly
    sStarted                datetime      NOT NULL,
    sLastSeen               datetime      NOT NULL,
    sExpires                datetime      NOT NULL,     -- absolute limit
    sEnded                  datetime      NULL,
    sEndReason              varchar(30)   NULL,
    sClientInfo             varchar(200)  NULL,
    CONSTRAINT PK_Sessions PRIMARY KEY CLUSTERED (ID)
);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('ACE.Sessions') AND name = 'UX_Sessions_TokenHash')
    CREATE UNIQUE INDEX UX_Sessions_TokenHash ON ACE.Sessions (TokenHash);
GO

---------------------------------------------------------------------------------------------- helper functions
CREATE OR ALTER FUNCTION ACE.Session_IsPortal()
RETURNS bit
AS
--[Purpose : 1 when the caller is the portal: Session_Resume has run on this connection, or the connection's
--[           Application Name matches the Security / PortalAppName setting
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    IF CAST(SESSION_CONTEXT(N'ACE.Portal') AS int) = 1 RETURN 1;
    IF EXISTS (SELECT 1 FROM ACE.Keywords
               WHERE OrganisationsID = ACE.GETOrganisationID('GETID', '/System') AND kCategoryName = 'Security'
               AND kName = 'PortalAppName' AND kDescription = APP_NAME()) RETURN 1;
    RETURN 0;
END
GO

CREATE OR ALTER FUNCTION ACE.Session_UsersID() RETURNS nvarchar(20)
AS BEGIN RETURN CAST(SESSION_CONTEXT(N'ACE.UsersID') AS nvarchar(20)); END
GO
CREATE OR ALTER FUNCTION ACE.Session_UserID() RETURNS nvarchar(60)
AS BEGIN RETURN CAST(SESSION_CONTEXT(N'ACE.UserID') AS nvarchar(60)); END
GO

CREATE OR ALTER FUNCTION ACE.Session_OrgOf (@inKind varchar(20), @inValue varchar(100))
RETURNS nvarchar(20)
AS
--[Purpose : the organisation an object belongs to (Org = code / ID / '/Name', Collection, Workbook, Assignment, Login)
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    IF @inValue IS NULL RETURN NULL;
    RETURN CASE @inKind
        WHEN 'Org'        THEN ACE.GETOrganisationID('GETID', @inValue)
        WHEN 'Collection' THEN (SELECT OrganisationsID FROM ACE.Playbooks_Collection   WHERE Playbooks_CollectionID  = @inValue)
        WHEN 'Workbook'   THEN (SELECT OrganisationsID FROM ACE.Workbooks              WHERE WorkbooksID             = @inValue)
        WHEN 'Assignment' THEN (SELECT OrganisationsID FROM ACE.Workbooks_Assignments  WHERE Workbooks_AssignmentsID = @inValue)
        WHEN 'Login'      THEN (SELECT OrganisationsID FROM ACE.Logins                 WHERE LoginsID                = @inValue)
    END;
END
GO

CREATE OR ALTER FUNCTION ACE.Session_Check (@inProc sysname, @inCmd varchar(30), @inTarget nvarchar(20), @inTarget2 nvarchar(20))
RETURNS varchar(400)
AS
--[Purpose : NULL when the portal session may run this command on this organisation's data, else the reason it may not.
--[           Always NULL for non-portal callers (scripts, SSMS, the rebuild).
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    IF ACE.Session_IsPortal() = 0 RETURN NULL;

    DECLARE @Req varchar(20);
    SELECT  TOP 1 @Req = Requirement FROM ACE.Security_Permissions
    WHERE   ProcName = @inProc AND Command IN (@inCmd, '*')
    ORDER   BY CASE WHEN Command = @inCmd THEN 0 ELSE 1 END;
    SET @Req = ISNULL(@Req, 'Deny');

    IF @Req = 'Public' RETURN NULL;
    IF @Req = 'Deny'   RETURN CONCAT(@inProc, ' ', @inCmd, ' is not available from the portal.');

    DECLARE @Org   nvarchar(20) = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20)),
            @Level varchar(10)  = CAST(SESSION_CONTEXT(N'ACE.Level') AS varchar(10)),
            @Role  varchar(50)  = CAST(SESSION_CONTEXT(N'ACE.Role')  AS varchar(50));

    IF @Org IS NULL RETURN 'Please sign in.';
    IF @Req = 'PortalAdmin' RETURN CASE WHEN @Role = 'PortalAdmin' THEN NULL ELSE 'Only a Portal Admin can do this.' END;
    IF (@inTarget IS NOT NULL OR @inTarget2 IS NOT NULL) AND @Org NOT IN (ISNULL(@inTarget, ''), ISNULL(@inTarget2, ''))
        RETURN 'That belongs to another organisation.';
    IF @Req = 'Any' RETURN NULL;
    IF @Level = 'ReadOnly' RETURN 'Your access to this organisation is read-only.';
    IF @Req = 'Write' RETURN NULL;
    IF @Level = 'Full' OR @Role IN ('OrgAdmin', 'PortalAdmin') RETURN NULL;
    RETURN 'Only an Org Admin can do this.';
END
GO

---------------------------------------------------------------------------------------------- session procedures
-- internal: the next stage for a session (invited users prove their email before setting a password)
CREATE OR ALTER FUNCTION ACE.Session_NextStage (@inLoginsID nvarchar(20), @in2FADone bit)
RETURNS varchar(20)
AS
BEGIN
    DECLARE @HasPwd bit, @PwdExpired bit, @Need2FA bit;
    SELECT @HasPwd = HasPassword, @PwdExpired = PasswordExpired, @Need2FA = TwoFactorRequired
    FROM   ACE.Logins_View WHERE LoginsID = @inLoginsID;
    IF @Need2FA = 1 AND @in2FADone = 1 SET @Need2FA = 0;
    RETURN CASE WHEN @HasPwd = 0 AND @Need2FA = 1 THEN 'TwoFactor'
                WHEN @PwdExpired = 1               THEN 'ChangePassword'
                WHEN @Need2FA = 1                  THEN 'TwoFactor'
                ELSE 'Active' END;
END
GO

CREATE OR ALTER PROCEDURE ACE.Session_Login (
        @inOrg          varchar(81),            -- company code (e.g. OURC)
        @inLoginAccount nvarchar(60),           -- user ID
        @inPasswordOk   bit,                    -- the portal's password check result
        @inClientInfo   varchar(200) = null     -- IP address / browser, kept with the session
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @UserID nvarchar(20), @OrgID nvarchar(20), @Now datetime = getdate(),
        @Token varchar(64), @Stage varchar(20), @MaxHours int

exec sp_set_session_context N'ACE.Portal', 1

select  @LoginsID = l.LoginsID, @Account = l.LoginAccount, @UserID = l.UsersID, @OrgID = l.OrganisationsID
from    ACE.Logins l
where   l.OrganisationsID = ACE.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
if @LoginsID is null BEGIN raiserror('Sign-in failed.', 16, 1); return 1; END

if exists (select 1 from ACE.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Login', @Account, 'LoginRefused', 'Logins', @LoginsID, @inClientInfo)
    raiserror('This account is locked or inactive.', 16, 1); return 1;
END

if exists (select 1 from ACE.Logins where LoginsID = @LoginsID and LoginPwdHash is null) BEGIN
    raiserror('This account has no password yet - use account set-up (Session_BeginSetup).', 16, 1); return 1;
END

if isnull(@inPasswordOk, 0) = 0 BEGIN
    update  ACE.Logins
    set     LoginFailedAttempts = LoginFailedAttempts + 1,
            LoginLockedUntil    = case when LoginFailedAttempts + 1 >= 5 then dateadd(minute, 15, @Now) else LoginLockedUntil end
    where   LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select  @Now, 'Session_Login', @Account, case when LoginLockedUntil > @Now then 'LoginFailedLocked' else 'LoginFailed' end,
            'Logins', @LoginsID, concat(LoginFailedAttempts, ' failed attempt(s); ', @inClientInfo)
    from    ACE.Logins where LoginsID = @LoginsID
    raiserror('Sign-in failed.', 16, 1); return 1;
END

update ACE.Logins set LastLogin = @Now, LoginFailedAttempts = 0, LoginLockedUntil = null where LoginsID = @LoginsID

select  @MaxHours = isnull(cast(kSelectedValue as int), 12) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionMaxHours'
set @Token = convert(varchar(64), crypt_gen_random(32), 2)
set @Stage = ACE.Session_NextStage(@LoginsID, 0)

insert into ACE.Sessions (OrganisationsID, UsersID, LoginsID, TokenHash, sStage, ActiveOrganisationsID, AccessLevel,
                          sStarted, sLastSeen, sExpires, sClientInfo)
values (@OrgID, @UserID, @LoginsID, hashbytes('SHA2_256', @Token), @Stage, @OrgID, 'Own',
        @Now, @Now, dateadd(hour, isnull(@MaxHours, 12), @Now), @inClientInfo)
update ACE.Sessions set SessionsID = concat('S', ID) where SessionsID is null and TokenHash = hashbytes('SHA2_256', @Token)

insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_Login', @Account, 'LoginSuccess', 'Logins', @LoginsID, concat('Next: ', @Stage, '; ', @inClientInfo))

select SessionToken = @Token, Stage = @Stage, v.UserName, v.Organisation, v.Role, TwoFactorEmail = v.Email,
       ExpiresAt = dateadd(hour, isnull(@MaxHours, 12), @Now)
from   ACE.Logins_View v where v.LoginsID = @LoginsID
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_BeginSetup (
        @inOrg          varchar(81),
        @inLoginAccount nvarchar(60),
        @inClientInfo   varchar(200) = null
)
as
--[Purpose : first sign-in for an invited login (no password yet): prove the email with 2FA, then set a password
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @UserID nvarchar(20), @OrgID nvarchar(20), @Now datetime = getdate(),
        @Token varchar(64), @MaxHours int

exec sp_set_session_context N'ACE.Portal', 1

select  @LoginsID = l.LoginsID, @Account = l.LoginAccount, @UserID = l.UsersID, @OrgID = l.OrganisationsID
from    ACE.Logins l
where   l.OrganisationsID = ACE.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
        and l.LoginPwdHash is null
if @LoginsID is null BEGIN raiserror('Account set-up is not available for this user ID.', 16, 1); return 1; END
if exists (select 1 from ACE.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
    raiserror('This account is locked or inactive.', 16, 1); return 1;
END

select  @MaxHours = isnull(cast(kSelectedValue as int), 12) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionMaxHours'
set @Token = convert(varchar(64), crypt_gen_random(32), 2)

insert into ACE.Sessions (OrganisationsID, UsersID, LoginsID, TokenHash, sStage, ActiveOrganisationsID, AccessLevel,
                          sStarted, sLastSeen, sExpires, sClientInfo)
values (@OrgID, @UserID, @LoginsID, hashbytes('SHA2_256', @Token), 'TwoFactor', @OrgID, 'Own',
        @Now, @Now, dateadd(hour, isnull(@MaxHours, 12), @Now), @inClientInfo)
update ACE.Sessions set SessionsID = concat('S', ID) where SessionsID is null and TokenHash = hashbytes('SHA2_256', @Token)

insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_BeginSetup', @Account, 'SetupStarted', 'Logins', @LoginsID, @inClientInfo)

select SessionToken = @Token, Stage = 'TwoFactor', v.UserName, v.Organisation, TwoFactorEmail = v.Email
from   ACE.Logins_View v where v.LoginsID = @LoginsID
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_Start2FA (@inToken varchar(64))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @Code varchar(6), @Expires datetime, @Now datetime = getdate()

exec sp_set_session_context N'ACE.Portal', 1

select  @LoginsID = s.LoginsID from ACE.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'TwoFactor' and s.sEnded is null and s.sExpires > @Now
if @LoginsID is null BEGIN raiserror('No sign-in waiting for a code - please sign in again.', 16, 1); return 1; END
select @Account = LoginAccount from ACE.Logins where LoginsID = @LoginsID

set @Code    = right('000000' + cast(abs(cast(crypt_gen_random(4) as int)) % 1000000 as varchar(10)), 6)
set @Expires = dateadd(minute, 10, @Now)
update  ACE.Logins
set     Login2FACodeHash = hashbytes('SHA2_256', @LoginsID + ':' + @Code), Login2FACodeExpires = @Expires, Login2FAAttempts = 0
where   LoginsID = @LoginsID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
select  @Now, 'Session_Start2FA', @Account, '2FASent', 'Logins', @LoginsID, Email from ACE.Logins_View where LoginsID = @LoginsID

select Email, Code = @Code, ExpiresAt = @Expires from ACE.Logins_View where LoginsID = @LoginsID
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_Verify2FA (@inToken varchar(64), @inCode varchar(10))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @LoginsID nvarchar(20), @Account nvarchar(60), @Hash varbinary(32), @Expires datetime,
        @Attempts int, @Stage varchar(20), @Now datetime = getdate()

exec sp_set_session_context N'ACE.Portal', 1

select  @SessionID = s.ID, @LoginsID = s.LoginsID from ACE.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'TwoFactor' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('No sign-in waiting for a code - please sign in again.', 16, 1); return 1; END
select @Account = LoginAccount, @Hash = Login2FACodeHash, @Expires = Login2FACodeExpires, @Attempts = Login2FAAttempts
from   ACE.Logins where LoginsID = @LoginsID

if @Hash is null or @Expires <= @Now or isnull(@Attempts, 0) >= 5 BEGIN
    update ACE.Logins set Login2FACodeHash = null, Login2FACodeExpires = null where LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Verify2FA', @Account, '2FAFailed', 'Logins', @LoginsID, 'No valid code (expired, used or too many tries)')
    raiserror('The code has expired or been used - request a new one.', 16, 1); return 1;
END
if hashbytes('SHA2_256', @LoginsID + ':' + trim(@inCode)) <> @Hash BEGIN
    update ACE.Logins set Login2FAAttempts = isnull(Login2FAAttempts, 0) + 1 where LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Verify2FA', @Account, '2FAFailed', 'Logins', @LoginsID, 'Wrong code')
    raiserror('That code is not correct.', 16, 1); return 1;
END

update ACE.Logins set LoginLast2FA = @Now, Login2FACodeHash = null, Login2FACodeExpires = null, Login2FAAttempts = null where LoginsID = @LoginsID
set @Stage = ACE.Session_NextStage(@LoginsID, 1)
update ACE.Sessions set s2FADone = 1, sStage = @Stage, sLastSeen = @Now where ID = @SessionID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_Verify2FA', @Account, '2FAVerified', 'Logins', @LoginsID, concat('Next: ', @Stage))

select Stage = @Stage
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_ChangePassword (@inToken varchar(64), @inNewPwdHash varchar(255))
as
--[Purpose : the signed-in user sets a new password (required step, or self-service once Active).
--[          For self-service the portal should check the current password first (GETCREDENTIAL).
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @LoginsID nvarchar(20), @Account nvarchar(60), @Done bit, @Stage varchar(20), @Now datetime = getdate()

exec sp_set_session_context N'ACE.Portal', 1

select  @SessionID = s.ID, @LoginsID = s.LoginsID, @Done = s.s2FADone from ACE.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage in ('ChangePassword', 'Active') and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
if isnull(@inNewPwdHash, '') = '' BEGIN raiserror('A new password hash is required.', 16, 1); return 1; END
select @Account = LoginAccount from ACE.Logins where LoginsID = @LoginsID

update  ACE.Logins
set     LoginPwdHash = @inNewPwdHash, LoginPwdChanged = @Now, LoginMustChangePwd = 0, Modified = @Now, ModifiedBy = left(@Account, 20)
where   LoginsID = @LoginsID
set @Stage = case when (select sStage from ACE.Sessions where ID = @SessionID) = 'Active' then 'Active'
                  else ACE.Session_NextStage(@LoginsID, @Done) end
update ACE.Sessions set sStage = @Stage, sLastSeen = @Now where ID = @SessionID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_ChangePassword', @Account, 'PasswordChanged', 'Logins', @LoginsID, concat('Next: ', @Stage))

select Stage = @Stage
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_Resume (@inToken varchar(64) = null)
as
--[Purpose : call at the start of every portal request. Marks the connection as the portal and, for a valid Active
--[          session, loads the user, role, active organisation and access level into SESSION_CONTEXT.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @UsersID nvarchar(20), @OrgID nvarchar(20), @Level varchar(10), @LastSeen datetime,
        @Expires datetime, @Stage varchar(20), @Idle int, @Now datetime = getdate()

exec sp_set_session_context N'ACE.Portal',  1
exec sp_set_session_context N'ACE.UsersID', null
exec sp_set_session_context N'ACE.UserID',  null
exec sp_set_session_context N'ACE.OrgID',   null
exec sp_set_session_context N'ACE.OrgName', null
exec sp_set_session_context N'ACE.Level',   null
exec sp_set_session_context N'ACE.Role',    null

if @inToken is null return 0

select  @SessionID = ID, @UsersID = UsersID, @OrgID = ActiveOrganisationsID, @Level = AccessLevel,
        @LastSeen = sLastSeen, @Expires = sExpires, @Stage = sStage
from    ACE.Sessions
where   TokenHash = hashbytes('SHA2_256', @inToken) and sEnded is null
if @SessionID is null return 0

select  @Idle = isnull(cast(kSelectedValue as int), 30) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionIdleMinutes'

if @Expires <= @Now or dateadd(minute, isnull(@Idle, 30), @LastSeen) <= @Now BEGIN
    update ACE.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'Timed out' where ID = @SessionID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
    select @Now, 'Session_Resume', l.LoginAccount, 'SessionTimedOut', 'Sessions', s.SessionsID
    from   ACE.Sessions s join ACE.Logins l on l.LoginsID = s.LoginsID where s.ID = @SessionID
    return 0
END
if @Stage <> 'Active' return 0

-- the user must still be active, and a partner grant must still be valid
if not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.StatusID where u.UsersID = @UsersID and k.kName = 'Active') BEGIN
    update ACE.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'User inactive' where ID = @SessionID
    return 0
END
if @Level in ('Full', 'ReadOnly') and not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.uRoleID
                                                  where u.UsersID = @UsersID and k.kName = 'PortalAdmin') BEGIN
    set @Level = ACE.GetAccessLevel(@UsersID, @OrgID)
    if @Level is null BEGIN
        update ACE.Sessions set ActiveOrganisationsID = OrganisationsID, AccessLevel = 'Own' where ID = @SessionID
        select @OrgID = OrganisationsID, @Level = 'Own' from ACE.Sessions where ID = @SessionID
    END
    else if @Level <> (select AccessLevel from ACE.Sessions where ID = @SessionID)
        update ACE.Sessions set AccessLevel = @Level where ID = @SessionID
END

if datediff(second, @LastSeen, @Now) >= 60 update ACE.Sessions set sLastSeen = @Now where ID = @SessionID

declare @UserID nvarchar(60), @Role varchar(50), @OrgName varchar(80)
select  @UserID = u.uLoginAccount, @Role = k.kName from ACE.Users u left join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID
select  @OrgName = oName from ACE.Organisations where OrganisationsID = @OrgID

exec sp_set_session_context N'ACE.UsersID', @UsersID
exec sp_set_session_context N'ACE.UserID',  @UserID
exec sp_set_session_context N'ACE.OrgID',   @OrgID
exec sp_set_session_context N'ACE.OrgName', @OrgName
exec sp_set_session_context N'ACE.Level',   @Level
exec sp_set_session_context N'ACE.Role',    @Role

select  UsersID = @UsersID, UserID = @UserID, Role = @Role, OrganisationsID = @OrgID, Organisation = @OrgName,
        AccessLevel = @Level, SessionExpires = @Expires
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_ListOrganisations (@inToken varchar(64))
as
--[Purpose : the organisations the signed-in user can work in (own + partner grants; every organisation for a Portal Admin)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @UsersID nvarchar(20), @Role varchar(50), @Now datetime = getdate()
exec sp_set_session_context N'ACE.Portal', 1
select  @UsersID = s.UsersID from ACE.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @UsersID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
select @Role = k.kName from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

if @Role = 'PortalAdmin'
    select  o.OrganisationsID, Organisation = o.oName, LoginCode = o.oLoginCode,
            AccessLevel = case when o.OrganisationsID = u.OrganisationsID then 'Own' else 'Full' end,
            Via = case when o.OrganisationsID = u.OrganisationsID then 'Own organisation' else 'Portal Admin' end
    from    ACE.Organisations o cross join ACE.Users u
    where   u.UsersID = @UsersID and o.oName <> 'System'
    order by case when o.OrganisationsID = u.OrganisationsID then 0 else 1 end, o.oName
else
    select  OrganisationsID, Organisation, LoginCode, AccessLevel, Via
    from    ACE.User_Access_View where UsersID = @UsersID
    order by case Via when 'Own organisation' then 0 else 1 end, Organisation
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_SwitchOrganisation (@inToken varchar(64), @inOrg varchar(81))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @UsersID nvarchar(20), @HomeOrg nvarchar(20), @OrgID nvarchar(20), @Level varchar(10),
        @Role varchar(50), @Account nvarchar(60), @Now datetime = getdate()
exec sp_set_session_context N'ACE.Portal', 1
select  @SessionID = s.ID, @UsersID = s.UsersID, @HomeOrg = s.OrganisationsID from ACE.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END

set @OrgID = ACE.GETOrganisationID('GETID', @inOrg)
if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
select @Role = k.kName, @Account = u.uLoginAccount from ACE.Users u left join ACE.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

set @Level = case when @OrgID = @HomeOrg then 'Own'
                  when @Role = 'PortalAdmin' then 'Full'
                  else ACE.GetAccessLevel(@UsersID, @OrgID) end
if @Level is null BEGIN raiserror('You do not have access to %s.', 16, 1, @inOrg); return 1; END

update ACE.Sessions set ActiveOrganisationsID = @OrgID, AccessLevel = @Level, sLastSeen = @Now where ID = @SessionID
insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_SwitchOrganisation', @Account, 'SwitchOrganisation', 'Sessions', concat('S', @SessionID),
        concat(ACE.GETOrganisationID('GETNAME', @OrgID), ' (', @Level, ')'))

exec ACE.Session_Resume @inToken
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Session_End (@inToken varchar(64))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Now datetime = getdate()
select @SessionID = ID from ACE.Sessions where TokenHash = hashbytes('SHA2_256', @inToken) and sEnded is null
if @SessionID is not null BEGIN
    update ACE.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'Signed out' where ID = @SessionID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
    select @Now, 'Session_End', l.LoginAccount, 'SignedOut', 'Sessions', s.SessionsID
    from   ACE.Sessions s join ACE.Logins l on l.LoginsID = s.LoginsID where s.ID = @SessionID
END
exec ACE.Session_Resume null
return 0
GO

CREATE OR ALTER VIEW ACE.Sessions_View
as
select      s.SessionsID,
            Organisation        =   o.oName,
            UserID              =   l.LoginAccount,
            UserName            =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            Stage               =   s.sStage,
            WorkingIn           =   ao.oName,
            s.AccessLevel,
            Started             =   s.sStarted,
            LastSeen            =   s.sLastSeen,
            Expires             =   s.sExpires,
            Ended               =   s.sEnded,
            EndReason           =   s.sEndReason,
            ClientInfo          =   s.sClientInfo
from        ACE.Sessions        s
join        ACE.Organisations   o   on  o.OrganisationsID  = s.OrganisationsID
join        ACE.Organisations   ao  on  ao.OrganisationsID = s.ActiveOrganisationsID
join        ACE.Logins          l   on  l.LoginsID = s.LoginsID
join        ACE.Users           u   on  u.UsersID = s.UsersID
GO

---------------------------------------------------------------------------------------------- portal views (filtered to the session)
DECLARE @V TABLE (BaseView sysname, Filter nvarchar(400));
INSERT INTO @V VALUES
    ('Users_View',                   N'OrganisationsID = CAST(SESSION_CONTEXT(N''ACE.OrgID'') AS nvarchar(20))'),
    ('Groups_Members_View',          N'OrganisationsID = CAST(SESSION_CONTEXT(N''ACE.OrgID'') AS nvarchar(20))'),
    ('Organisations_View',           N'OrganisationsID = CAST(SESSION_CONTEXT(N''ACE.OrgID'') AS nvarchar(20))'),
    ('Logins_View',                  N'OrganisationsID = CAST(SESSION_CONTEXT(N''ACE.OrgID'') AS nvarchar(20))'),
    ('Workbooks_Answers_View',       N'Organisation = CAST(SESSION_CONTEXT(N''ACE.OrgName'') AS varchar(80))'),
    ('Workbooks_Section_Score_View', N'Organisation = CAST(SESSION_CONTEXT(N''ACE.OrgName'') AS varchar(80))'),
    ('Workbooks_SoA_View',           N'Organisation = CAST(SESSION_CONTEXT(N''ACE.OrgName'') AS varchar(80))'),
    ('Workbooks_SoA_Summary_View',   N'Organisation = CAST(SESSION_CONTEXT(N''ACE.OrgName'') AS varchar(80))'),
    ('Workbooks_User_Tasks_View',    N'Organisation = CAST(SESSION_CONTEXT(N''ACE.OrgName'') AS varchar(80))'),
    ('Partner_Access_View',          N'CAST(SESSION_CONTEXT(N''ACE.OrgID'') AS nvarchar(20)) IN (OrganisationsID, ClientOrganisationsID)'),
    ('User_Access_View',             N'UsersID = CAST(SESSION_CONTEXT(N''ACE.UsersID'') AS nvarchar(20))'),
    ('Playbooks_Library_Catalog',    N'SESSION_CONTEXT(N''ACE.OrgID'') IS NOT NULL');

DECLARE @b sysname, @f nvarchar(400), @sql nvarchar(max), @name sysname;
DECLARE v CURSOR LOCAL FAST_FORWARD FOR SELECT BaseView, Filter FROM @V;
OPEN v; FETCH NEXT FROM v INTO @b, @f;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @name = 'Portal_' + REPLACE(@b, '_View', '');
    SET @sql = N'CREATE OR ALTER VIEW ACE.' + QUOTENAME(@name) + N' AS SELECT * FROM ACE.' + QUOTENAME(@b) + N' WHERE ' + @f + N';';
    EXEC sp_executesql @sql;
    FETCH NEXT FROM v INTO @b, @f;
END
CLOSE v; DEALLOCATE v;
GO

---------------------------------------------------------------------------------------------- guard every management procedure
-- Inserted before the first "set nocount on" of each procedure. Re-applied by the rebuild after the procedures are recreated.
DECLARE @Guards TABLE (ProcName sysname, Guard nvarchar(max));
INSERT INTO @Guards VALUES
('Playbooks_Library_Catalog_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Playbooks_Library_Catalog_Manage'', @inCmd,
        case when @inCmd = ''CopyL2C'' then ACE.Session_OrgOf(''Org'', @inParm2)
             when @inCmd in (''CopyC2W'', ''SETTITLE'', ''ListSections'', ''ListCategories'') then ACE.Session_OrgOf(''Collection'', @inParm1) end, null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
'),
('Workbooks_Answer_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Workbooks_Answer_Manage'', @inCmd,
        coalesce(ACE.Session_OrgOf(''Assignment'', @inAssignmentID), ACE.Session_OrgOf(''Workbook'', @inWorkbookID)), null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inAnsweredBy = ACE.Session_UserID()
'),
('Groups_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Groups_Manage'', @inCmd,
        coalesce(ACE.Session_OrgOf(''Org'', @inOrg), ACE.Session_OrgOf(''Collection'', @inCollectionID), ACE.Session_OrgOf(''Workbook'', @inWorkbookID)), null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)
'),
('Users_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Users_Manage'', @inCmd, ACE.Session_OrgOf(''Org'', @inOrg), null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)
'),
('Organisations_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Organisations_Manage'', @inCmd, null, null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)
'),
('Logins_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Logins_Manage'', @inCmd,
        coalesce(ACE.Session_OrgOf(''Org'', @inOrg), ACE.Session_OrgOf(''Login'', @inLoginsID)), null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 and ACE.Session_UserID() is not null set @inBy = left(ACE.Session_UserID(), 20)
'),
('Collection_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Collection_Manage'', @inCmd, ACE.Session_OrgOf(''Collection'', @inCollectionID), null)
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)
'),
('Partner_Access_Manage', N'
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check(''Partner_Access_Manage'', @inCmd, ACE.Session_OrgOf(''Org'', @inOrg), ACE.Session_OrgOf(''Org'', @inClient))
if @SecError is not null BEGIN raiserror(''%s'', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 select @inGrantedBy = ACE.Session_UsersID(), @inBy = left(ACE.Session_UserID(), 20)
');

DECLARE @p sysname, @g nvarchar(max), @def nvarchar(max), @pos int, @hdr int, @done int = 0;
DECLARE gp CURSOR LOCAL FAST_FORWARD FOR SELECT ProcName, Guard FROM @Guards;
OPEN gp; FETCH NEXT FROM gp INTO @p, @g;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @def = OBJECT_DEFINITION(OBJECT_ID('ACE.' + @p));
    IF @def IS NULL RAISERROR('Procedure ACE.%s not found.', 16, 1, @p);
    IF @def NOT LIKE '%---- security check (ACE.Security_Permissions%' BEGIN
        SET @pos = CHARINDEX('set nocount on', @def);
        IF @pos = 0 RAISERROR('No "set nocount on" in ACE.%s - cannot add the security check.', 16, 1, @p);
        SET @def = STUFF(@def, @pos, 0, @g + CHAR(13) + CHAR(10));
        SET @hdr = PATINDEX('%create%procedure%', @def);                       -- the CREATE ... PROCEDURE header
        SET @pos = CHARINDEX('procedure', @def, @hdr);
        SET @def = LEFT(@def, @hdr - 1) + N'CREATE OR ALTER PROCEDURE' + SUBSTRING(@def, @pos + 9, LEN(@def));
        EXEC sp_executesql @def;
        SET @done += 1;
    END
    FETCH NEXT FROM gp INTO @p, @g;
END
CLOSE gp; DEALLOCATE gp;
PRINT CONCAT('Security check added to ', @done, ' procedure(s).');
GO


