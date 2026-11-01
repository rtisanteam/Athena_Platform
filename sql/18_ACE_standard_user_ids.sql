/*  AthenaCE - standard user IDs.

    Rule: first letter of the first name + surname (Gavin Whatrup -> gwhatrup). If that is already used in the
    organisation, take 2, 3, 4 ... letters of the first name (gawhatrup, gavwhatrup, gavinwhatrup); if the whole
    first name is used up, add a number to the first-letter form (gwhatrup2, gwhatrup3 ...).
    IDs are lower case, keep only letters and digits from the names (O'Brien -> obrien), and are unique within the
    organisation across both Users.uLoginAccount and Logins.LoginAccount. They do not change when a name changes;
    Logins_Manage 'SETACCOUNT' renames one deliberately.

    ACE.GenerateUserID(@OrganisationsID, @FirstName, @LastName, @UsersID)   @UsersID = the user's own row, ignored
                                                                             when checking for clashes (NULL for new)
    Users_Manage v1.3   ADD gives every new user their standard user ID
    Logins_Manage v1.1  CREATE: @inLoginAccount is optional - defaults to the user's standard user ID
    Existing users without a user ID get one, in the order they were created.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

CREATE OR ALTER FUNCTION ACE.GenerateUserID (
        @inOrganisationsID  nvarchar(20),
        @inFirstName        varchar(30),
        @inLastName         varchar(30),
        @inUsersID          nvarchar(20) = null
)
RETURNS nvarchar(60)
AS
--[Owner Rtisan Ltd
--[Name     : ACE.GenerateUserID
--[Purpose  : standard user ID: n letters of the first name + surname, n = 1, 2, 3 ... until unique in the organisation
--[Version 1.0  01/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @First varchar(30) = '', @Last varchar(60) = '', @c char(1), @i int = 1, @n int = 1, @Id nvarchar(60);

    -- keep letters and digits only, lower case
    WHILE @i <= LEN(@inFirstName) BEGIN
        SET @c = LOWER(SUBSTRING(@inFirstName, @i, 1));
        IF @c LIKE '[a-z0-9]' SET @First += @c;
        SET @i += 1;
    END
    SET @i = 1;
    WHILE @i <= LEN(@inLastName) BEGIN
        SET @c = LOWER(SUBSTRING(@inLastName, @i, 1));
        IF @c LIKE '[a-z0-9]' SET @Last += @c;
        SET @i += 1;
    END
    IF @First = '' SET @First = 'u';
    IF @Last  = '' SET @Last  = 'user';

    -- 1, 2, 3 ... letters of the first name
    WHILE @n <= LEN(@First) BEGIN
        SET @Id = LEFT(LEFT(@First, @n) + @Last, 60);
        IF NOT EXISTS (SELECT 1 FROM ACE.Users  WHERE OrganisationsID = @inOrganisationsID AND uLoginAccount = @Id AND UsersID <> ISNULL(@inUsersID, ''))
           AND NOT EXISTS (SELECT 1 FROM ACE.Logins WHERE OrganisationsID = @inOrganisationsID AND LoginAccount = @Id AND ISNULL(UsersID, '') <> ISNULL(@inUsersID, ''))
            RETURN @Id;
        SET @n += 1;
    END

    -- whole first name used up: number the first-letter form
    SET @n = 2;
    WHILE 1 = 1 BEGIN
        SET @Id = LEFT(LEFT(@First, 1) + @Last, 55) + CAST(@n AS varchar(5));
        IF NOT EXISTS (SELECT 1 FROM ACE.Users  WHERE OrganisationsID = @inOrganisationsID AND uLoginAccount = @Id AND UsersID <> ISNULL(@inUsersID, ''))
           AND NOT EXISTS (SELECT 1 FROM ACE.Logins WHERE OrganisationsID = @inOrganisationsID AND LoginAccount = @Id AND ISNULL(UsersID, '') <> ISNULL(@inUsersID, ''))
            RETURN @Id;
        SET @n += 1;
    END
    RETURN NULL;
END
GO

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
    exec ACE.Logins_Manage 'CREATE',        @inOrg = '/The Firm Ltd', @inUser = 'gavin@abc.com'      -- user ID gwhatrup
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
--[1.1              01/11/26    Rab / Claude    CREATE: @inLoginAccount optional - uses the user's standard user ID (GenerateUserID)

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
    select @UserID = UsersID from ACE.Users where OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
    if exists (select 1 from ACE.Logins where UsersID = @UserID) BEGIN raiserror('That user already has a login.', 16, 1); return 1; END

    -- user ID: as given, else the user's standard ID, else generate one
    select  @Account = coalesce(lower(nullif(trim(@inLoginAccount), '')), nullif(u.uLoginAccount, ''),
                                ACE.GenerateUserID(@OrgID, u.uFirstName, u.uLastName, u.UsersID))
    from    ACE.Users u where u.UsersID = @UserID
    if len(@Account) < 3 or @Account like '%[^a-z0-9._-]%' BEGIN
        raiserror('User ID must be at least 3 characters: letters, digits, dot, underscore or hyphen (no @ - it is not an email address).', 16, 1); return 1;
    END
    if exists (select 1 from ACE.Logins where OrganisationsID = @OrgID and LoginAccount = @Account)
    or exists (select 1 from ACE.Users  where OrganisationsID = @OrgID and uLoginAccount = @Account and UsersID <> @UserID) BEGIN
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
               where l.LoginsID = @LoginsID and x.LoginAccount = @NewAccount and x.LoginsID <> @LoginsID)
    or exists (select 1 from ACE.Logins l join ACE.Users u on u.OrganisationsID = l.OrganisationsID
               where l.LoginsID = @LoginsID and u.uLoginAccount = @NewAccount and u.UsersID <> isnull(l.UsersID, '')) BEGIN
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
--[1.3              01/11/26    Rab / Claude    ADD assigns the standard user ID (ACE.GenerateUserID) to uLoginAccount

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
                           uFullName, uJobTitle, uRoleID, uLoginAccount, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @inFirstName, nullif(@inMiddleName, ''), @inLastName,
            @Code, @inEmail,
            @inFirstName + isnull(' ' + nullif(@inMiddleName, ''), '') + ' ' + @inLastName,
            nullif(@inJobTitle, ''), @RoleID, ACE.GenerateUserID(@OrgID, @inFirstName, @inLastName, null), @Now, @inBy)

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





---------------------------------------------------------------------------------------------- existing users without a user ID
DECLARE @u nvarchar(20), @done int = 0;
DECLARE users CURSOR LOCAL FAST_FORWARD FOR
    SELECT UsersID FROM ACE.Users WHERE ISNULL(uLoginAccount, '') = '' ORDER BY ID;
OPEN users; FETCH NEXT FROM users INTO @u;
WHILE @@FETCH_STATUS = 0 BEGIN
    UPDATE ACE.Users
    SET    uLoginAccount = ACE.GenerateUserID(OrganisationsID, uFirstName, uLastName, UsersID), Modified = GETDATE(), ModifiedBy = 'System'
    WHERE  UsersID = @u;
    SET @done += 1;
    FETCH NEXT FROM users INTO @u;
END
CLOSE users; DEALLOCATE users;
PRINT CONCAT('Users given a standard user ID: ', @done);
GO

