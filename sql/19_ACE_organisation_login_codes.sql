/*  AthenaCE - organisation login codes.

    Sign-in is COMPANY CODE + USER ID + PASSWORD, e.g.  THEF / gwhatrup / ********
    Organisations.oLoginCode (mirrored in Transactions_Organisations) is the company code: the first 4 letters or
    digits of the organisation name in capitals (The Firm Ltd -> THEF); if that is already used by another
    organisation, 5, 6 ... characters (THEFI ...); if the whole name is used up, a number is added (THEF2 ...).
    Codes are unique across all organisations (they identify the organisation at sign-in) and do not change when
    the name changes. OrganisationsID is unchanged - it remains the internal key every table links on.

    ACE.GenerateOrgCode(@Name, @OrganisationsID)   @OrganisationsID = the organisation's own row (NULL for new)
    Organisations_Manage v1.1   ADD generates the code (or takes @inCode); 'SETCODE' @inOrg, @inCode changes it
    Logins_Manage v1.2          @inOrg also accepts the login code
    ACE.Organisations_View      gains LoginCode
    Existing organisations get a code, in the order they were created.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF COL_LENGTH('ACE.Organisations', 'oLoginCode') IS NULL
    ALTER TABLE ACE.Organisations ADD oLoginCode varchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_Organisations', 'oLoginCode') IS NULL
    ALTER TABLE ACE.Transactions_Organisations ADD oLoginCode varchar(20) NULL;
GO

CREATE OR ALTER FUNCTION ACE.GenerateOrgCode (
        @inName             varchar(80),
        @inOrganisationsID  nvarchar(20) = null
)
RETURNS varchar(20)
AS
--[Owner Rtisan Ltd
--[Name     : ACE.GenerateOrgCode
--[Purpose  : organisation login code: first 4, 5, 6 ... letters/digits of the name until unique; then a number
--[Version 1.0  01/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @Clean varchar(80) = '', @c char(1), @i int = 1, @n int, @Code varchar(20);

    WHILE @i <= LEN(@inName) BEGIN
        SET @c = UPPER(SUBSTRING(@inName, @i, 1));
        IF @c LIKE '[A-Z0-9]' SET @Clean += @c;
        SET @i += 1;
    END
    IF LEN(@Clean) < 4 SET @Clean = LEFT(@Clean + 'ORG0', 4);

    SET @n = 4;
    WHILE @n <= LEN(@Clean) AND @n <= 20 BEGIN
        SET @Code = LEFT(@Clean, @n);
        IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oLoginCode = @Code AND OrganisationsID <> ISNULL(@inOrganisationsID, ''))
            RETURN @Code;
        SET @n += 1;
    END

    SET @n = 2;
    WHILE 1 = 1 BEGIN
        SET @Code = LEFT(@Clean, 4) + CAST(@n AS varchar(10));
        IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oLoginCode = @Code AND OrganisationsID <> ISNULL(@inOrganisationsID, ''))
            RETURN @Code;
        SET @n += 1;
    END
    RETURN NULL;
END
GO

DECLARE @o nvarchar(20), @done int = 0;
DECLARE orgs CURSOR LOCAL FAST_FORWARD FOR SELECT OrganisationsID FROM ACE.Organisations WHERE ISNULL(oLoginCode, '') = '' ORDER BY ID;
OPEN orgs; FETCH NEXT FROM orgs INTO @o;
WHILE @@FETCH_STATUS = 0 BEGIN
    UPDATE ACE.Organisations SET oLoginCode = ACE.GenerateOrgCode(oName, OrganisationsID), Modified = GETDATE(), ModifiedBy = 'System'
    WHERE  OrganisationsID = @o;
    SET @done += 1;
    FETCH NEXT FROM orgs INTO @o;
END
CLOSE orgs; DEALLOCATE orgs;
PRINT CONCAT('Organisations given a login code: ', @done);
GO

CREATE OR ALTER VIEW ACE.Organisations_View
as
select      o.OrganisationsID,
            Organisation        =   o.oName,
            OrgType             =   coalesce(kt.kName, o.oTypeID),
            ParentOrganisation  =   p.oName,
            o.ParentOrganisationsID,
            SchemaName          =   o.oSchemaName,
            Status              =   ks.kName,
            o.oAddress1,
            o.oPostCode,
            o.oCountry,
            o.oEmail,
            o.oWebsite,
            Users               =   ( select count(*) from ACE.Users  u where u.OrganisationsID = o.OrganisationsID ),
            Admins              =   ( select string_agg(coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName), ', ')
                                      from ACE.Users u join ACE.Keywords kr on kr.KeywordsID = u.uRoleID
                                      where u.OrganisationsID = o.OrganisationsID and kr.kName = 'OrgAdmin' ),
            Groups              =   ( select count(*) from ACE.Groups g where g.OrganisationsID = o.OrganisationsID ),
            Clients             =   ( select count(*) from ACE.Organisations c where c.ParentOrganisationsID = o.OrganisationsID ),
            LoginCode           =   o.oLoginCode
from        ACE.Organisations   o
left join   ACE.Organisations   p   on  p.OrganisationsID = o.ParentOrganisationsID
left join   ACE.Keywords        kt  on  kt.KeywordsID = o.oTypeID
left join   ACE.Keywords        ks  on  ks.KeywordsID = o.StatusID
GO

CREATE OR ALTER PROCEDURE ACE.Organisations_Manage (
        @inCmd          varchar(20),            -- ADD | SETPARENT
        @inName         varchar(100)  = null,   -- ADD: organisation name (must be unique)
        @inOrg          varchar(100)  = null,   -- SETPARENT: OrganisationsID or '/Name'
        @inType         varchar(50)   = 'Customer',
        @inParent       varchar(100)  = null,   -- OrganisationsID or '/Name'; SETPARENT: '' clears
        @inSchema       varchar(20)   = 'ACE',
        @inAddress1     varchar(150)  = 'TBC',
        @inPostCode     varchar(50)   = 'TBC',
        @inCountry      varchar(100)  = 'United Kingdom',
        @inEmail        varchar(100)  = null,
        @inWebsite      varchar(100)  = null,
        @inNotes        varchar(2000) = null,
        @inCode         varchar(20)   = null,   -- ADD (optional) / SETCODE: organisation login code
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Organisations_Manage 'ADD', @inName = 'Example Ltd', @inType = 'Customer', @inParent = '/The Firm Ltd'
    exec ACE.Organisations_Manage 'SETPARENT', @inOrg = '/Example Ltd', @inParent = ''
    exec ACE.Organisations_Manage 'SETCODE',   @inOrg = '/Example Ltd', @inCode = 'EXAMPLE'
    select * from ACE.Organisations_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    oLoginCode: generated on ADD (GenerateOrgCode) or given with @inCode; SETCODE

set nocount on
set xact_abort on

declare     @OrgID      varchar(20),
            @ParentID   varchar(20),
            @TypeID     varchar(20),
            @Walk       varchar(20),
            @Depth      int         =   0,
            @Now        datetime    =   getdate()

if @inCmd not in ('ADD', 'SETPARENT', 'SETCODE') BEGIN raiserror('Unknown command %s - use ADD, SETPARENT or SETCODE.', 16, 1, @inCmd); return 1; END

declare @Code varchar(20) = upper(nullif(trim(@inCode), ''))
if @Code is not null and (len(@Code) < 4 or @Code like '%[^A-Z0-9]%') BEGIN
    raiserror('Organisation codes are 4 to 20 letters or digits.', 16, 1); return 1;
END

if isnull(@inParent, '') <> '' BEGIN
    select @ParentID = ACE.GETOrganisationID('GETID', @inParent)
    if @ParentID is null BEGIN raiserror('Parent organisation %s not found.', 16, 1, @inParent); return 1; END
END

---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    set @inName = trim(@inName)
    if isnull(@inName, '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
    declare @NameLen int = len(@inName)
    if @NameLen > 80 BEGIN raiserror('Organisation names can be at most 80 characters (this one is %d).', 16, 1, @NameLen); return 1; END
    if exists (select 1 from ACE.Organisations where oName = @inName) BEGIN
        raiserror('An organisation called "%s" already exists.', 16, 1, @inName); return 1;
    END
    select @TypeID = ACE.GETKeywordID('GETID', '/System', 'OrgType', @inType)
    if @TypeID is null BEGIN raiserror('Organisation type %s not found - use Customer, Partner or Admin.', 16, 1, @inType); return 1; END

    if @Code is not null and exists (select 1 from ACE.Organisations where oLoginCode = @Code) BEGIN
        raiserror('Organisation code %s is already used.', 16, 1, @Code); return 1;
    END

    BEGIN TRAN
        insert into ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry,
                                       oEmail, oWebsite, oNotes, ParentOrganisationsID, oLoginCode, Created, CreatedBy)
        values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inName, @inSchema, @TypeID,
                isnull(nullif(trim(@inAddress1), ''), 'TBC'), isnull(nullif(trim(@inPostCode), ''), 'TBC'), @inCountry,
                @inEmail, @inWebsite, @inNotes, @ParentID, coalesce(@Code, ACE.GenerateOrgCode(@inName, null)), @Now, @inBy)

        select @OrgID = OrganisationsID from ACE.Organisations where oName = @inName

        -- default groups
        insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select  k.StatusID, @OrgID, k.kName, k.kDescription, @Now, @inBy
        from    ACE.Keywords k
        where   k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'DefaultGroup'
        order by k.kOrder
    COMMIT
END

---------------------------------------------------------------------------------------------- SETPARENT
if @inCmd = 'SETPARENT' BEGIN
    select @OrgID = ACE.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END

    -- refuse cycles: walk up from the new parent and make sure we never reach this organisation
    set @Walk = @ParentID
    while @Walk is not null and @Depth < 50 BEGIN
        if @Walk = @OrgID BEGIN raiserror('That parent would make %s its own ancestor.', 16, 1, @inOrg); return 1; END
        select @Walk = ParentOrganisationsID from ACE.Organisations where OrganisationsID = @Walk
        set @Depth += 1
    END

    update  ACE.Organisations
    set     ParentOrganisationsID = @ParentID, Modified = @Now, ModifiedBy = @inBy
    where   OrganisationsID = @OrgID and isnull(ParentOrganisationsID, '') <> isnull(@ParentID, '')
END

---------------------------------------------------------------------------------------------- SETCODE
if @inCmd = 'SETCODE' BEGIN
    select @OrgID = ACE.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    if @Code is null BEGIN raiserror('@inCode is required.', 16, 1); return 1; END
    if exists (select 1 from ACE.Organisations where oLoginCode = @Code and OrganisationsID <> @OrgID) BEGIN
        raiserror('Organisation code %s is already used.', 16, 1, @Code); return 1;
    END
    update ACE.Organisations set oLoginCode = @Code, Modified = @Now, ModifiedBy = @inBy where OrganisationsID = @OrgID
END

select * from ACE.Organisations_View where OrganisationsID = @OrgID
return 0
GO


CREATE OR ALTER PROCEDURE ACE.Logins_Manage (
        @inCmd              varchar(20),
        @inOrg              varchar(81)   = null,   -- company: login code (e.g. THEF), OrganisationsID or '/Name'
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
    exec ACE.Logins_Manage 'GETCREDENTIAL', @inOrg = 'THEF', @inLoginAccount = 'gwhatrup'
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
--[1.2              01/11/26    Rab / Claude    @inOrg also accepts the organisation login code (sign-in = code + user ID + password)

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
if @OrgID is null and @inOrg is not null select @OrgID = OrganisationsID from ACE.Organisations where oLoginCode = upper(trim(@inOrg))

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





