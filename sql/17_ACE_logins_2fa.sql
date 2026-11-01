/*  AthenaCE - sign-in: user IDs separate from email, password expiry, email 2FA, access tracking.

    Sign-in is COMPANY + USER ID + PASSWORD. The user ID (Logins.LoginAccount) is chosen once and stays the same
    when someone changes email provider; the email address is only where 2FA codes are sent.

    Passwords: the portal hashes them (bcrypt / Argon2) and the database stores only that hash (LoginPwdHash).
    The portal fetches the hash with GETCREDENTIAL, verifies the password itself, then reports the result with
    LOGINRESULT. Logins.LoginPwd (plain text) is no longer used and is now NULLable.

    Organisation settings (Organisations, mirrored in Transactions_Organisations):
      oPasswordExpiryDays  int  default 90   days before a password must be changed (0 = never)
      oTwoFactorDays       int  default 30   days between email 2FA checks
      oForce2FA            bit  default 0    1 = 2FA at every sign-in for everyone in the organisation
    Login columns (Logins, mirrored in Transactions_Logins):
      UsersID              the person this login belongs to (one login per user)
      LoginPwdHash         portal-produced password hash; NULL = invited, password not set yet
      LoginPwdChanged      when the password was last set
      LoginPwdDays         (existing) per-login override of oPasswordExpiryDays; NULL = organisation setting
      LoginMustChangePwd   1 = must set a new password at next sign-in (new login / admin reset)
      LoginForce2FA        1 = 2FA at every sign-in for this user
      LastLogin            (existing) last successful sign-in
      LoginLast2FA         last successful 2FA check
      LoginFailedAttempts, LoginLockedUntil   5 failures lock the login for 15 minutes
      Login2FACodeHash, Login2FACodeExpires, Login2FAAttempts   the current 2FA code (hash only; 10 minutes, 5 tries)
    Every sign-in event is written to the existing ACE.Logins_AuditTrail table (independent of the Audit switch).
    The user ID is also kept on Users.uLoginAccount (CREATE and SETACCOUNT keep the two in step) and shown as
    UserID in ACE.Users_View.

    ACE.Logins_View - one row per login with the policy worked out: PasswordExpiresOn, PasswordExpired,
                      TwoFactorDueOn, TwoFactorRequired, IsLocked. Never exposes hashes or codes.

    ACE.Logins_Manage  (login identified by @inLoginsID, or @inOrg + @inLoginAccount)
      'CREATE'        @inOrg, @inUser, @inLoginAccount [, @inPwdHash]   user = UsersID or email; no hash = invited
      'GETCREDENTIAL' @inOrg, @inLoginAccount       LoginsID, hash, active / locked / has-password flags
                                                    (no row for an unknown company or user ID)
      'LOGINRESULT'   @inSuccess = 1 / 0            records the attempt; on success returns what the user must do next
      'SETPASSWORD'   @inPwdHash [, @inMustChange]  1 = admin reset (user must change it at next sign-in)
      'START2FA'                                    new code: returns Email, Code, ExpiresAt for the portal to send
      'VERIFY2FA'     @inCode
      'SETFORCE2FA'   @inFlag = 1 / 0
      'SETPWDDAYS'    @inDays (NULL = organisation setting)
      'UNLOCK'
      'SETACCOUNT'    @inNewLoginAccount            rename the user ID
      'ORGSETTINGS'   @inOrg [, @inPwdDays] [, @in2FADays] [, @inFlag = force 2FA]
    Users_Manage v1.2: changing a user's email clears their last 2FA, so the next sign-in confirms the new address.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

BEGIN TRAN;
-- organisation security settings
IF COL_LENGTH('ACE.Organisations', 'oPasswordExpiryDays') IS NULL
    ALTER TABLE ACE.Organisations ADD
        oPasswordExpiryDays int NOT NULL CONSTRAINT DF_Organisations_PwdDays  DEFAULT 90,
        oTwoFactorDays      int NOT NULL CONSTRAINT DF_Organisations_2FADays  DEFAULT 30,
        oForce2FA           bit NOT NULL CONSTRAINT DF_Organisations_Force2FA DEFAULT 0;
IF COL_LENGTH('ACE.Transactions_Organisations', 'oPasswordExpiryDays') IS NULL
    ALTER TABLE ACE.Transactions_Organisations ADD oPasswordExpiryDays int NULL, oTwoFactorDays int NULL, oForce2FA bit NULL;

-- login columns
IF COL_LENGTH('ACE.Logins', 'UsersID') IS NULL
    ALTER TABLE ACE.Logins ADD
        UsersID             nvarchar(20)  NULL,
        LoginPwdHash        varchar(255)  NULL,
        LoginPwdChanged     datetime      NULL,
        LoginMustChangePwd  bit           NOT NULL CONSTRAINT DF_Logins_MustChange DEFAULT 1,
        LoginForce2FA       bit           NOT NULL CONSTRAINT DF_Logins_Force2FA   DEFAULT 0,
        LoginLast2FA        datetime      NULL,
        LoginFailedAttempts int           NOT NULL CONSTRAINT DF_Logins_Failed     DEFAULT 0,
        LoginLockedUntil    datetime      NULL,
        Login2FACodeHash    varbinary(32) NULL,
        Login2FACodeExpires datetime      NULL,
        Login2FAAttempts    int           NULL;
IF COL_LENGTH('ACE.Transactions_Logins', 'UsersID') IS NULL
    ALTER TABLE ACE.Transactions_Logins ADD
        UsersID nvarchar(20) NULL, LoginPwdHash varchar(255) NULL, LoginPwdChanged datetime NULL, LoginMustChangePwd bit NULL,
        LoginForce2FA bit NULL, LoginLast2FA datetime NULL, LoginFailedAttempts int NULL, LoginLockedUntil datetime NULL,
        Login2FACodeHash varbinary(32) NULL, Login2FACodeExpires datetime NULL, Login2FAAttempts int NULL;

-- the plain-text password column is no longer used
ALTER TABLE ACE.Logins              ALTER COLUMN LoginPwd nvarchar(20) NULL;
ALTER TABLE ACE.Transactions_Logins ALTER COLUMN LoginPwd nvarchar(20) NULL;
COMMIT;
GO

-- one login per user is enforced by Logins_Manage 'CREATE' (a filtered unique index would need QUOTED_IDENTIFIER ON
-- for every session and module that writes to Logins, including the MasterTrigger)

---------------------------------------------------------------------------------------------- view
CREATE OR ALTER VIEW ACE.Logins_View
as
with p as (
    select  l.*,
            PwdDays     =   coalesce(l.LoginPwdDays, o.oPasswordExpiryDays),
            o.oTwoFactorDays,
            o.oForce2FA,
            o.oName,
            UserName    =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            u.uEmailAddress,
            u.uJobTitle,
            UserStatus  =   ku.kName,
            LoginStatus =   kl.kName,
            Role        =   kr.kName
    from        ACE.Logins          l
    join        ACE.Organisations   o   on  o.OrganisationsID = l.OrganisationsID
    left join   ACE.Users           u   on  u.UsersID = l.UsersID
    left join   ACE.Keywords        ku  on  ku.KeywordsID = u.StatusID
    left join   ACE.Keywords        kl  on  kl.KeywordsID = l.StatusID
    left join   ACE.Keywords        kr  on  kr.KeywordsID = u.uRoleID
)
select      p.LoginsID,
            Organisation        =   p.oName,
            p.OrganisationsID,
            LoginAccount        =   p.LoginAccount,
            p.UsersID,
            p.UserName,
            Email               =   p.uEmailAddress,
            JobTitle            =   p.uJobTitle,
            p.Role,
            IsActive            =   cast(case when p.LoginStatus = 'Active' and p.UserStatus = 'Active' then 1 else 0 end as bit),
            HasPassword         =   cast(case when p.LoginPwdHash is null then 0 else 1 end as bit),
            IsLocked            =   cast(case when p.LoginLockedUntil > getdate() then 1 else 0 end as bit),
            p.LoginLockedUntil,
            p.LoginFailedAttempts,
            p.LastLogin,
            PasswordChanged     =   p.LoginPwdChanged,
            PasswordExpiryDays  =   p.PwdDays,
            PasswordExpiresOn   =   case when p.PwdDays > 0 and p.LoginPwdChanged is not null then dateadd(day, p.PwdDays, p.LoginPwdChanged) end,
            PasswordExpired     =   cast(case when p.LoginPwdHash is null or p.LoginMustChangePwd = 1 then 1
                                              when p.PwdDays > 0 and (p.LoginPwdChanged is null or dateadd(day, p.PwdDays, p.LoginPwdChanged) <= getdate()) then 1
                                              else 0 end as bit),
            MustChangePassword  =   p.LoginMustChangePwd,
            Last2FA             =   p.LoginLast2FA,
            TwoFactorDays       =   p.oTwoFactorDays,
            TwoFactorDueOn      =   case when p.LoginLast2FA is not null then dateadd(day, p.oTwoFactorDays, p.LoginLast2FA) end,
            Force2FA            =   cast(case when p.LoginForce2FA = 1 or p.oForce2FA = 1 then 1 else 0 end as bit),
            TwoFactorRequired   =   cast(case when p.LoginForce2FA = 1 or p.oForce2FA = 1 then 1
                                              when p.LoginLast2FA is null or dateadd(day, p.oTwoFactorDays, p.LoginLast2FA) <= getdate() then 1
                                              else 0 end as bit)
from        p
GO

---------------------------------------------------------------------------------------------- procedure
CREATE OR ALTER PROCEDURE ACE.Logins_Manage (
        @inCmd              varchar(20),
        @inOrg              varchar(81)   = null,   -- company: OrganisationsID or '/Name'
        @inLoginAccount     nvarchar(60)  = null,   -- the user ID
        @inLoginsID         varchar(20)   = null,
        @inUser             varchar(60)   = null,   -- CREATE: UsersID or email
        @inPwdHash          varchar(255)  = null,
        @inMustChange       bit           = 0,
        @inSuccess          bit           = null,
        @inCode             varchar(10)   = null,
        @inFlag             bit           = null,
        @inDays             int           = null,
        @inPwdDays          int           = null,
        @in2FADays          int           = null,
        @inNewLoginAccount  nvarchar(60)  = null,
        @inBy               varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Logins_Manage 'CREATE',        @inOrg = '/The Firm Ltd', @inUser = 'gavin@abc.com', @inLoginAccount = 'gwhatrup'
    exec ACE.Logins_Manage 'GETCREDENTIAL', @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup'
    exec ACE.Logins_Manage 'LOGINRESULT',   @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup', @inSuccess = 1
    exec ACE.Logins_Manage 'START2FA',      @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup'
    exec ACE.Logins_Manage 'VERIFY2FA',     @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup', @inCode = '123456'
    exec ACE.Logins_Manage 'ORGSETTINGS',   @inOrg = '/The Firm Ltd', @inPwdDays = 90, @in2FADays = 30, @inFlag = 0
    select * from ACE.Logins_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @OrgID          varchar(20),
            @LoginsID       varchar(20),
            @Account        nvarchar(60),
            @UserID         nvarchar(20),
            @Attempts       int,
            @Code           varchar(6),
            @Hash           varbinary(32),
            @Expires        datetime,
            @Now            datetime        =   getdate(),
            @MaxFailures    int             =   5,      -- failed sign-ins before lock-out
            @LockMinutes    int             =   15,
            @CodeMinutes    int             =   10,     -- 2FA code lifetime
            @CodeTries      int             =   5

if @inCmd not in ('CREATE','GETCREDENTIAL','LOGINRESULT','SETPASSWORD','START2FA','VERIFY2FA','SETFORCE2FA','SETPWDDAYS','UNLOCK','SETACCOUNT','ORGSETTINGS') BEGIN
    raiserror('Unknown command %s.', 16, 1, @inCmd); return 1;
END

if @inOrg is not null select @OrgID = ACE.GETOrganisationID('GETID', @inOrg)

---------------------------------------------------------------------------------------------- ORGSETTINGS
if @inCmd = 'ORGSETTINGS' BEGIN
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    if @inPwdDays < 0 or @in2FADays < 1 BEGIN raiserror('Password days must be 0 or more (0 = never) and 2FA days 1 or more.', 16, 1); return 1; END
    update  ACE.Organisations
    set     oPasswordExpiryDays = coalesce(@inPwdDays, oPasswordExpiryDays),
            oTwoFactorDays      = coalesce(@in2FADays, oTwoFactorDays),
            oForce2FA           = coalesce(@inFlag, oForce2FA),
            Modified = @Now, ModifiedBy = @inBy
    where   OrganisationsID = @OrgID
    select  Organisation = oName, oPasswordExpiryDays, oTwoFactorDays, oForce2FA from ACE.Organisations where OrganisationsID = @OrgID
    return 0
END

---------------------------------------------------------------------------------------------- GETCREDENTIAL (never errors: an unknown company or user ID simply returns no row)
if @inCmd = 'GETCREDENTIAL' BEGIN
    select  v.LoginsID, l.LoginPwdHash, v.IsActive, v.IsLocked, v.LoginLockedUntil, v.HasPassword
    from    ACE.Logins l join ACE.Logins_View v on v.LoginsID = l.LoginsID
    where   l.OrganisationsID = @OrgID and l.LoginAccount = @inLoginAccount
    return 0
END

---------------------------------------------------------------------------------------------- CREATE
if @inCmd = 'CREATE' BEGIN
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    set @Account = lower(trim(@inLoginAccount))
    if @Account is null or len(@Account) < 3 or @Account like '%[^a-z0-9._-]%' BEGIN
        raiserror('User ID must be at least 3 characters: letters, digits, dot, underscore or hyphen (no @ - it is not an email address).', 16, 1); return 1;
    END
    select @UserID = UsersID from ACE.Users where OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
    if exists (select 1 from ACE.Logins where UsersID = @UserID) BEGIN raiserror('That user already has a login.', 16, 1); return 1; END
    if exists (select 1 from ACE.Logins where OrganisationsID = @OrgID and LoginAccount = @Account) BEGIN
        raiserror('User ID %s is already taken in this organisation.', 16, 1, @Account); return 1;
    END

    insert into ACE.Logins (StatusID, OrganisationsID, LoginAccount, UsersID, LoginPwdHash, LoginPwdChanged, LoginMustChangePwd, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @Account, @UserID,
            @inPwdHash, case when @inPwdHash is null then null else @Now end,
            case when @inPwdHash is null then 1 else @inMustChange end, @Now, @inBy)

    select @LoginsID = LoginsID from ACE.Logins where OrganisationsID = @OrgID and LoginAccount = @Account
    update ACE.Users set uLoginAccount = @Account, Modified = @Now, ModifiedBy = @inBy where UsersID = @UserID   -- same user ID on Users
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, 'Created', 'Logins', @LoginsID, case when @inPwdHash is null then 'Invited (no password yet)' else 'Password set' end)

    select * from ACE.Logins_View where LoginsID = @LoginsID
    return 0
END

---------------------------------------------------------------------------------------------- identify the login for every other command
select  @LoginsID = LoginsID, @Account = LoginAccount, @Attempts = Login2FAAttempts
from    ACE.Logins
where   ( @inLoginsID is not null and LoginsID = @inLoginsID )
or      ( @inLoginsID is null and OrganisationsID = @OrgID and LoginAccount = @inLoginAccount )
if @LoginsID is null BEGIN raiserror('Login not found.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- LOGINRESULT
if @inCmd = 'LOGINRESULT' BEGIN
    if @inSuccess is null BEGIN raiserror('@inSuccess (1 or 0) is required.', 16, 1); return 1; END

    if @inSuccess = 1 and exists (select 1 from ACE.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, 'LoginRefused', 'Logins', @LoginsID)
        raiserror('This login is locked or inactive.', 16, 1); return 1;
    END

    if @inSuccess = 1 BEGIN
        update  ACE.Logins set LastLogin = @Now, LoginFailedAttempts = 0, LoginLockedUntil = null where LoginsID = @LoginsID
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, 'LoginSuccess', 'Logins', @LoginsID)

        select  LoginsID, UsersID, OrganisationsID, Organisation, UserName, Role,
                MustChangePassword  =   PasswordExpired,      -- send the user to change their password
                TwoFactorRequired,                            -- send a code (START2FA) before letting them in
                TwoFactorEmail      =   Email,
                PasswordExpiresOn,
                TwoFactorDueOn
        from    ACE.Logins_View where LoginsID = @LoginsID
    END
    ELSE BEGIN
        update  ACE.Logins
        set     LoginFailedAttempts = LoginFailedAttempts + 1,
                LoginLockedUntil    = case when LoginFailedAttempts + 1 >= @MaxFailures then dateadd(minute, @LockMinutes, @Now) else LoginLockedUntil end
        where   LoginsID = @LoginsID
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        select  @Now, 'Logins_Manage', @Account, case when LoginLockedUntil > @Now then 'LoginFailedLocked' else 'LoginFailed' end,
                'Logins', @LoginsID, cast(LoginFailedAttempts as varchar(10)) + ' failed attempt(s)'
        from    ACE.Logins where LoginsID = @LoginsID

        select LoginsID, IsLocked, LoginLockedUntil, LoginFailedAttempts from ACE.Logins_View where LoginsID = @LoginsID
    END
    return 0
END

---------------------------------------------------------------------------------------------- SETPASSWORD
if @inCmd = 'SETPASSWORD' BEGIN
    if isnull(@inPwdHash, '') = '' BEGIN raiserror('@inPwdHash is required (the portal hashes the password).', 16, 1); return 1; END
    update  ACE.Logins
    set     LoginPwdHash = @inPwdHash, LoginPwdChanged = @Now, LoginMustChangePwd = isnull(@inMustChange, 0),
            LoginFailedAttempts = 0, LoginLockedUntil = null, Modified = @Now, ModifiedBy = @inBy
    where   LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, case when @inMustChange = 1 then 'PasswordReset' else 'PasswordChanged' end, 'Logins', @LoginsID, @inBy)
END

---------------------------------------------------------------------------------------------- START2FA
if @inCmd = 'START2FA' BEGIN
    if exists (select 1 from ACE.Logins_View where LoginsID = @LoginsID and (Email is null or IsActive = 0)) BEGIN
        raiserror('No active user with an email address for this login.', 16, 1); return 1;
    END
    set @Code    = right('000000' + cast(abs(cast(crypt_gen_random(4) as int)) % 1000000 as varchar(10)), 6)
    set @Expires = dateadd(minute, @CodeMinutes, @Now)
    update  ACE.Logins
    set     Login2FACodeHash = hashbytes('SHA2_256', @LoginsID + ':' + @Code), Login2FACodeExpires = @Expires, Login2FAAttempts = 0
    where   LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select  @Now, 'Logins_Manage', @Account, '2FASent', 'Logins', @LoginsID, Email from ACE.Logins_View where LoginsID = @LoginsID

    select Email, Code = @Code, ExpiresAt = @Expires from ACE.Logins_View where LoginsID = @LoginsID
    return 0
END

---------------------------------------------------------------------------------------------- VERIFY2FA
if @inCmd = 'VERIFY2FA' BEGIN
    select @Hash = Login2FACodeHash, @Expires = Login2FACodeExpires from ACE.Logins where LoginsID = @LoginsID
    if @Hash is null or @Expires <= @Now or isnull(@Attempts, 0) >= @CodeTries BEGIN
        update ACE.Logins set Login2FACodeHash = null, Login2FACodeExpires = null where LoginsID = @LoginsID
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        values (@Now, 'Logins_Manage', @Account, '2FAFailed', 'Logins', @LoginsID, 'No valid code (expired, used or too many tries)')
        raiserror('The code has expired or been used - request a new one.', 16, 1); return 1;
    END

    if hashbytes('SHA2_256', @LoginsID + ':' + trim(@inCode)) = @Hash BEGIN
        update  ACE.Logins set LoginLast2FA = @Now, Login2FACodeHash = null, Login2FACodeExpires = null, Login2FAAttempts = null
        where   LoginsID = @LoginsID
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, '2FAVerified', 'Logins', @LoginsID)
    END
    ELSE BEGIN
        update ACE.Logins set Login2FAAttempts = isnull(Login2FAAttempts, 0) + 1 where LoginsID = @LoginsID
        insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        values (@Now, 'Logins_Manage', @Account, '2FAFailed', 'Logins', @LoginsID, 'Wrong code')
        raiserror('That code is not correct.', 16, 1); return 1;
    END
END

---------------------------------------------------------------------------------------------- simple settings
if @inCmd = 'SETFORCE2FA' BEGIN
    if @inFlag is null BEGIN raiserror('@inFlag (1 or 0) is required.', 16, 1); return 1; END
    update ACE.Logins set LoginForce2FA = @inFlag, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
END

if @inCmd = 'SETPWDDAYS' BEGIN
    if @inDays < 0 BEGIN raiserror('@inDays must be 0 or more (0 = never expires, NULL = organisation setting).', 16, 1); return 1; END
    update ACE.Logins set LoginPwdDays = @inDays, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
END

if @inCmd = 'UNLOCK' BEGIN
    update ACE.Logins set LoginFailedAttempts = 0, LoginLockedUntil = null, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, 'Unlocked', 'Logins', @LoginsID, @inBy)
END

if @inCmd = 'SETACCOUNT' BEGIN
    declare @NewAccount nvarchar(60) = lower(trim(@inNewLoginAccount))
    if @NewAccount is null or len(@NewAccount) < 3 or @NewAccount like '%[^a-z0-9._-]%' BEGIN
        raiserror('User ID must be at least 3 characters: letters, digits, dot, underscore or hyphen.', 16, 1); return 1;
    END
    if exists (select 1 from ACE.Logins l join ACE.Logins x on x.OrganisationsID = l.OrganisationsID
               where l.LoginsID = @LoginsID and x.LoginAccount = @NewAccount and x.LoginsID <> @LoginsID) BEGIN
        raiserror('User ID %s is already taken in this organisation.', 16, 1, @NewAccount); return 1;
    END
    update ACE.Logins set LoginAccount = @NewAccount, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
    update u set uLoginAccount = @NewAccount, Modified = @Now, ModifiedBy = @inBy
    from   ACE.Users u join ACE.Logins l on l.UsersID = u.UsersID where l.LoginsID = @LoginsID
    insert into ACE.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, OldValue, NewValue)
    values (@Now, 'Logins_Manage', @NewAccount, 'UserIDChanged', 'Logins', @LoginsID, @Account, @NewAccount)
END

select * from ACE.Logins_View where LoginsID = @LoginsID
return 0
GO


---------------------------------------------------------------------------------------------- Users_View with UserID
CREATE OR ALTER VIEW ACE.Users_View
as
select      Organisation    =   o.oName,
            u.OrganisationsID,
            u.UsersID,
            FullName        =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            u.uFirstName,
            u.uMiddleName,
            u.uLastName,
            JobTitle        =   u.uJobTitle,
            Email           =   u.uEmailAddress,
            UserCode        =   u.uUserCode,
            Status          =   ks.kName,
            Groups          =   ( select string_agg(m.GroupName + ' (' + m.RACI + ')', ', ') within group (order by m.GroupName)
                                  from ACE.Groups_Members_View m where m.UsersID = u.UsersID ),
            Role            =   kr.kName,
            UserID          =   u.uLoginAccount
from        ACE.Users           u
join        ACE.Organisations   o   on  o.OrganisationsID = u.OrganisationsID
left join   ACE.Keywords        ks  on  ks.KeywordsID = u.StatusID
left join   ACE.Keywords        kr  on  kr.KeywordsID = u.uRoleID
GO
---------------------------------------------------------------------------------------------- Users_Manage v1.2
CREATE OR ALTER PROCEDURE ACE.Users_Manage (
        @inCmd          varchar(20),            -- ADD | UPDATE | DEACTIVATE | ACTIVATE
        @inOrg          varchar(100),           -- OrganisationsID or '/Name'
        @inUser         varchar(60)   = null,   -- UsersID or email (UPDATE / DEACTIVATE / ACTIVATE)
        @inFirstName    varchar(30)   = null,
        @inMiddleName   varchar(30)   = null,
        @inLastName     varchar(30)   = null,
        @inEmail        varchar(60)   = null,
        @inJobTitle     varchar(100)  = null,
        @inUserCode     varchar(30)   = null,
        @inRole         varchar(50)   = null,   -- PortalAdmin | OrgAdmin | User (ADD defaults to User)
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Users_Manage 'ADD', '/ACEDemo', @inFirstName = 'Billy', @inLastName = 'Jones',
                                 @inEmail = 'billy.jones@acedemo.example', @inJobTitle = 'Chief Financial Officer', @inRole = 'User'
    exec ACE.Users_Manage 'UPDATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example', @inJobTitle = 'Finance Director'
    exec ACE.Users_Manage 'DEACTIVATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example'
    select * from ACE.Users_View where Organisation = 'ACEDemo'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    @inRole (UserRole keyword); PortalAdmin only in AthenaCE / System
--[1.2              01/11/26    Rab / Claude    changing the email clears the login's last 2FA (next sign-in confirms the new address)

set nocount on
set xact_abort on

declare     @OrgID      varchar(20)     =   ACE.GETOrganisationID('GETID', @inOrg),
            @UserID     nvarchar(20),
            @Code       varchar(30),
            @n          int             =   1,
            @Now        datetime        =   getdate()

if @inCmd not in ('ADD', 'UPDATE', 'DEACTIVATE', 'ACTIVATE') BEGIN
    raiserror('Unknown command %s - use ADD, UPDATE, DEACTIVATE or ACTIVATE.', 16, 1, @inCmd); return 1;
END
if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END

select  @inFirstName  = nullif(trim(@inFirstName), ''),
        @inLastName   = nullif(trim(@inLastName),  ''),
        @inEmail      = lower(nullif(trim(@inEmail), '')),
        @inMiddleName = trim(@inMiddleName),
        @inJobTitle   = trim(@inJobTitle),
        @inUserCode   = upper(nullif(trim(@inUserCode), ''))

if @inEmail is not null and ( @inEmail not like '%_@_%._%' or @inEmail like '% %' or @inEmail like '%@%@%' ) BEGIN
    raiserror('"%s" is not a valid email address.', 16, 1, @inEmail); return 1;
END

declare @RoleID nvarchar(20)
if @inRole is not null or @inCmd = 'ADD' BEGIN
    select @RoleID = ACE.GETKeywordID('GETID', '/System', 'UserRole', isnull(@inRole, 'User'))
    if @RoleID is null BEGIN raiserror('Role %s not found - use PortalAdmin, OrgAdmin or User.', 16, 1, @inRole); return 1; END
    if isnull(@inRole, 'User') = 'PortalAdmin'
       and @OrgID not in (ACE.GETOrganisationID('GETID', '/AthenaCE'), ACE.GETOrganisationID('GETID', '/System')) BEGIN
        raiserror('PortalAdmin can only be given to users of AthenaCE.', 16, 1); return 1;
    END
END

if @inCmd <> 'ADD' BEGIN
    select  @UserID = UsersID
    from    ACE.Users
    where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
END

---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    if @inFirstName is null or @inLastName is null or @inEmail is null BEGIN
        raiserror('ADD needs @inFirstName, @inLastName and @inEmail.', 16, 1); return 1;
    END
    if exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    if @inUserCode is not null BEGIN
        if exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uUserCode = @inUserCode) BEGIN
            raiserror('User code %s is already used in this organisation.', 16, 1, @inUserCode); return 1;
        END
        set @Code = @inUserCode
    END
    ELSE BEGIN
        set @Code = upper(left(@inFirstName, 1) + isnull(left(nullif(@inMiddleName, ''), 1), '') + left(@inLastName, 1))
        while exists (select 1 from ACE.Users where OrganisationsID = @OrgID
                      and uUserCode = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end)
            set @n += 1
        set @Code = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end
    END

    insert into ACE.Users (StatusID, OrganisationsID, uFirstName, uMiddleName, uLastName, uUserCode, uEmailAddress,
                           uFullName, uJobTitle, uRoleID, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @inFirstName, nullif(@inMiddleName, ''), @inLastName,
            @Code, @inEmail,
            @inFirstName + isnull(' ' + nullif(@inMiddleName, ''), '') + ' ' + @inLastName,
            nullif(@inJobTitle, ''), @RoleID, @Now, @inBy)

    select @UserID = UsersID from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail
END

---------------------------------------------------------------------------------------------- UPDATE
else if @inCmd = 'UPDATE' BEGIN
    if @inEmail is not null and exists (select 1 from ACE.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail and UsersID <> @UserID) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    declare @OldEmail varchar(60) = (select uEmailAddress from ACE.Users where UsersID = @UserID)

    update  ACE.Users
    set     uFirstName      =   coalesce(@inFirstName, uFirstName),
            uMiddleName     =   case when @inMiddleName is null then uMiddleName else nullif(@inMiddleName, '') end,
            uLastName       =   coalesce(@inLastName, uLastName),
            uEmailAddress   =   coalesce(@inEmail, uEmailAddress),
            uJobTitle       =   case when @inJobTitle is null then uJobTitle else nullif(@inJobTitle, '') end,
            uRoleID         =   coalesce(@RoleID, uRoleID),
            Modified        =   @Now,
            ModifiedBy      =   @inBy
    where   UsersID = @UserID

    if @inEmail is not null and @inEmail <> @OldEmail
        update  ACE.Logins
        set     LoginLast2FA = null, Login2FACodeHash = null, Login2FACodeExpires = null, Modified = @Now, ModifiedBy = @inBy
        where   UsersID = @UserID

    update  ACE.Users
    set     uFullName = uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
    where   UsersID = @UserID
    and     isnull(uFullName, '') <> uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
END

---------------------------------------------------------------------------------------------- DEACTIVATE / ACTIVATE
else if @inCmd in ('DEACTIVATE', 'ACTIVATE') BEGIN
    update  ACE.Users
    set     StatusID    =   ACE.GETKeywordID('GETID', '/System', 'RecordState', case @inCmd when 'ACTIVATE' then 'Active' else 'Inactive' end),
            Modified    =   @Now,
            ModifiedBy  =   @inBy
    where   UsersID = @UserID
END

else BEGIN
    raiserror('Unknown command %s - use ADD, UPDATE, DEACTIVATE or ACTIVATE.', 16, 1, @inCmd); return 1;
END

select * from ACE.Users_View where UsersID = @UserID
return 0
GO



