/*  02_QWS_identity_modules.sql  (QwikWins foundation - functions, views and procedures for sign-in, people and groups)

    Athena-CE's identity modules as at release 6.11.9.001, rewritten to the QWS schema (session keys are N'QWS.*'),
    in dependency order. QwikWins differences from Athena-CE:
      - LoginCode_Prefix returns 'QWS'
      - no partner access (GetAccessLevel, User_Access_View): access is your own organisation, plus those below it for Org Admins,
        plus every organisation except QWS_Admin and System for the app admin organisation (QWS_Admin,
        System setting Security / AppAdminOrganisation)
      - no playbooks, workbooks or library: Session_OrgOf, Groups_Manage (no ASSIGN commands), Groups_View, Keywords_Manage,
        Notes_Save and Portal_Record_Notes cover organisations, users and groups only
      - Users_Manage: PortalAdmin only in QWS_Admin
      - Password_Hash is built from QWS_PASSWORD_PEPPER (QwikWins' own secret word), passed in by build_qws.ps1
    Safe to run again.
*/
SET NOCOUNT ON;
GO
---------------------------------------------------------------------------------------------- GETOrganisationID
---------------------------------------------------------------------------------------------- 3. lookups accept old codes
CREATE OR ALTER FUNCTION QWS.[GETOrganisationID]	(
	@inCMD					varchar(10),  --- GETID / GETNAME
	@inFindOrganisation		varchar(81)   --- OrganisationsID, '/' + organisation name (up to 80 characters), or login code
)
RETURNS nvarchar(100)
WITH EXECUTE AS CALLER
AS
--[Owner Rtisan Ltd
--[Name			:	ACE_GETOrganisationID
--[Type			:	User Function
--[Purpose		:	Provide ID of given organisation
--[Version 1.3

--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version
--[1.1				01/11/26	Rab / Claude	@inFindOrganisation widened to 81 for 80-character names
--[1.2				01/11/26	Rab / Claude	falls back to the organisation login code (oLoginCode) when no ID matches
--[1.3				09/11/26	Rab / Claude	then to the organisation's previous login code (oLoginCodeOld)

BEGIN
	declare		@retValue			varchar(100),
				@ID					nvarchar(20)

	if SUBSTRING(@inFindOrganisation,1,1)='/'  BEGIN --- look up using name
		select @ID = OrganisationsID from QWS.Organisations where oName = substring(@inFindOrganisation,2,99)
	END
	ELSE BEGIN --- look up using ID, then login code, then previous login code
		select @ID = OrganisationsID from QWS.Organisations where OrganisationsID = @inFindOrganisation
		if @ID is null
			select @ID = OrganisationsID from QWS.Organisations where oLoginCode = upper(ltrim(rtrim(@inFindOrganisation)))
		if @ID is null
			select @ID = OrganisationsID from QWS.Organisations where oLoginCodeOld = upper(ltrim(rtrim(@inFindOrganisation)))
	END

	IF 	@inCMD	=	'GETID'		select @retValue = @ID
	IF 	@inCMD	=	'GETNAME'	select @retValue = oName from QWS.Organisations where OrganisationsID = @ID

	RETURN  (@retValue)
END
GO

---------------------------------------------------------------------------------------------- AuditEnabled
CREATE OR ALTER FUNCTION QWS.AuditEnabled (@inTableName varchar(128))
RETURNS bit
AS
--[Owner Rtisan Ltd
--[Name     : QWS.AuditEnabled
--[Purpose  : 1 when MasterTriggers should archive changes to Transactions_<table>
--[Version 1.0  01/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @v real;
    SELECT TOP 1 @v = kSelectedValue
    FROM   QWS.Keywords
    WHERE  OrganisationsID = QWS.GETOrganisationID('GETID', '/System')
    AND    kCategoryName   = 'Audit'
    AND    kName IN (@inTableName, 'All')
    ORDER  BY CASE WHEN kName = @inTableName THEN 0 ELSE 1 END;
    RETURN CASE WHEN ISNULL(@v, 1) = 0 THEN 0 ELSE 1 END;
END
GO

---------------------------------------------------------------------------------------------- GETUniqueID
CREATE OR ALTER FUNCTION QWS.[GETUniqueID]() 
RETURNS nvarchar(20) 
AS 
BEGIN
--[Owner Rtisan Ltd 
--[Name			:	ACE_GETUniqueID
--[Type			:	User Function
--[Purpose		:	Provide unique string based on date and alphanumeric substituation
--[Version 1.0


--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version 


	
	-- Declare the needed vars
	declare		@AlphaIndex		nvarchar(50),
				@DateC			nvarchar(35),
				@Char1			nvarchar(10),
				@Int1			int,
				@UCode			nvarchar(20)	

	
	select		@AlphaIndex		='ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789' ,
				@UCode			=''
	-- get the long format of the date 2021-08-22 11:42:35.3710475	
	select 		@DateC			=cast(SYSDATETIME() as nvarchar(35))

	--- 1st char of date
	select @Int1			=cast(substring(@DateC,1,2) as int)		-- get cc	20
	select @Char1			=substring(@AlphaIndex,@Int1,1)			-- substring into alpha string
	select @UCode			=concat(@Ucode,@Char1)					-- add it on T


	--- 2nd char of date
	select @Int1			=cast(substring(@DateC,3,2) as int)		 -- get yy	21
	select @Char1			=substring(@AlphaIndex,@Int1,1)			-- substring into alpha string
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TU

	--- 3rd char of date
	select @Int1			=cast(substring(@DateC,6,2) as int)		 -- get mm	08
	select @Char1			=substring(@AlphaIndex,@Int1,1)			-- substring into alpha string
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUH

	--- 4th char of date
	select @Int1			=cast(substring(@DateC,9,2) as int)		-- get dd	22
	select @Char1			=substring(@AlphaIndex,@Int1,1)			-- substring into alpha string
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUHV


	--- 5th char of date
	select @Int1			=cast(substring(@DateC,12,2) as int)	-- get hh	11
	select @Char1			=substring(@AlphaIndex,@Int1,1)			-- substring into alpha string
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUHVK

	--- 6th char of date
	select @Char1			=substring(@DateC,15,2)					-- get mm	42 since it can be longer than the alpha sting
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUHVK42

	--- 7th char of date
	select @Char1			=substring(@DateC,18,2)					-- get ss	35 since it can be longer than the alpha sting
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUHVK4235
	
	--- 8th char of date
	select @Char1			=substring(@DateC,21,4)					-- get mmmmmmm	37104757 
	select @UCode			=concat(@Ucode,@Char1)					-- add it on TUHVK423537104757

	RETURN  (@UCode) 
	
END
GO

---------------------------------------------------------------------------------------------- GETKeywordID
---------------------------------------------------------------------------------------------- GETKeywordID v1.2
CREATE OR ALTER FUNCTION QWS.[GETKeywordID](	@inCMD					varchar(20),  -- GETID / GETNAME
										@inOrganisationsID		varchar(81),  -- OrganisationsID, '/' + organisation name (up to 80 characters) or login code; GETNAME: the KeywordsID
										@inKCategoryName 		varchar(80) null,
										@inKName				varchar(80) null
 )
RETURNS nvarchar(50)
WITH EXECUTE AS CALLER
AS
--[Owner Rtisan Ltd
--[Name			:	ACE_GETKeywordID
--[Type			:	User Function
--[Purpose		:	Provide ID of given keyword
--[Version 1.2


--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version
--[1.1				01/11/26	Rab / Claude	@inOrganisationsID widened to 81 for 80-character names
--[1.2				01/11/26	Rab / Claude	lookup by ID used an unset @Kname and always returned NULL; organisation found with
--[												GETOrganisationID (ID, /name or login code); tables schema-qualified

BEGIN

	declare		@retValue			varchar(100)

	IF 	@inCMD	=	'GETID'	BEGIN --- return ID for name
		select	@retValue			= KeywordsID
		from	QWS.Keywords
		where	OrganisationsID		=	QWS.GETOrganisationID('GETID', @inOrganisationsID)
		and 	KCategoryName		=	@inKCategoryName
		and		KName				=	@inKName
	END --- return ID for name


	IF 	@inCMD	=	'GETNAME'	BEGIN --- return name for ID
		select	@retValue			= KName
		from	QWS.Keywords
		where	KeywordsID		=	@inOrganisationsID
	END --- return name for ID


	RETURN  (@retValue)
END
GO

---------------------------------------------------------------------------------------------- LoginCode_Prefix
---------------------------------------------------------------------------------------------- 2. prefix and checks
CREATE OR ALTER FUNCTION QWS.LoginCode_Prefix ()
RETURNS varchar(3)
AS
--[Purpose : the product prefix every QwikWins company code starts with (Athena-CE: ACE, QwikWins: QWS, Locus: LOC)
--[Version 1.0  09/11/26  Rab / Claude  Initial release
BEGIN
    RETURN 'QWS';
END
GO

---------------------------------------------------------------------------------------------- LoginCode_Problem
CREATE OR ALTER FUNCTION QWS.LoginCode_Problem (
        @inCode             varchar(20),
        @inOrganisationsID  nvarchar(20) = null     -- the organisation the code is for (null = a new one)
)
RETURNS varchar(200)
AS
--[Purpose : why @inCode cannot be used as a company code; null = it can
--[Version 1.0  09/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @Code varchar(20) = UPPER(TRIM(@inCode)), @Prefix varchar(3) = QWS.LoginCode_Prefix();
    IF ISNULL(@Code, '') = '' RETURN 'A company code is required.';
    IF LEFT(@Code, LEN(@Prefix)) <> @Prefix
        RETURN CONCAT('Company codes start with ', @Prefix, ', for example ', @Prefix, 'FIRM.');
    IF LEN(@Code) < LEN(@Prefix) + 2 OR @Code LIKE '%[^A-Z0-9]%'
        RETURN CONCAT('Company codes are ', @Prefix, ' followed by 2 to ', 20 - LEN(@Prefix), ' letters or digits.');
    IF EXISTS (SELECT 1 FROM QWS.Organisations
               WHERE (oLoginCode = @Code OR oLoginCodeOld = @Code) AND OrganisationsID <> ISNULL(@inOrganisationsID, ''))
        RETURN CONCAT('Company code ', @Code, ' is already used.');
    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- GenerateOrgCode
CREATE OR ALTER FUNCTION QWS.GenerateOrgCode (
        @inName             varchar(80),
        @inOrganisationsID  nvarchar(20) = null
)
RETURNS varchar(20)
AS
--[Owner Rtisan Ltd
--[Name     : QWS.GenerateOrgCode
--[Purpose  : organisation login code: the product prefix + the first 4, 5, 6 ... letters/digits of the name until
--[           unique; then a number
--[Version 1.0  01/11/26  Rab / Claude  Initial release
--[Version 2.0  09/11/26  Rab / Claude  starts with QWS.LoginCode_Prefix(); old codes (oLoginCodeOld) are not reused
BEGIN
    DECLARE @Prefix varchar(3) = QWS.LoginCode_Prefix(), @Clean varchar(80) = '', @c char(1), @i int = 1, @n int, @Code varchar(20);

    WHILE @i <= LEN(@inName) BEGIN
        SET @c = UPPER(SUBSTRING(@inName, @i, 1));
        IF @c LIKE '[A-Z0-9]' SET @Clean += @c;
        SET @i += 1;
    END
    IF LEN(@Clean) < 4 SET @Clean = LEFT(@Clean + 'ORG0', 4);

    SET @n = 4;
    WHILE @n <= LEN(@Clean) AND LEN(@Prefix) + @n <= 20 BEGIN
        SET @Code = @Prefix + LEFT(@Clean, @n);
        IF QWS.LoginCode_Problem(@Code, @inOrganisationsID) IS NULL RETURN @Code;
        SET @n += 1;
    END

    SET @n = 2;
    WHILE 1 = 1 BEGIN
        SET @Code = @Prefix + LEFT(@Clean, 4) + CAST(@n AS varchar(10));
        IF QWS.LoginCode_Problem(@Code, @inOrganisationsID) IS NULL RETURN @Code;
        SET @n += 1;
    END
    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- GenerateUserID
CREATE OR ALTER FUNCTION QWS.GenerateUserID (
        @inOrganisationsID  nvarchar(20),
        @inFirstName        varchar(30),
        @inLastName         varchar(30),
        @inUsersID          nvarchar(20) = null
)
RETURNS nvarchar(60)
AS
--[Owner Rtisan Ltd
--[Name     : QWS.GenerateUserID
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
        IF NOT EXISTS (SELECT 1 FROM QWS.Users  WHERE OrganisationsID = @inOrganisationsID AND uLoginAccount = @Id AND UsersID <> ISNULL(@inUsersID, ''))
           AND NOT EXISTS (SELECT 1 FROM QWS.Logins WHERE OrganisationsID = @inOrganisationsID AND LoginAccount = @Id AND ISNULL(UsersID, '') <> ISNULL(@inUsersID, ''))
            RETURN @Id;
        SET @n += 1;
    END

    -- whole first name used up: number the first-letter form
    SET @n = 2;
    WHILE 1 = 1 BEGIN
        SET @Id = LEFT(LEFT(@First, 1) + @Last, 55) + CAST(@n AS varchar(5));
        IF NOT EXISTS (SELECT 1 FROM QWS.Users  WHERE OrganisationsID = @inOrganisationsID AND uLoginAccount = @Id AND UsersID <> ISNULL(@inUsersID, ''))
           AND NOT EXISTS (SELECT 1 FROM QWS.Logins WHERE OrganisationsID = @inOrganisationsID AND LoginAccount = @Id AND ISNULL(UsersID, '') <> ISNULL(@inUsersID, ''))
            RETURN @Id;
        SET @n += 1;
    END
    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- Password_Hash
-- The secret word is not kept in this script (it is in source control): build_qws.ps1 passes it in from the
-- QWS_PASSWORD_PEPPER environment variable (QwikWins' own secret word, not Athena-CE's). Without it, an existing
-- Password_Hash is left exactly as it is.
DECLARE @Pepper nvarchar(200) = N'$(PasswordPepper)', @sql nvarchar(max);
SET @Pepper = REPLACE(@Pepper, '''', '''''');   -- quoted once more for the literal inside the function
IF @Pepper IN (N'', N'-')
BEGIN
    IF OBJECT_ID('QWS.Password_Hash') IS NULL
        PRINT 'WARNING: Password_Hash not created - set QWS_PASSWORD_PEPPER and run again before any password is set.';
    ELSE
        PRINT 'Password_Hash kept as it is (no secret word supplied).';
END
ELSE
BEGIN
    SET @sql = N'CREATE OR ALTER FUNCTION QWS.Password_Hash (@inPassword nvarchar(128), @inSalt varchar(32))
RETURNS varchar(255)
AS
--[Purpose : salted, keyed SHA2-512 password hash, stored as ''S1$<salt>$<hash>''
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    secret word supplied at build time, not kept in the script
BEGIN
    if @inPassword is null or isnull(@inSalt, '''') = '''' return null
    return ''S1$'' + @inSalt + ''$'' + convert(varchar(128), hashbytes(''SHA2_512'', N''' + @Pepper + ''' + cast(@inSalt as nvarchar(32)) + @inPassword), 2)
END';
    EXEC sp_executesql @sql;
    PRINT 'Password_Hash created with the supplied secret word.';
END
GO

---------------------------------------------------------------------------------------------- Password_Verify
CREATE OR ALTER FUNCTION QWS.Password_Verify (@inPassword nvarchar(128), @inStored varchar(255))
RETURNS bit
AS
--[Purpose : 1 when @inPassword matches the stored hash
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
BEGIN
    declare @Salt varchar(32)
    if @inPassword is null or @inStored not like 'S1$%$%' return 0
    set @Salt = substring(@inStored, 4, charindex('$', @inStored, 4) - 4)
    return case when QWS.Password_Hash(@inPassword, @Salt) = @inStored then 1 else 0 end
END
GO

---------------------------------------------------------------------------------------------- Session_IsPortal
---------------------------------------------------------------------------------------------- helper functions
CREATE OR ALTER FUNCTION QWS.Session_IsPortal()
RETURNS bit
AS
--[Purpose : 1 when the caller is the portal: Session_Resume has run on this connection, or the connection's
--[           Application Name matches the Security / PortalAppName setting
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    IF CAST(SESSION_CONTEXT(N'QWS.Portal') AS int) = 1 RETURN 1;
    IF EXISTS (SELECT 1 FROM QWS.Keywords
               WHERE OrganisationsID = QWS.GETOrganisationID('GETID', '/System') AND kCategoryName = 'Security'
               AND kName = 'PortalAppName' AND kDescription = APP_NAME()) RETURN 1;
    RETURN 0;
END
GO

---------------------------------------------------------------------------------------------- Session_UsersID
CREATE OR ALTER FUNCTION QWS.Session_UsersID() RETURNS nvarchar(20)
AS BEGIN RETURN CAST(SESSION_CONTEXT(N'QWS.UsersID') AS nvarchar(20)); END
GO

---------------------------------------------------------------------------------------------- Session_UserID
CREATE OR ALTER FUNCTION QWS.Session_UserID() RETURNS nvarchar(60)
AS BEGIN RETURN CAST(SESSION_CONTEXT(N'QWS.UserID') AS nvarchar(60)); END
GO

---------------------------------------------------------------------------------------------- Session_OrgOf
---------------------------------------------------------------------------------------------- Session_OrgOf v1.1
CREATE OR ALTER FUNCTION QWS.Session_OrgOf (@inKind varchar(20), @inValue varchar(100))
RETURNS nvarchar(20)
AS
--[Purpose : the organisation an object belongs to (Org = code / ID / '/Name', Login)
--[Version 1.1  01/11/26  Rab / Claude  Library, Purchase, Execution, Notification
--[Version 1.2  09/11/26  Rab / Claude  QwikWins: Org and Login only (the Athena-CE playbook kinds are not here)
BEGIN
    IF @inValue IS NULL RETURN NULL;
    RETURN CASE @inKind
        WHEN 'Org'          THEN QWS.GETOrganisationID('GETID', @inValue)
        WHEN 'Login'        THEN (SELECT OrganisationsID FROM QWS.Logins                 WHERE LoginsID                = @inValue)
    END;
END
GO

---------------------------------------------------------------------------------------------- Session_Check
-- Session_Check v1.1: everything except read-only ('Any') commands is refused while a persona is on
CREATE OR ALTER FUNCTION QWS.Session_Check (@inProc sysname, @inCmd varchar(30), @inTarget nvarchar(20), @inTarget2 nvarchar(20))
RETURNS varchar(400)
AS
--[Purpose : NULL when the portal session may run this command on this organisation's data, else the reason it may not.
--[           Always NULL for non-portal callers (scripts, SSMS, the rebuild).
--[Version 1.1  01/11/26  Rab / Claude  a persona is view-only
BEGIN
    IF QWS.Session_IsPortal() = 0 RETURN NULL;

    DECLARE @Req varchar(20);
    SELECT  TOP 1 @Req = Requirement FROM QWS.Security_Permissions
    WHERE   ProcName = @inProc AND Command IN (@inCmd, '*')
    ORDER   BY CASE WHEN Command = @inCmd THEN 0 ELSE 1 END;
    SET @Req = ISNULL(@Req, 'Deny');

    IF @Req = 'Public' RETURN NULL;
    IF @Req = 'Deny'   RETURN CONCAT(@inProc, ' ', @inCmd, ' is not available from the portal.');

    DECLARE @Org   nvarchar(20) = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20)),
            @Level varchar(10)  = CAST(SESSION_CONTEXT(N'QWS.Level') AS varchar(10)),
            @Role  varchar(50)  = CAST(SESSION_CONTEXT(N'QWS.Role')  AS varchar(50));

    IF @Org IS NULL RETURN 'Please sign in.';
    IF ISNULL(CAST(SESSION_CONTEXT(N'QWS.Persona') AS int), 0) = 1 AND @Req <> 'Any'
        RETURN 'You are viewing as another user, so changes are switched off. Turn on "Show all" or end the persona to make changes.';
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

---------------------------------------------------------------------------------------------- Logins_View
-- one login per user is enforced by Logins_Manage 'CREATE' (a filtered unique index would need QUOTED_IDENTIFIER ON
-- for every session and module that writes to Logins, including the MasterTrigger)

---------------------------------------------------------------------------------------------- view
CREATE OR ALTER VIEW QWS.Logins_View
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
    from        QWS.Logins          l
    join        QWS.Organisations   o   on  o.OrganisationsID = l.OrganisationsID
    left join   QWS.Users           u   on  u.UsersID = l.UsersID
    left join   QWS.Keywords        ku  on  ku.KeywordsID = u.StatusID
    left join   QWS.Keywords        kl  on  kl.KeywordsID = l.StatusID
    left join   QWS.Keywords        kr  on  kr.KeywordsID = u.uRoleID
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

---------------------------------------------------------------------------------------------- Session_NextStage
---------------------------------------------------------------------------------------------- session procedures
-- internal: the next stage for a session (invited users prove their email before setting a password)
CREATE OR ALTER FUNCTION QWS.Session_NextStage (@inLoginsID nvarchar(20), @in2FADone bit)
RETURNS varchar(20)
AS
BEGIN
    DECLARE @HasPwd bit, @PwdExpired bit, @Need2FA bit;
    SELECT @HasPwd = HasPassword, @PwdExpired = PasswordExpired, @Need2FA = TwoFactorRequired
    FROM   QWS.Logins_View WHERE LoginsID = @inLoginsID;
    IF @Need2FA = 1 AND @in2FADone = 1 SET @Need2FA = 0;
    RETURN CASE WHEN @HasPwd = 0 AND @Need2FA = 1 THEN 'TwoFactor'
                WHEN @PwdExpired = 1               THEN 'ChangePassword'
                WHEN @Need2FA = 1                  THEN 'TwoFactor'
                ELSE 'Active' END;
END
GO

---------------------------------------------------------------------------------------------- Org_Descendants
---------------------------------------------------------------------------------------------- 1. tree
CREATE OR ALTER FUNCTION QWS.Org_Descendants (@inOrganisationsID nvarchar(20))
RETURNS TABLE
AS
--[Version 1.0  02/11/26  Rab / Claude  the organisation and everything below it
RETURN
    WITH t AS (
        SELECT OrganisationsID, Depth = 0 FROM QWS.Organisations WHERE OrganisationsID = @inOrganisationsID
        UNION ALL
        SELECT o.OrganisationsID, t.Depth + 1 FROM QWS.Organisations o JOIN t ON o.ParentOrganisationsID = t.OrganisationsID
        WHERE  t.Depth < 50
    )
    SELECT OrganisationsID, Depth FROM t;
GO

---------------------------------------------------------------------------------------------- AdminOrgID / AppAdminOrgID
-- QWS_Admin: the Portal Admins (the whole system). It has no clients below it.
CREATE OR ALTER FUNCTION QWS.AdminOrgID ()
RETURNS nvarchar(20)
AS
--[Version 1.0  11/11/26  Rab / Claude
BEGIN
    RETURN QWS.GETOrganisationID('GETID', '/QWS_Admin');
END
GO
-- the app admin organisation (QwikWins; the System setting Security / AppAdminOrganisation holds its company
-- code): its Org Admins work in every organisation except QWS_Admin and System, and its Users can read them
CREATE OR ALTER FUNCTION QWS.AppAdminOrgID ()
RETURNS nvarchar(20)
AS
--[Version 1.0  11/11/26  Rab / Claude
BEGIN
    DECLARE @Code varchar(80);
    SELECT TOP 1 @Code = k.kDescription FROM QWS.Keywords k
    WHERE  k.OrganisationsID = QWS.GETOrganisationID('GETID', '/System') AND k.kCategoryName = 'Security' AND k.kName = 'AppAdminOrganisation';
    RETURN CASE WHEN NULLIF(TRIM(@Code), '') IS NOT NULL THEN QWS.GETOrganisationID('GETID', TRIM(@Code)) END;
END
GO

---------------------------------------------------------------------------------------------- GetAccessLevel
---------------------------------------------------------------------------------------------- 3. access
CREATE OR ALTER FUNCTION QWS.GetAccessLevel (@inUsersID nvarchar(20), @inOrganisationsID nvarchar(20))
RETURNS varchar(10)
AS
--[Owner Rtisan Ltd
--[Name     : QWS.GetAccessLevel
--[Purpose  : what a user may do in an organisation: Own (their organisation), Full (an organisation below theirs, for
--[           their Org Admins), NULL (nothing)
--[Version 1.1  02/11/26  Rab / Claude  Org Admins have Full access to every organisation below their own
--[Version 1.2  09/11/26  Rab / Claude  QwikWins: no partner grants (Athena-CE only)
--[Version 1.3  11/11/26  Rab / Claude  the app admin organisation (QwikWins): Org Admins Full, Users ReadOnly, in
--[                                     every organisation except QWS_Admin and System
BEGIN
    DECLARE @UserOrg nvarchar(20), @Role varchar(50);

    SELECT  @UserOrg = u.OrganisationsID, @Role = r.kName
    FROM    QWS.Users u JOIN QWS.Keywords k ON k.KeywordsID = u.StatusID
    LEFT JOIN QWS.Keywords r ON r.KeywordsID = u.uRoleID
    WHERE   u.UsersID = @inUsersID AND k.kName = 'Active';
    IF @UserOrg IS NULL RETURN NULL;                      -- unknown or inactive user
    IF @UserOrg = @inOrganisationsID RETURN 'Own';

    IF @UserOrg = QWS.AppAdminOrgID()
       AND EXISTS (SELECT 1 FROM QWS.Organisations WHERE OrganisationsID = @inOrganisationsID AND oName <> 'System')
       AND NOT EXISTS (SELECT 1 FROM QWS.Org_Descendants(QWS.AdminOrgID()) d WHERE d.OrganisationsID = @inOrganisationsID)
        RETURN CASE WHEN @Role IN ('OrgAdmin', 'PortalAdmin') THEN 'Full' ELSE 'ReadOnly' END;

    -- the organisation reports into the user's organisation (at any depth)
    IF @Role IN ('OrgAdmin', 'PortalAdmin')
       AND EXISTS (SELECT 1 FROM QWS.Org_Descendants(@UserOrg) d WHERE d.OrganisationsID = @inOrganisationsID AND d.Depth > 0)
        RETURN 'Full';

    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- Organisations_View
CREATE OR ALTER VIEW QWS.Organisations_View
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
            Users               =   ( select count(*) from QWS.Users  u where u.OrganisationsID = o.OrganisationsID ),
            Admins              =   ( select string_agg(coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName), ', ')
                                      from QWS.Users u join QWS.Keywords kr on kr.KeywordsID = u.uRoleID
                                      where u.OrganisationsID = o.OrganisationsID and kr.kName = 'OrgAdmin' ),
            Groups              =   ( select count(*) from QWS.Groups g where g.OrganisationsID = o.OrganisationsID ),
            Clients             =   ( select count(*) from QWS.Organisations c where c.ParentOrganisationsID = o.OrganisationsID ),
            LoginCode           =   o.oLoginCode
from        QWS.Organisations   o
left join   QWS.Organisations   p   on  p.OrganisationsID = o.ParentOrganisationsID
left join   QWS.Keywords        kt  on  kt.KeywordsID = o.oTypeID
left join   QWS.Keywords        ks  on  ks.KeywordsID = o.StatusID
GO

---------------------------------------------------------------------------------------------- Organisations_Tree_View
CREATE OR ALTER VIEW QWS.Organisations_Tree_View
as
with chain as (
    -- every organisation with each of its ancestors (Up 0 = itself)
    select  o.OrganisationsID, AncestorID = o.OrganisationsID, ParentID = o.ParentOrganisationsID, Up = 0
    from    QWS.Organisations o
    union all
    select  c.OrganisationsID, p.OrganisationsID, p.ParentOrganisationsID, c.Up + 1
    from    chain c join QWS.Organisations p on p.OrganisationsID = c.ParentID
    where   c.Up < 50
),
lvl as (select OrganisationsID, Level = max(Up) from chain group by OrganisationsID)
select      o.OrganisationsID,
            Organisation        =   o.oName,
            LoginCode           =   o.oLoginCode,
            OrgType             =   kt.kName,
            o.ParentOrganisationsID,
            ReportsInto         =   p.oName,
            Level               =   l.Level,
            TopOrganisationsID  =   (select c.AncestorID from chain c where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            AccountOrganisationsID = (select c.AncestorID from chain c where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            Account             =   (select a.oName from chain c join QWS.Organisations a on a.OrganisationsID = c.AncestorID
                                     where c.OrganisationsID = o.OrganisationsID and c.Up = l.Level),
            Path                =   (select string_agg(a.oName, ' > ') within group (order by c.Up desc)
                                     from chain c join QWS.Organisations a on a.OrganisationsID = c.AncestorID
                                     where c.OrganisationsID = o.OrganisationsID),
            Children            =   (select count(*) from QWS.Organisations x where x.ParentOrganisationsID = o.OrganisationsID),
            Descendants         =   (select count(*) - 1 from QWS.Org_Descendants(o.OrganisationsID)),
            Users               =   (select count(*) from QWS.Users u where u.OrganisationsID = o.OrganisationsID),
            -- 11/11/26: the Portal Admins' organisation, and the app admin organisation (QwikWins)
            IsAdminOrg          =   cast(case when o.OrganisationsID = QWS.AdminOrgID() then 1 else 0 end as bit),
            IsAppAdminOrg       =   cast(case when o.OrganisationsID = QWS.AppAdminOrgID() then 1 else 0 end as bit)
from        QWS.Organisations o
join        lvl l on l.OrganisationsID = o.OrganisationsID
left join   QWS.Organisations p  on p.OrganisationsID = o.ParentOrganisationsID
left join   QWS.Keywords      kt on kt.KeywordsID = o.oTypeID
GO

---------------------------------------------------------------------------------------------- Groups_Members_View
---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW QWS.Groups_Members_View
as
select      Organisation    =   o.oName,
            g.OrganisationsID,
            g.GroupsID,
            GroupName       =   g.gName,
            m.UsersID,
            MemberName      =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            u.uEmailAddress,
            RACI            =   m.gmRACI,
            RACIRole        =   case m.gmRACI when 'R' then 'Responsible' when 'A' then 'Accountable'
                                              when 'C' then 'Consulted'   when 'I' then 'Informed' end,
            RACIOrder       =   charindex(m.gmRACI, 'RACI'),
            JobTitle        =   u.uJobTitle,
            UserStatus      =   ks.kName
from        QWS.Groups          g
join        QWS.Organisations   o   on  o.OrganisationsID = g.OrganisationsID
join        QWS.Groups_Members  m   on  m.GroupsID = g.GroupsID
join        QWS.Users           u   on  u.UsersID = m.UsersID
left join   QWS.Keywords        ks  on  ks.KeywordsID = u.StatusID
GO

---------------------------------------------------------------------------------------------- Users_View
---------------------------------------------------------------------------------------------- Users_View with UserID
CREATE OR ALTER VIEW QWS.Users_View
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
                                  from QWS.Groups_Members_View m where m.UsersID = u.UsersID ),
            Role            =   kr.kName,
            UserID          =   u.uLoginAccount
from        QWS.Users           u
join        QWS.Organisations   o   on  o.OrganisationsID = u.OrganisationsID
left join   QWS.Keywords        ks  on  ks.KeywordsID = u.StatusID
left join   QWS.Keywords        kr  on  kr.KeywordsID = u.uRoleID
GO

---------------------------------------------------------------------------------------------- Groups_View
CREATE OR ALTER VIEW QWS.Groups_View
as
select      g.OrganisationsID,
            Organisation        =   o.oName,
            g.GroupsID,
            GroupName           =   g.gName,
            Description         =   g.gDescription,
            Members             =   ( select count(*) from QWS.Groups_Members m where m.GroupsID = g.GroupsID ),
            Responsible         =   ( select string_agg(mv.MemberName, ', ') within group (order by mv.MemberName)
                                      from QWS.Groups_Members_View mv where mv.GroupsID = g.GroupsID and mv.RACI = 'R' ),
            Accountable         =   ( select top 1 mv.MemberName from QWS.Groups_Members_View mv where mv.GroupsID = g.GroupsID and mv.RACI = 'A' ),
            Status              =   ks.kName
from        QWS.Groups          g
join        QWS.Organisations   o   on  o.OrganisationsID = g.OrganisationsID
left join   QWS.Keywords        ks  on  ks.KeywordsID = g.StatusID
GO

---------------------------------------------------------------------------------------------- Sessions_View
CREATE OR ALTER VIEW QWS.Sessions_View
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
from        QWS.Sessions        s
join        QWS.Organisations   o   on  o.OrganisationsID  = s.OrganisationsID
join        QWS.Organisations   ao  on  ao.OrganisationsID = s.ActiveOrganisationsID
join        QWS.Logins          l   on  l.LoginsID = s.LoginsID
join        QWS.Users           u   on  u.UsersID = s.UsersID
GO

---------------------------------------------------------------------------------------------- TaskQ_View
---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW QWS.TaskQ_View
as
select      TaskQID         =   q.ID,
            q.TaskType,
            t.Description,
            Organisation    =   o.oName,
            q.OrganisationsID,
            Status          =   q.tqStatus,
            q.Priority,
            q.RunAfter,
            q.Attempts,
            MaxAttempts     =   t.MaxAttempts,
            q.ScheduleName,
            q.RequestedBy,
            q.Requested,
            q.Started,
            q.Finished,
            WaitSeconds     =   datediff(second, q.Requested, coalesce(q.Started, getdate())),
            RunSeconds      =   datediff(second, q.Started, q.Finished),
            q.Worker,
            q.LastError,
            q.Result,
            q.Payload
from        QWS.TaskQ           q
left join   QWS.TaskQ_Types     t   on  t.TaskType = q.TaskType
left join   QWS.Organisations   o   on  o.OrganisationsID = q.OrganisationsID
GO

---------------------------------------------------------------------------------------------- User_Access_View
CREATE OR ALTER VIEW QWS.User_Access_View
as
--  every organisation a user can work in: their own, and those below it (Org Admins). QwikWins has no partner grants;
--  Expires is kept (always null) so the portal reads the same columns as Athena-CE.
select      u.UsersID,
            UserName            =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            UserID              =   u.uLoginAccount,
            HomeOrganisation    =   ho.oName,
            o.OrganisationsID,
            Organisation        =   o.oName,
            LoginCode           =   o.oLoginCode,
            AccessLevel         =   QWS.GetAccessLevel(u.UsersID, o.OrganisationsID),
            Via                 =   case when o.OrganisationsID = u.OrganisationsID then 'Own organisation'
                                         when u.OrganisationsID = QWS.AppAdminOrgID() then ho.oName + ' admin'
                                         else 'Reports into ' + ho.oName end,
            Expires             =   cast(null as datetime)
from        QWS.Users           u
join        QWS.Organisations   ho  on  ho.OrganisationsID = u.OrganisationsID
join        QWS.Organisations   o   on  o.OrganisationsID in (select d.OrganisationsID from QWS.Org_Descendants(u.OrganisationsID) d)
                                    or  u.OrganisationsID = QWS.AppAdminOrgID()
where       QWS.GetAccessLevel(u.UsersID, o.OrganisationsID) is not null
GO

---------------------------------------------------------------------------------------------- Choices_View
---------------------------------------------------------------------------------------------- base views
CREATE OR ALTER VIEW QWS.Choices_View
as
select      k.KeywordsID,
            k.OrganisationsID,
            Category        =   k.kCategoryName,
            Value           =   k.kName,
            Label           =   coalesce(nullif(k.kDescription, ''), k.kName),
            SortOrder       =   k.kOrder,
            Score           =   k.kSelectedValue,
            RequiresDetail  =   k.kRequiresDetail,
            AppliesTo       =   k.kFieldName,
            Status          =   ks.kName
from        QWS.Keywords k
left join   QWS.Keywords ks on ks.KeywordsID = k.StatusID
where       k.kCategoryName in ('RACI', 'UserRole', 'OrgType', 'DefaultGroup', 'RecordState')
GO

---------------------------------------------------------------------------------------------- Portal_Choices
---------------------------------------------------------------------------------------------- portal views
CREATE OR ALTER VIEW QWS.Portal_Choices as
select * from QWS.Choices_View
where  SESSION_CONTEXT(N'QWS.OrgID') is not null
and    OrganisationsID in (QWS.GETOrganisationID('GETID', '/System'), CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20)))
and    Category <> 'RecordState'
GO

---------------------------------------------------------------------------------------------- Portal_Groups
CREATE OR ALTER VIEW QWS.Portal_Groups            as select * from QWS.Groups_View            where OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Groups_Members
CREATE OR ALTER VIEW QWS.[Portal_Groups_Members] AS SELECT * FROM QWS.[Groups_Members_View] WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- Portal_Header
---------------------------------------------------------------------------------------------- 3. header / footer
CREATE OR ALTER VIEW QWS.Portal_Header
as
--  one row; before sign-in only the branding is filled in
select      ProductName         =   (select top 1 kDescription from QWS.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'ProductName'),
            Tagline             =   (select top 1 kDescription from QWS.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'Tagline'),
            LogoPath            =   coalesce(nullif(ao.oLogoPath, ''),
                                             (select top 1 kDescription from QWS.Keywords b where b.OrganisationsID = s.SysOrg and b.kCategoryName = 'Branding' and b.kName = 'DefaultLogo')),
            ActiveUser          =   nullif(concat(au.uFirstName, ' ', au.uLastName), ' '),
            ActiveUserID        =   cast(SESSION_CONTEXT(N'QWS.UserID') as nvarchar(60)),
            ActiveOrganisation  =   ao.oName,
            ActiveOrganisationType = QWS.KWName(ao.oTypeID),     -- 3 Dec 2026: a Community's members get the shop view (Courses and forms)
            OwnerOrganisation   =   ow.oName,                    -- 3 Dec 2026: the organisation at the top of the active one's tree (e.g. John Elford
            OwnerLogoPath       =   ow.oLogoPath,                --   for his community): its logo sits at the foot of the sidebar
            ActiveRole          =   cast(SESSION_CONTEXT(N'QWS.Role') as varchar(50)),
            AccessLevel         =   cast(SESSION_CONTEXT(N'QWS.Level') as varchar(10)),
            SignedInUser        =   nullif(concat(ru.uFirstName, ' ', ru.uLastName), ' '),
            SignedInUserID      =   cast(SESSION_CONTEXT(N'QWS.RealUserID') as nvarchar(60)),
            SignedInOrganisation =  ho.oName,
            SignedInRole        =   cast(SESSION_CONTEXT(N'QWS.RealRole') as varchar(50)),
            IsPersona           =   cast(isnull(cast(SESSION_CONTEXT(N'QWS.Persona') as int), 0) as bit),
            ShowAll             =   cast(isnull(cast(SESSION_CONTEXT(N'QWS.ShowAll') as int), 0) as bit)
from        (select SysOrg = QWS.GETOrganisationID('GETID', '/System')) s
left join   QWS.Organisations ao on ao.OrganisationsID = cast(SESSION_CONTEXT(N'QWS.OrgID')       as nvarchar(20))
left join   QWS.Users         au on au.UsersID         = cast(SESSION_CONTEXT(N'QWS.UsersID')     as nvarchar(20))
left join   QWS.Users         ru on ru.UsersID         = cast(SESSION_CONTEXT(N'QWS.RealUsersID') as nvarchar(20))
left join   QWS.Organisations ho on ho.OrganisationsID = cast(SESSION_CONTEXT(N'QWS.RealOrgID')   as nvarchar(20))
outer apply (select top 1 r.oName, r.oLogoPath from QWS.Organisations r
             where r.ParentOrganisationsID is null and exists (select 1 from QWS.Org_Descendants(r.OrganisationsID) d where d.OrganisationsID = ao.OrganisationsID)) ow
GO

---------------------------------------------------------------------------------------------- Portal_Logins
CREATE OR ALTER VIEW QWS.[Portal_Logins] AS SELECT * FROM QWS.[Logins_View] WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- Portal_Organisation_Settings
CREATE OR ALTER VIEW QWS.Portal_Organisation_Settings
as
select      o.OrganisationsID, Organisation = o.oName, LoginCode = o.oLoginCode, OrgType = kt.kName,
            ReportsInto = p.oName,
            Address1 = o.oAddress1, Address2 = o.oAddress2, Town = o.oTown, County = o.oCounty, PostCode = o.oPostCode, Country = o.oCountry,
            Email = o.oEmail, Website = o.oWebsite, Notes = o.oNotes, LogoPath = o.oLogoPath,
            PasswordExpiryDays = o.oPasswordExpiryDays, TwoFactorDays = o.oTwoFactorDays, Force2FA = o.oForce2FA
from        QWS.Organisations o
left join   QWS.Organisations p  on p.OrganisationsID = o.ParentOrganisationsID
left join   QWS.Keywords      kt on kt.KeywordsID = o.oTypeID
where       o.OrganisationsID = cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Organisations
CREATE OR ALTER VIEW QWS.[Portal_Organisations] AS SELECT * FROM QWS.[Organisations_View] WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- Portal_Organisations_Tree
---------------------------------------------------------------------------------------------- 4. portal views
-- the organisations the signed-in person can work in (all of them for a Portal Admin), as a tree
CREATE OR ALTER VIEW QWS.Portal_Organisations_Tree
as
select      t.*,
            AccessLevel = case when cast(SESSION_CONTEXT(N'QWS.RealRole') as varchar(50)) = 'PortalAdmin' then 'Full' else a.AccessLevel end,
            Via         = case when cast(SESSION_CONTEXT(N'QWS.RealRole') as varchar(50)) = 'PortalAdmin' then 'Portal Admin' else a.Via end,
            -- the session organisation's clients: those directly below it; for QWS_Admin and the app admin
            -- organisation, every organisation at the top of its own tree (QWS_Admin excepted for the app admins)
            IsClient    = cast(case when t.ParentOrganisationsID = cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20)) then 1
                                    when t.Level = 0 and t.OrganisationsID <> cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20))
                                         and (   cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20)) = QWS.AdminOrgID()
                                              or (cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20)) = QWS.AppAdminOrgID() and t.IsAdminOrg = 0))
                                    then 1 else 0 end as bit)
from        QWS.Organisations_Tree_View t
left join   QWS.User_Access_View a on a.OrganisationsID = t.OrganisationsID
                                   and a.UsersID = cast(SESSION_CONTEXT(N'QWS.RealUsersID') as nvarchar(20))
where       SESSION_CONTEXT(N'QWS.OrgID') is not null
and         t.Organisation <> 'System'
and         (cast(SESSION_CONTEXT(N'QWS.RealRole') as varchar(50)) = 'PortalAdmin' or a.UsersID is not null)
GO

---------------------------------------------------------------------------------------------- Portal_Record_Notes
-- the session organisation's record notes (the journal is newest first)
CREATE OR ALTER VIEW QWS.Portal_Record_Notes
as
select  n.* from (
select  RecordType = 'Organisation', RecordID = OrganisationsID, OrganisationsID, Notes = oNotes, Notes_History = oNotes_History from QWS.Organisations
union all select 'User',       UsersID,                OrganisationsID, Notes, Notes_History from QWS.Users
union all select 'Group',      GroupsID,               OrganisationsID, Notes, Notes_History from QWS.Groups
) n
where   n.OrganisationsID = cast(SESSION_CONTEXT(N'QWS.OrgID') as nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_TaskQ
CREATE OR ALTER VIEW QWS.Portal_TaskQ
as
select * from QWS.TaskQ_View where OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_User_Access
CREATE OR ALTER VIEW QWS.[Portal_User_Access] AS SELECT * FROM QWS.[User_Access_View] WHERE UsersID = CAST(SESSION_CONTEXT(N'QWS.UsersID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- Portal_Users
CREATE OR ALTER VIEW QWS.[Portal_Users] AS SELECT * FROM QWS.[Users_View] WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'QWS.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- CodeStore_Manage
CREATE OR ALTER PROCEDURE QWS.CodeStore_Manage (
	@inCMD							varchar(10),		---  GETID /  GETNAME / ADD / UPDATE
	@inOrganisationsID				varchar(20)			NULL,
	@inCSCategory					varchar(50)			NULL,
	@inCSName						varchar(80)			NULL,
	@inCSVersion					real				NULL,
	@inStatusID						varchar(20)			NULL,
	@inCSDescription				varchar(100)		null,
	@inCSCodeString					varchar(max)		null,
	@outCSCodeString				varchar(max)		OUT	
)
as

---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('CodeStore_Manage', @inCMD, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

declare			@CMD							varchar(10),		--- ADD / UPDATE / GETID /  GETNAME 
				@OrganisationsID				varchar(20),
				@CSCategory						varchar(50),
				@CSName							varchar(80),

				@CSVersion						real,
				@StatusID						varchar(20),
				@CSDescription					nvarchar(100),
				@CSCodeString					nvarchar(max),

				@resCode						int,
				@resText						nvarchar(max)



select		@CMD							=		@inCMD,		--- GETID /  GETNAME / ADD / UPDATE
			@OrganisationsID				=		@inOrganisationsID,
			@CSCategory						=		@inCSCategory,
			@CSName							=		@inCSName,

			@CSVersion						=		@inCSVersion,
			@StatusID						=		@inStatusID,
			@CSDescription					=		@inCSDescription,
			@CSCodeString					=		@inCSCodeString,
			@resCode						=		null,
			@outCSCodeString				=		null,
			@resText						=		null

if @OrganisationsID	=	'/System' select	@OrganisationsID=QWS.GETOrganisationID('GETID','/System') --- allow org name lookup


if @StatusID is null select	@StatusID = QWS.GETKeywordID('GETID','/System', 'RecordState', 'Active')

if @CSVersion is null	select	@CSVersion = MAX(CSVersion) 
						from	QWS.CodeStore 
						where	OrganisationsID		=		@OrganisationsID
						and		CSCategory			=		@CSCategory
						and		CSName				=		@CSName
						and		StatusID			=		@StatusID


if @CMD	=	'GETID' BEGIN ---GET the ID for record

	select	@outCSCodeString = CodeStoreID
	from	QWS.CodeStore 
	where	OrganisationsID		=		@OrganisationsID
	and		CSCategory			=		@CSCategory
	and		CSName				=		@CSName
	and		CSVersion			=		@CSVersion
END ---GET the ID for record

if @CMD	=	'GETNAME' BEGIN ---GET the NAME for record

	select	@outCSCodeString = CSName
	from	QWS.CodeStore 
	where	CodeStoreID		=		@OrganisationsID

END	---GET the NAME for record	

if @CMD	=	'GETCODE' BEGIN ---GET the CODE for record

	select	@outCSCodeString = CSCodeString
	from	QWS.CodeStore 
	where	OrganisationsID		=		@OrganisationsID
	and		CSCategory			=		@CSCategory
	and		CSName				=		@CSName
	and		CSVersion			=		@CSVersion

END ---GET the CODE for record


if @CMD	=	'ADD' BEGIN ---GET the CODE for record

	insert into QWS.CodeStore (	OrganisationsID, StatusID,		CSCategory,		CSName,		CSVersion,	CSDescription,	CSCodeString,	Created,	CreatedBy)
	select						 @OrganisationsID,	@StatusID,		@CSCategory,	@CSName,	@CSVersion,	@CSDescription,	@CSCodeString,	GETDATE(),	'System'

	--select * from ACE_CodeStore

END ---GET the CODE for record


if @CMD	=	'UPDATE' BEGIN ---UPDATE the CODE for record
	
	update		QWS.CodeStore
	set			OrganisationsID		=	@OrganisationsID,
				StatusID			=	@StatusID,
				CSCategory			=	@CSCategory,
				CSName				=	@CSName,
				CSVersion			=	@CSVersion,
				CSDescription		=	@CSDescription,
				CSCodeString		=	@CSCodeString,
				Modified			=	GETDATE(),
				ModifiedBy			=	'System'
	where	OrganisationsID		=		@OrganisationsID
	and		CSCategory			=		@CSCategory
	and		CSName				=		@CSName
	and		CSVersion			=		@CSVersion

	--select * from QWS.CodeStore

END ---UPDATE the CODE for record
GO

---------------------------------------------------------------------------------------------- Keywords_Manage
---------------------------------------------------------------------------------------------- Keywords_Manage
CREATE OR ALTER PROCEDURE QWS.Keywords_Manage (
        @inCmd              varchar(20),            -- SETCHOICE | LIST
        @inCategory         varchar(50),
        @inName             varchar(50)  = null,
        @inNewName          varchar(50)  = null,    -- rename (ResponseSet_ lists only)
        @inDescription      varchar(50)  = null,
        @inOrder            int          = null,
        @inValue            real         = null,    -- score / value
        @inClearValue       bit          = 0,       -- 1 = set the value to NULL (e.g. not scored)
        @inRequiresDetail   bit          = null,
        @inBy               varchar(20)  = 'System'
)
as
--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on
declare @SecError varchar(400) = QWS.Session_Check('Keywords_Manage', @inCmd, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = left(QWS.Session_UserID(), 20)

declare @SysOrg nvarchar(20) = QWS.GETOrganisationID('GETID', '/System'), @KeyID nvarchar(20), @IsAnswer bit,
        @Now datetime = getdate(), @Linked int = 0, @Added int = 0

if @inCmd not in ('SETCHOICE', 'LIST') BEGIN raiserror('Unknown command %s - use SETCHOICE or LIST.', 16, 1, @inCmd); return 1; END
set @IsAnswer = case when @inCategory like 'ResponseSet[_]%' then 1 else 0 end

if @inCmd = 'SETCHOICE' BEGIN
    if isnull(trim(@inName), '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
    if @inNewName is not null and @IsAnswer = 0 BEGIN
        raiserror('Only ResponseSet_ choices can be renamed - other lists'' values are used by the system.', 16, 1); return 1;
    END
    if @inNewName is not null and exists (select 1 from QWS.Keywords where OrganisationsID = @SysOrg and kCategoryName like 'ResponseSet[_]%' and kName = trim(@inNewName)) BEGIN
        raiserror('Answer text "%s" is already used.', 16, 1, @inNewName); return 1;
    END

    select @KeyID = KeywordsID from QWS.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory and kName = trim(@inName)

    BEGIN TRAN
    if @KeyID is null BEGIN
        if @IsAnswer = 1 and exists (select 1 from QWS.Keywords where OrganisationsID = @SysOrg and kCategoryName like 'ResponseSet[_]%' and kName = trim(@inName)) BEGIN
            rollback; raiserror('Answer text "%s" is already used in another response set.', 16, 1, @inName); return 1;
        END
        insert into QWS.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, kRequiresDetail, Created, CreatedBy)
        values (@SysOrg, QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
                case when @IsAnswer = 1 then 'Questions_Responses.pbqrResponse' end, @inCategory, trim(@inName), @inDescription,
                isnull(@inOrder, (select isnull(max(kOrder), 0) + 1 from QWS.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory)),
                case when @inClearValue = 1 then null else @inValue end, @inRequiresDetail, @Now, @inBy)
        select @KeyID = KeywordsID from QWS.Keywords where OrganisationsID = @SysOrg and kCategoryName = @inCategory and kName = trim(@inName)
    END
    ELSE BEGIN
        update  QWS.Keywords
        set     kName           =   coalesce(nullif(trim(@inNewName), ''), kName),
                kDescription    =   coalesce(@inDescription, kDescription),
                kOrder          =   coalesce(@inOrder, kOrder),
                kSelectedValue  =   case when @inClearValue = 1 then null else coalesce(@inValue, kSelectedValue) end,
                kRequiresDetail =   coalesce(@inRequiresDetail, kRequiresDetail),
                Modified = @Now, ModifiedBy = @inBy
        where   KeywordsID = @KeyID
    END
    -- (Athena-CE also copies answer choices into its playbook questions here; QwikWins has no playbooks)
    COMMIT

    select  KeywordsID, Category = kCategoryName, Value = kName, Label = kDescription, SortOrder = kOrder,
            Score = kSelectedValue, RequiresDetail = kRequiresDetail, AnswersUpdated = @Linked, AnswersAdded = @Added
    from    QWS.Keywords where KeywordsID = @KeyID
    return 0
END

-- LIST
select  KeywordsID, Category = kCategoryName, Value = kName, Label = kDescription, SortOrder = kOrder,
        Score = kSelectedValue, RequiresDetail = kRequiresDetail
from    QWS.Keywords
where   OrganisationsID = @SysOrg and kCategoryName = @inCategory
order by kOrder, kName
return 0
GO

---------------------------------------------------------------------------------------------- Directory_Resolve
CREATE OR ALTER PROCEDURE QWS.Directory_Resolve (@inCode varchar(81))
as
--[Purpose : sign-in step 0 - which schema holds the organisation with this company code (no row = unknown code)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              09/11/26    Rab / Claude    also accepts the previous code (oLoginCodeOld); returns the current one
set nocount on
declare @Code varchar(81) = upper(trim(@inCode))
select  top 1 LoginCode = o.oLoginCode, Organisation = o.oName, SchemaName = isnull(nullif(o.oSchemaName, ''), 'QWS')
from    QWS.Organisations o join QWS.Keywords k on k.KeywordsID = o.StatusID
where   (o.oLoginCode = @Code or o.oLoginCodeOld = @Code) and k.kName = 'Active'
order by case when o.oLoginCode = @Code then 0 else 1 end
return 0
GO

---------------------------------------------------------------------------------------------- Organisations_Manage
---------------------------------------------------------------------------------------------- 4. procedures that set codes
CREATE OR ALTER PROCEDURE QWS.Organisations_Manage (
        @inCmd          varchar(20),            -- ADD | SETPARENT
        @inName         varchar(100)  = null,   -- ADD: organisation name (must be unique)
        @inOrg          varchar(100)  = null,   -- SETPARENT: OrganisationsID or '/Name'
        @inType         varchar(50)   = 'Customer',
        @inParent       varchar(100)  = null,   -- OrganisationsID or '/Name'; SETPARENT: '' clears
        @inSchema       varchar(20)   = 'QWS',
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
    exec QWS.Organisations_Manage 'ADD', @inName = 'Example Ltd', @inType = 'Customer', @inParent = '/The Firm Ltd'
    exec QWS.Organisations_Manage 'SETPARENT', @inOrg = '/Example Ltd', @inParent = ''
    exec QWS.Organisations_Manage 'SETCODE',   @inOrg = '/Example Ltd', @inCode = 'EXAMPLE'
    select * from QWS.Organisations_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    oLoginCode: generated on ADD (GenerateOrgCode) or given with @inCode; SETCODE
--[1.2              09/11/26    Rab / Claude    codes start with the product prefix (ACE) and may not reuse another organisation's old code


---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Organisations_Manage', @inCmd, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = left(QWS.Session_UserID(), 20)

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
declare @CodeError varchar(200) = case when @Code is not null then QWS.LoginCode_Problem(@Code, QWS.GETOrganisationID('GETID', @inOrg)) end
if @CodeError is not null BEGIN raiserror('%s', 16, 1, @CodeError); return 1; END

if isnull(@inParent, '') <> '' BEGIN
    select @ParentID = QWS.GETOrganisationID('GETID', @inParent)
    if @ParentID is null BEGIN raiserror('Parent organisation %s not found.', 16, 1, @inParent); return 1; END
END

---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    set @inName = trim(@inName)
    if isnull(@inName, '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
    declare @NameLen int = len(@inName)
    if @NameLen > 80 BEGIN raiserror('Organisation names can be at most 80 characters (this one is %d).', 16, 1, @NameLen); return 1; END
    if exists (select 1 from QWS.Organisations where oName = @inName) BEGIN
        raiserror('An organisation called "%s" already exists.', 16, 1, @inName); return 1;
    END
    select @TypeID = QWS.GETKeywordID('GETID', '/System', 'OrgType', @inType)
    if @TypeID is null BEGIN raiserror('Organisation type %s not found - use Customer, Partner or Admin.', 16, 1, @inType); return 1; END

    BEGIN TRAN
        insert into QWS.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry,
                                       oEmail, oWebsite, oNotes, ParentOrganisationsID, oLoginCode, Created, CreatedBy)
        values (QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inName, @inSchema, @TypeID,
                isnull(nullif(trim(@inAddress1), ''), 'TBC'), isnull(nullif(trim(@inPostCode), ''), 'TBC'), @inCountry,
                @inEmail, @inWebsite, @inNotes, @ParentID, coalesce(@Code, QWS.GenerateOrgCode(@inName, null)), @Now, @inBy)

        select @OrgID = OrganisationsID from QWS.Organisations where oName = @inName

        -- default groups
        insert into QWS.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select  k.StatusID, @OrgID, k.kName, k.kDescription, @Now, @inBy
        from    QWS.Keywords k
        where   k.OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'DefaultGroup'
        order by k.kOrder
    COMMIT
END

---------------------------------------------------------------------------------------------- SETPARENT
if @inCmd = 'SETPARENT' BEGIN
    select @OrgID = QWS.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END

    -- refuse cycles: walk up from the new parent and make sure we never reach this organisation
    set @Walk = @ParentID
    while @Walk is not null and @Depth < 50 BEGIN
        if @Walk = @OrgID BEGIN raiserror('That parent would make %s its own ancestor.', 16, 1, @inOrg); return 1; END
        select @Walk = ParentOrganisationsID from QWS.Organisations where OrganisationsID = @Walk
        set @Depth += 1
    END

    update  QWS.Organisations
    set     ParentOrganisationsID = @ParentID, Modified = @Now, ModifiedBy = @inBy
    where   OrganisationsID = @OrgID and isnull(ParentOrganisationsID, '') <> isnull(@ParentID, '')
END

---------------------------------------------------------------------------------------------- SETCODE
if @inCmd = 'SETCODE' BEGIN
    select @OrgID = QWS.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    if @Code is null BEGIN raiserror('@inCode is required.', 16, 1); return 1; END
    -- the code being replaced keeps working at sign-in until oLoginCodeOld is cleared
    update QWS.Organisations set oLoginCodeOld = case when oLoginCode <> @Code then oLoginCode else oLoginCodeOld end,
                                 oLoginCode = @Code, Modified = @Now, ModifiedBy = @inBy
    where  OrganisationsID = @OrgID and isnull(oLoginCode, '') <> @Code
END

select * from QWS.Organisations_View where OrganisationsID = @OrgID
return 0
GO

---------------------------------------------------------------------------------------------- Organisations_Edit
CREATE OR ALTER PROCEDURE QWS.Organisations_Edit (
        @inCmd          varchar(20),                -- ADDCHILD | UPDATE
        @inOrg          varchar(100),               -- ADDCHILD: the parent; UPDATE: the organisation (code, ID or /Name)
        @inName         varchar(100)  = null,
        @inAddress1     varchar(150)  = null,
        @inAddress2     varchar(150)  = null,
        @inTown         varchar(150)  = null,
        @inCounty       varchar(100)  = null,
        @inPostCode     varchar(50)   = null,
        @inCountry      varchar(100)  = null,
        @inEmail        varchar(100)  = null,
        @inWebsite      varchar(100)  = null,
        @inNotes        varchar(2000) = null,
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : Org Admins add organisations below their own and keep their organisation's details up to date
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Organisations_Edit', @inCmd, QWS.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'QWS.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @Org nvarchar(20) = QWS.GETOrganisationID('GETID', @inOrg), @New nvarchar(20), @Now datetime = getdate()
if @inCmd not in ('ADDCHILD', 'UPDATE') BEGIN raiserror('Unknown command %s - use ADDCHILD or UPDATE.', 16, 1, @inCmd); return 1; END
if @Org is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
set @inName = nullif(trim(@inName), '')
if len(@inName) > 80 BEGIN raiserror('An organisation name can be up to 80 characters.', 16, 1); return 1; END
if @inEmail is not null and nullif(trim(@inEmail), '') is not null
   and (trim(@inEmail) not like '%_@_%._%' or trim(@inEmail) like '% %') BEGIN
    raiserror('"%s" is not a valid email address.', 16, 1, @inEmail); return 1;
END

if @inCmd = 'ADDCHILD' BEGIN
    if @inName is null BEGIN raiserror('Give the organisation a name.', 16, 1); return 1; END
    -- 11/11/26: QWS_Admin has no clients; a client added by the app admin organisation is its own organisation
    if @Org = QWS.AdminOrgID() BEGIN raiserror('QWS_Admin has no clients. Add clients under a Wayfinder organisation.', 16, 1); return 1; END
    if exists (select 1 from QWS.Organisations where oName = @inName) BEGIN raiserror('There is already an organisation called "%s".', 16, 1, @inName); return 1; END
    BEGIN TRAN
        insert into QWS.Organisations (StatusID, oName, oSchemaName, oTypeID, ParentOrganisationsID, oAddress1, oAddress2, oTown, oCounty,
                                       oPostCode, oCountry, oEmail, oWebsite, oNotes, Created, CreatedBy)
        select  QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inName, p.oSchemaName,
                QWS.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'),
                case when p.OrganisationsID = QWS.AppAdminOrgID() then null else p.OrganisationsID end,
                coalesce(nullif(trim(@inAddress1), ''), 'TBC'), nullif(trim(@inAddress2), ''), nullif(trim(@inTown), ''), nullif(trim(@inCounty), ''),
                coalesce(nullif(trim(@inPostCode), ''), 'TBC'), coalesce(nullif(trim(@inCountry), ''), p.oCountry, 'United Kingdom'),
                nullif(trim(@inEmail), ''), nullif(trim(@inWebsite), ''), nullif(trim(@inNotes), ''), @Now, left(@inBy, 20)
        from    QWS.Organisations p where p.OrganisationsID = @Org
        set @New = QWS.GETOrganisationID('GETID', '/' + @inName)
        update QWS.Organisations set oLoginCode = QWS.GenerateOrgCode(oName, OrganisationsID) where OrganisationsID = @New and oLoginCode is null
        insert into QWS.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select  k.StatusID, @New, k.kName, k.kDescription, @Now, left(@inBy, 20)
        from    QWS.Keywords k
        where   k.OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'DefaultGroup'
        order   by k.kOrder
    COMMIT
    select * from QWS.Organisations_Tree_View where OrganisationsID = @New
    return 0
END

-- UPDATE: only what is given; empty text clears an optional field
if @inName is not null and exists (select 1 from QWS.Organisations where oName = @inName and OrganisationsID <> @Org) BEGIN
    raiserror('There is already an organisation called "%s".', 16, 1, @inName); return 1;
END
update  QWS.Organisations
set     oName       = coalesce(@inName, oName),
        oAddress1   = case when @inAddress1 is null then oAddress1 else coalesce(nullif(trim(@inAddress1), ''), 'TBC') end,
        oAddress2   = case when @inAddress2 is null then oAddress2 else nullif(trim(@inAddress2), '') end,
        oTown       = case when @inTown     is null then oTown     else nullif(trim(@inTown), '') end,
        oCounty     = case when @inCounty   is null then oCounty   else nullif(trim(@inCounty), '') end,
        oPostCode   = case when @inPostCode is null then oPostCode else coalesce(nullif(trim(@inPostCode), ''), 'TBC') end,
        oCountry    = case when @inCountry  is null then oCountry  else coalesce(nullif(trim(@inCountry), ''), 'United Kingdom') end,
        oEmail      = case when @inEmail    is null then oEmail    else nullif(trim(@inEmail), '') end,
        oWebsite    = case when @inWebsite  is null then oWebsite  else nullif(trim(@inWebsite), '') end,
        oNotes      = case when @inNotes    is null then oNotes    else nullif(trim(@inNotes), '') end,
        Modified    = @Now,
        ModifiedBy  = left(@inBy, 20)
where   OrganisationsID = @Org
select * from QWS.Organisations_Tree_View where OrganisationsID = @Org
return 0
GO

---------------------------------------------------------------------------------------------- Organisations_SetLogo
CREATE OR ALTER PROCEDURE QWS.Organisations_SetLogo (
        @inOrg          varchar(81),            -- code, OrganisationsID or /Name
        @inLogoPath     varchar(500) = null,    -- URL or blob path of the uploaded image; NULL = back to the default logo
        @inBy           varchar(60)  = 'System'
)
as
--[Purpose : set or clear an organisation's logo
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Organisations_SetLogo', 'SET', QWS.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'QWS.UserID') as varchar(60)), @inBy)

set nocount on
declare @Org nvarchar(20) = QWS.GETOrganisationID('GETID', @inOrg)
if @Org is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
if @inLogoPath is not null and @inLogoPath not like 'https://%' and @inLogoPath not like '/%' BEGIN
    raiserror('The logo must be an https:// address or a site path starting with /.', 16, 1); return 1;
END
update QWS.Organisations set oLogoPath = nullif(trim(@inLogoPath), ''), Modified = getdate(), ModifiedBy = left(@inBy, 20)
where  OrganisationsID = @Org
select OrganisationsID, Organisation = oName, LogoPath = oLogoPath from QWS.Organisations where OrganisationsID = @Org
return 0
GO

---------------------------------------------------------------------------------------------- Users_Manage
CREATE OR ALTER PROCEDURE QWS.Users_Manage (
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
    exec QWS.Users_Manage 'ADD', '/ACEDemo', @inFirstName = 'Billy', @inLastName = 'Jones',
                                 @inEmail = 'billy.jones@acedemo.example', @inJobTitle = 'Chief Financial Officer', @inRole = 'User'
    exec QWS.Users_Manage 'UPDATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example', @inJobTitle = 'Finance Director'
    exec QWS.Users_Manage 'DEACTIVATE', '/ACEDemo', @inUser = 'billy.jones@acedemo.example'
    select * from QWS.Users_View where Organisation = 'ACEDemo'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    @inRole (UserRole keyword); PortalAdmin only in AthenaCE / System
--[1.2              09/11/26    Rab / Claude    QwikWins: PortalAdmin only in QWS_Admin / System
--[1.2              01/11/26    Rab / Claude    changing the email clears the login's last 2FA (next sign-in confirms the new address)
--[1.3              01/11/26    Rab / Claude    ADD assigns the standard user ID (QWS.GenerateUserID) to uLoginAccount


---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Users_Manage', @inCmd, QWS.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = left(QWS.Session_UserID(), 20)

set nocount on
set xact_abort on

declare     @OrgID      varchar(20)     =   QWS.GETOrganisationID('GETID', @inOrg),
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
    select @RoleID = QWS.GETKeywordID('GETID', '/System', 'UserRole', isnull(@inRole, 'User'))
    if @RoleID is null BEGIN raiserror('Role %s not found - use PortalAdmin, OrgAdmin or User.', 16, 1, @inRole); return 1; END
    if isnull(@inRole, 'User') = 'PortalAdmin'
       and @OrgID not in (QWS.GETOrganisationID('GETID', '/QWS_Admin'), QWS.GETOrganisationID('GETID', '/System')) BEGIN
        raiserror('PortalAdmin can only be given to users of QWS_Admin.', 16, 1); return 1;
    END
END

if @inCmd <> 'ADD' BEGIN
    select  @UserID = UsersID
    from    QWS.Users
    where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
END

---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    if @inFirstName is null or @inLastName is null or @inEmail is null BEGIN
        raiserror('ADD needs @inFirstName, @inLastName and @inEmail.', 16, 1); return 1;
    END
    if exists (select 1 from QWS.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    if @inUserCode is not null BEGIN
        if exists (select 1 from QWS.Users where OrganisationsID = @OrgID and uUserCode = @inUserCode) BEGIN
            raiserror('User code %s is already used in this organisation.', 16, 1, @inUserCode); return 1;
        END
        set @Code = @inUserCode
    END
    ELSE BEGIN
        set @Code = upper(left(@inFirstName, 1) + isnull(left(nullif(@inMiddleName, ''), 1), '') + left(@inLastName, 1))
        while exists (select 1 from QWS.Users where OrganisationsID = @OrgID
                      and uUserCode = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end)
            set @n += 1
        set @Code = @Code + case when @n = 1 then '' else cast(@n as varchar(10)) end
    END

    insert into QWS.Users (StatusID, OrganisationsID, uFirstName, uMiddleName, uLastName, uUserCode, uEmailAddress,
                           uFullName, uJobTitle, uRoleID, uLoginAccount, Created, CreatedBy)
    values (QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @inFirstName, nullif(@inMiddleName, ''), @inLastName,
            @Code, @inEmail,
            @inFirstName + isnull(' ' + nullif(@inMiddleName, ''), '') + ' ' + @inLastName,
            nullif(@inJobTitle, ''), @RoleID, QWS.GenerateUserID(@OrgID, @inFirstName, @inLastName, null), @Now, @inBy)

    select @UserID = UsersID from QWS.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail
END

---------------------------------------------------------------------------------------------- UPDATE
else if @inCmd = 'UPDATE' BEGIN
    if @inEmail is not null and exists (select 1 from QWS.Users where OrganisationsID = @OrgID and uEmailAddress = @inEmail and UsersID <> @UserID) BEGIN
        raiserror('%s is already a user in this organisation.', 16, 1, @inEmail); return 1;
    END

    declare @OldEmail varchar(60) = (select uEmailAddress from QWS.Users where UsersID = @UserID)

    update  QWS.Users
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
        update  QWS.Logins
        set     LoginLast2FA = null, Login2FACodeHash = null, Login2FACodeExpires = null, Modified = @Now, ModifiedBy = @inBy
        where   UsersID = @UserID

    update  QWS.Users
    set     uFullName = uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
    where   UsersID = @UserID
    and     isnull(uFullName, '') <> uFirstName + isnull(' ' + uMiddleName, '') + ' ' + uLastName
END

---------------------------------------------------------------------------------------------- DEACTIVATE / ACTIVATE
else if @inCmd in ('DEACTIVATE', 'ACTIVATE') BEGIN
    update  QWS.Users
    set     StatusID    =   QWS.GETKeywordID('GETID', '/System', 'RecordState', case @inCmd when 'ACTIVATE' then 'Active' else 'Inactive' end),
            Modified    =   @Now,
            ModifiedBy  =   @inBy
    where   UsersID = @UserID
END

else BEGIN
    raiserror('Unknown command %s - use ADD, UPDATE, DEACTIVATE or ACTIVATE.', 16, 1, @inCmd); return 1;
END

select * from QWS.Users_View where UsersID = @UserID
return 0
GO

---------------------------------------------------------------------------------------------- Password_New
CREATE OR ALTER PROCEDURE QWS.Password_New (@inPassword nvarchar(128), @outHash varchar(255) output)
as
--[Purpose : check the password rules and return a new salted hash
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Min int = isnull((select top 1 kSelectedValue from QWS.Keywords
                           where OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'PasswordMinLength'), 10)
set @outHash = null
if len(isnull(@inPassword, '')) < @Min BEGIN raiserror('The password must be at least %d characters.', 16, 1, @Min); return 1; END
set @outHash = QWS.Password_Hash(@inPassword, convert(varchar(32), crypt_gen_random(16), 2))
return 0
GO

---------------------------------------------------------------------------------------------- Logins_Manage
CREATE OR ALTER PROCEDURE QWS.Logins_Manage (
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
    exec QWS.Logins_Manage 'CREATE',        @inOrg = '/The Firm Ltd', @inUser = 'gavin@abc.com'      -- user ID gwhatrup
    exec QWS.Logins_Manage 'GETCREDENTIAL', @inOrg = 'THEF', @inLoginAccount = 'gwhatrup'
    exec QWS.Logins_Manage 'LOGINRESULT',   @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup', @inSuccess = 1
    exec QWS.Logins_Manage 'START2FA',      @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup'
    exec QWS.Logins_Manage 'VERIFY2FA',     @inOrg = '/The Firm Ltd', @inLoginAccount = 'gwhatrup', @inCode = '123456'
    exec QWS.Logins_Manage 'ORGSETTINGS',   @inOrg = '/The Firm Ltd', @inPwdDays = 90, @in2FADays = 30, @inFlag = 0
    select * from QWS.Logins_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    CREATE: @inLoginAccount optional - uses the user's standard user ID (GenerateUserID)
--[1.2              01/11/26    Rab / Claude    @inOrg also accepts the organisation login code (sign-in = code + user ID + password)


---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Logins_Manage', @inCmd,
        coalesce(QWS.Session_OrgOf('Org', @inOrg), QWS.Session_OrgOf('Login', @inLoginsID)), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 and QWS.Session_UserID() is not null set @inBy = left(QWS.Session_UserID(), 20)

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

if @inOrg is not null select @OrgID = QWS.GETOrganisationID('GETID', @inOrg)
if @OrgID is null and @inOrg is not null select @OrgID = OrganisationsID from QWS.Organisations where oLoginCode = upper(trim(@inOrg))

---------------------------------------------------------------------------------------------- ORGSETTINGS
if @inCmd = 'ORGSETTINGS' BEGIN
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    if @inPwdDays < 0 or @in2FADays < 1 BEGIN raiserror('Password days must be 0 or more (0 = never) and 2FA days 1 or more.', 16, 1); return 1; END
    update  QWS.Organisations
    set     oPasswordExpiryDays = coalesce(@inPwdDays, oPasswordExpiryDays),
            oTwoFactorDays      = coalesce(@in2FADays, oTwoFactorDays),
            oForce2FA           = coalesce(@inFlag, oForce2FA),
            Modified = @Now, ModifiedBy = @inBy
    where   OrganisationsID = @OrgID
    select  Organisation = oName, oPasswordExpiryDays, oTwoFactorDays, oForce2FA from QWS.Organisations where OrganisationsID = @OrgID
    return 0
END

---------------------------------------------------------------------------------------------- GETCREDENTIAL (never errors: an unknown company or user ID simply returns no row)
if @inCmd = 'GETCREDENTIAL' BEGIN
    select  v.LoginsID, l.LoginPwdHash, v.IsActive, v.IsLocked, v.LoginLockedUntil, v.HasPassword
    from    QWS.Logins l join QWS.Logins_View v on v.LoginsID = l.LoginsID
    where   l.OrganisationsID = @OrgID and l.LoginAccount = @inLoginAccount
    return 0
END

---------------------------------------------------------------------------------------------- CREATE
if @inCmd = 'CREATE' BEGIN
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    select @UserID = UsersID from QWS.Users where OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
    if exists (select 1 from QWS.Logins where UsersID = @UserID) BEGIN raiserror('That user already has a login.', 16, 1); return 1; END

    -- user ID: as given, else the user's standard ID, else generate one
    select  @Account = coalesce(lower(nullif(trim(@inLoginAccount), '')), nullif(u.uLoginAccount, ''),
                                QWS.GenerateUserID(@OrgID, u.uFirstName, u.uLastName, u.UsersID))
    from    QWS.Users u where u.UsersID = @UserID
    if len(@Account) < 3 or @Account like '%[^a-z0-9._-]%' BEGIN
        raiserror('User ID must be at least 3 characters: letters, digits, dot, underscore or hyphen (no @ - it is not an email address).', 16, 1); return 1;
    END
    if exists (select 1 from QWS.Logins where OrganisationsID = @OrgID and LoginAccount = @Account)
    or exists (select 1 from QWS.Users  where OrganisationsID = @OrgID and uLoginAccount = @Account and UsersID <> @UserID) BEGIN
        raiserror('User ID %s is already taken in this organisation.', 16, 1, @Account); return 1;
    END

    insert into QWS.Logins (StatusID, OrganisationsID, LoginAccount, UsersID, LoginPwdHash, LoginPwdChanged, LoginMustChangePwd, Created, CreatedBy)
    values (QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @OrgID, @Account, @UserID,
            @inPwdHash, case when @inPwdHash is null then null else @Now end,
            case when @inPwdHash is null then 1 else @inMustChange end, @Now, @inBy)

    select @LoginsID = LoginsID from QWS.Logins where OrganisationsID = @OrgID and LoginAccount = @Account
    update QWS.Users set uLoginAccount = @Account, Modified = @Now, ModifiedBy = @inBy where UsersID = @UserID   -- same user ID on Users
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, 'Created', 'Logins', @LoginsID, case when @inPwdHash is null then 'Invited (no password yet)' else 'Password set' end)

    select * from QWS.Logins_View where LoginsID = @LoginsID
    return 0
END

---------------------------------------------------------------------------------------------- identify the login for every other command
select  @LoginsID = LoginsID, @Account = LoginAccount, @Attempts = Login2FAAttempts
from    QWS.Logins
where   ( @inLoginsID is not null and LoginsID = @inLoginsID )
or      ( @inLoginsID is null and OrganisationsID = @OrgID and LoginAccount = @inLoginAccount )
if @LoginsID is null BEGIN raiserror('Login not found.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- LOGINRESULT
if @inCmd = 'LOGINRESULT' BEGIN
    if @inSuccess is null BEGIN raiserror('@inSuccess (1 or 0) is required.', 16, 1); return 1; END

    if @inSuccess = 1 and exists (select 1 from QWS.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, 'LoginRefused', 'Logins', @LoginsID)
        raiserror('This login is locked or inactive.', 16, 1); return 1;
    END

    if @inSuccess = 1 BEGIN
        update  QWS.Logins set LastLogin = @Now, LoginFailedAttempts = 0, LoginLockedUntil = null where LoginsID = @LoginsID
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, 'LoginSuccess', 'Logins', @LoginsID)

        select  LoginsID, UsersID, OrganisationsID, Organisation, UserName, Role,
                MustChangePassword  =   PasswordExpired,      -- send the user to change their password
                TwoFactorRequired,                            -- send a code (START2FA) before letting them in
                TwoFactorEmail      =   Email,
                PasswordExpiresOn,
                TwoFactorDueOn
        from    QWS.Logins_View where LoginsID = @LoginsID
    END
    ELSE BEGIN
        update  QWS.Logins
        set     LoginFailedAttempts = LoginFailedAttempts + 1,
                LoginLockedUntil    = case when LoginFailedAttempts + 1 >= @MaxFailures then dateadd(minute, @LockMinutes, @Now) else LoginLockedUntil end
        where   LoginsID = @LoginsID
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        select  @Now, 'Logins_Manage', @Account, case when LoginLockedUntil > @Now then 'LoginFailedLocked' else 'LoginFailed' end,
                'Logins', @LoginsID, cast(LoginFailedAttempts as varchar(10)) + ' failed attempt(s)'
        from    QWS.Logins where LoginsID = @LoginsID

        select LoginsID, IsLocked, LoginLockedUntil, LoginFailedAttempts from QWS.Logins_View where LoginsID = @LoginsID
    END
    return 0
END

---------------------------------------------------------------------------------------------- SETPASSWORD
if @inCmd = 'SETPASSWORD' BEGIN
    if isnull(@inPwdHash, '') = '' BEGIN raiserror('@inPwdHash is required (the portal hashes the password).', 16, 1); return 1; END
    update  QWS.Logins
    set     LoginPwdHash = @inPwdHash, LoginPwdChanged = @Now, LoginMustChangePwd = isnull(@inMustChange, 0),
            LoginFailedAttempts = 0, LoginLockedUntil = null, Modified = @Now, ModifiedBy = @inBy
    where   LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, case when @inMustChange = 1 then 'PasswordReset' else 'PasswordChanged' end, 'Logins', @LoginsID, @inBy)
END

---------------------------------------------------------------------------------------------- START2FA
if @inCmd = 'START2FA' BEGIN
    if exists (select 1 from QWS.Logins_View where LoginsID = @LoginsID and (Email is null or IsActive = 0)) BEGIN
        raiserror('No active user with an email address for this login.', 16, 1); return 1;
    END
    set @Code    = right('000000' + cast(abs(cast(crypt_gen_random(4) as int)) % 1000000 as varchar(10)), 6)
    set @Expires = dateadd(minute, @CodeMinutes, @Now)
    update  QWS.Logins
    set     Login2FACodeHash = hashbytes('SHA2_256', @LoginsID + ':' + @Code), Login2FACodeExpires = @Expires, Login2FAAttempts = 0
    where   LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select  @Now, 'Logins_Manage', @Account, '2FASent', 'Logins', @LoginsID, Email from QWS.Logins_View where LoginsID = @LoginsID

    select Email, Code = @Code, ExpiresAt = @Expires from QWS.Logins_View where LoginsID = @LoginsID
    return 0
END

---------------------------------------------------------------------------------------------- VERIFY2FA
if @inCmd = 'VERIFY2FA' BEGIN
    select @Hash = Login2FACodeHash, @Expires = Login2FACodeExpires from QWS.Logins where LoginsID = @LoginsID
    if @Hash is null or @Expires <= @Now or isnull(@Attempts, 0) >= @CodeTries BEGIN
        update QWS.Logins set Login2FACodeHash = null, Login2FACodeExpires = null where LoginsID = @LoginsID
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        values (@Now, 'Logins_Manage', @Account, '2FAFailed', 'Logins', @LoginsID, 'No valid code (expired, used or too many tries)')
        raiserror('The code has expired or been used - request a new one.', 16, 1); return 1;
    END

    if hashbytes('SHA2_256', @LoginsID + ':' + trim(@inCode)) = @Hash BEGIN
        update  QWS.Logins set LoginLast2FA = @Now, Login2FACodeHash = null, Login2FACodeExpires = null, Login2FAAttempts = null
        where   LoginsID = @LoginsID
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
        values (@Now, 'Logins_Manage', @Account, '2FAVerified', 'Logins', @LoginsID)
    END
    ELSE BEGIN
        update QWS.Logins set Login2FAAttempts = isnull(Login2FAAttempts, 0) + 1 where LoginsID = @LoginsID
        insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
        values (@Now, 'Logins_Manage', @Account, '2FAFailed', 'Logins', @LoginsID, 'Wrong code')
        raiserror('That code is not correct.', 16, 1); return 1;
    END
END

---------------------------------------------------------------------------------------------- simple settings
if @inCmd = 'SETFORCE2FA' BEGIN
    if @inFlag is null BEGIN raiserror('@inFlag (1 or 0) is required.', 16, 1); return 1; END
    update QWS.Logins set LoginForce2FA = @inFlag, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
END

if @inCmd = 'SETPWDDAYS' BEGIN
    if @inDays < 0 BEGIN raiserror('@inDays must be 0 or more (0 = never expires, NULL = organisation setting).', 16, 1); return 1; END
    update QWS.Logins set LoginPwdDays = @inDays, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
END

if @inCmd = 'UNLOCK' BEGIN
    update QWS.Logins set LoginFailedAttempts = 0, LoginLockedUntil = null, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Logins_Manage', @Account, 'Unlocked', 'Logins', @LoginsID, @inBy)
END

if @inCmd = 'SETACCOUNT' BEGIN
    declare @NewAccount nvarchar(60) = lower(trim(@inNewLoginAccount))
    if @NewAccount is null or len(@NewAccount) < 3 or @NewAccount like '%[^a-z0-9._-]%' BEGIN
        raiserror('User ID must be at least 3 characters: letters, digits, dot, underscore or hyphen.', 16, 1); return 1;
    END
    if exists (select 1 from QWS.Logins l join QWS.Logins x on x.OrganisationsID = l.OrganisationsID
               where l.LoginsID = @LoginsID and x.LoginAccount = @NewAccount and x.LoginsID <> @LoginsID)
    or exists (select 1 from QWS.Logins l join QWS.Users u on u.OrganisationsID = l.OrganisationsID
               where l.LoginsID = @LoginsID and u.uLoginAccount = @NewAccount and u.UsersID <> isnull(l.UsersID, '')) BEGIN
        raiserror('User ID %s is already taken in this organisation.', 16, 1, @NewAccount); return 1;
    END
    update QWS.Logins set LoginAccount = @NewAccount, Modified = @Now, ModifiedBy = @inBy where LoginsID = @LoginsID
    update u set uLoginAccount = @NewAccount, Modified = @Now, ModifiedBy = @inBy
    from   QWS.Users u join QWS.Logins l on l.UsersID = u.UsersID where l.LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, OldValue, NewValue)
    values (@Now, 'Logins_Manage', @NewAccount, 'UserIDChanged', 'Logins', @LoginsID, @Account, @NewAccount)
END

select * from QWS.Logins_View where LoginsID = @LoginsID
return 0
GO

---------------------------------------------------------------------------------------------- Logins_SetPassword
CREATE OR ALTER PROCEDURE QWS.Logins_SetPassword (
        @inOrg          varchar(81),
        @inLoginAccount nvarchar(60),
        @inPassword     nvarchar(128),
        @inMustChange   bit          = 1,       -- 1 = admin reset: the user must change it at the next sign-in
        @inBy           varchar(20)  = 'System'
)
as
--[Purpose : an administrator sets or resets a password (permission checked by Logins_Manage SETPASSWORD)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Hash varchar(255), @rc int
exec @rc = QWS.Password_New @inPassword, @Hash output
if @rc <> 0 return @rc
exec @rc = QWS.Logins_Manage 'SETPASSWORD', @inOrg = @inOrg, @inLoginAccount = @inLoginAccount, @inPwdHash = @Hash,
                             @inMustChange = @inMustChange, @inBy = @inBy
return @rc
GO

---------------------------------------------------------------------------------------------- Groups_Manage
CREATE OR ALTER PROCEDURE QWS.Groups_Manage (
        @inCmd          varchar(20),
        @inOrg          varchar(100)  = null,   -- OrganisationsID or '/Name'
        @inGroup        varchar(60)   = null,   -- group name or GroupsID
        @inDescription  varchar(400)  = null,
        @inUser         varchar(60)   = null,   -- UsersID or email address
        @inRACI         char(1)       = null,   -- R, A, C or I
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec QWS.Groups_Manage 'SETUPORG',  @inOrg = '/Nova Forge'
    exec QWS.Groups_Manage 'ADDMEMBER', @inOrg = '/Nova Forge', @inGroup = 'Finance', @inUser = 'someone@novaforge.example', @inRACI = 'R'
    select * from QWS.Groups_Members_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    ASSIGNDEFAULTS: reset a collection to each question's default group
--[1.2              09/11/26    Rab / Claude    QwikWins: groups and members only (the Athena-CE question assignment commands are not here)


---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Groups_Manage', @inCmd, QWS.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = left(QWS.Session_UserID(), 20)

set nocount on
set xact_abort on

declare     @OrgID          varchar(20),
            @GroupID        nvarchar(20),
            @GroupName      varchar(60),
            @UserID         nvarchar(20),
            @Active         varchar(20)     =   QWS.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
            @Now            datetime        =   getdate()

---------------------------------------------------------------------------------------------- organisation
if @inCmd in ('SETUPORG', 'ADDGROUP', 'ADDMEMBER', 'REMOVEMEMBER') BEGIN
    select @OrgID = QWS.GETOrganisationID('GETID', @inOrg)
    if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
END
else BEGIN
    raiserror('Unknown command %s - use SETUPORG, ADDGROUP, ADDMEMBER or REMOVEMEMBER.', 16, 1, @inCmd)
    return 1
END

---------------------------------------------------------------------------------------------- group (except SETUPORG / ADDGROUP)
if @inCmd not in ('SETUPORG', 'ADDGROUP') BEGIN
    select  @GroupID = GroupsID, @GroupName = gName
    from    QWS.Groups
    where   OrganisationsID = @OrgID and ( gName = @inGroup or GroupsID = @inGroup )
    if @GroupID is null BEGIN raiserror('Group "%s" not found in this organisation.', 16, 1, @inGroup); return 1; END
END

---------------------------------------------------------------------------------------------- SETUPORG
if @inCmd = 'SETUPORG' BEGIN
    insert into QWS.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
    select  @Active, @OrgID, k.kName, k.kDescription, @Now, @inBy
    from    QWS.Keywords k
    where   k.OrganisationsID = QWS.GETOrganisationID('GETID', '/System')
    and     k.kCategoryName   = 'DefaultGroup'
    and     not exists (select 1 from QWS.Groups g where g.OrganisationsID = @OrgID and g.gName = k.kName)
    order by k.kOrder

    select GroupsID, gName, gDescription from QWS.Groups where OrganisationsID = @OrgID order by ID
END

---------------------------------------------------------------------------------------------- ADDGROUP
if @inCmd = 'ADDGROUP' BEGIN
    if isnull(trim(@inGroup), '') = '' BEGIN raiserror('@inGroup (the new group name) is required.', 16, 1); return 1; END
    if exists (select 1 from QWS.Groups where OrganisationsID = @OrgID and gName = trim(@inGroup)) BEGIN
        raiserror('Group "%s" already exists in this organisation.', 16, 1, @inGroup); return 1;
    END
    insert into QWS.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
    values (@Active, @OrgID, trim(@inGroup), @inDescription, @Now, @inBy)

    select GroupsID, gName, gDescription from QWS.Groups where OrganisationsID = @OrgID and gName = trim(@inGroup)
END

---------------------------------------------------------------------------------------------- ADDMEMBER / REMOVEMEMBER
if @inCmd in ('ADDMEMBER', 'REMOVEMEMBER') BEGIN
    select  @UserID = UsersID
    from    QWS.Users
    where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = @inUser )
    if @UserID is null BEGIN raiserror('User %s not found in this organisation.', 16, 1, @inUser); return 1; END
END

if @inCmd = 'ADDMEMBER' BEGIN
    if @inRACI is null or @inRACI not in ('R','A','C','I') BEGIN raiserror('@inRACI must be R, A, C or I.', 16, 1); return 1; END

    if @inRACI = 'A' and exists (select 1 from QWS.Groups_Members where GroupsID = @GroupID and gmRACI = 'A' and UsersID <> @UserID) BEGIN
        declare @CurrentA varchar(100) = ( select top 1 coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName)
                                           from QWS.Groups_Members m join QWS.Users u on u.UsersID = m.UsersID
                                           where m.GroupsID = @GroupID and m.gmRACI = 'A' )
        raiserror('Group "%s" already has an Accountable member (%s). Change their role first.', 16, 1, @GroupName, @CurrentA)
        return 1
    END

    if exists (select 1 from QWS.Groups_Members where GroupsID = @GroupID and UsersID = @UserID)
        update  QWS.Groups_Members
        set     gmRACI = @inRACI, Modified = @Now, ModifiedBy = @inBy
        where   GroupsID = @GroupID and UsersID = @UserID and gmRACI <> @inRACI
    else
        insert into QWS.Groups_Members (StatusID, OrganisationsID, GroupsID, UsersID, gmRACI, Created, CreatedBy)
        values (@Active, @OrgID, @GroupID, @UserID, @inRACI, @Now, @inBy)

    select * from QWS.Groups_Members_View where GroupsID = @GroupID order by RACIOrder, MemberName
END

if @inCmd = 'REMOVEMEMBER' BEGIN
    delete QWS.Groups_Members where GroupsID = @GroupID and UsersID = @UserID
    if @@rowcount = 0 BEGIN raiserror('User %s is not a member of group "%s".', 16, 1, @inUser, @GroupName); return 1; END

    select * from QWS.Groups_Members_View where GroupsID = @GroupID order by RACIOrder, MemberName
END


return 0
GO

---------------------------------------------------------------------------------------------- Notes_Save
CREATE OR ALTER PROCEDURE QWS.Notes_Save (
        @inRecord       varchar(30),        -- Organisation | User | Group
        @inID           nvarchar(20),       -- the record's ID (e.g. UsersID)
        @inNotes        varchar(2000),      -- the note as it is now; '' clears the Notes field (the journal is kept)
        @inBy           varchar(60) = 'System'
)
as
--[Purpose : save a record's note and, when it has changed, add it to the top of the record's notes journal
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @NotesCol sysname, @HistCol sysname, @Org nvarchar(20), @Old varchar(2000),
        @Found bit = 0, @sql nvarchar(max), @Now datetime = getdate(), @Who nvarchar(200)

select  @Table = t.TableName, @Key = t.KeyName, @NotesCol = t.NotesCol, @HistCol = t.HistCol
from    (values ('Organisation', 'Organisations',        'OrganisationsID',        'oNotes', 'oNotes_History'),
                ('User',         'Users',                'UsersID',                'Notes',  'Notes_History'),
                ('Group',        'Groups',               'GroupsID',               'Notes',  'Notes_History')
        ) t (RecordType, TableName, KeyName, NotesCol, HistCol)
where   t.RecordType = @inRecord
if @Table is null BEGIN raiserror('Notes cannot be kept on %s records.', 16, 1, @inRecord); return 1; END

set @sql = N'select @Org = OrganisationsID, @Old = ' + quotename(@NotesCol) + N', @Found = 1 from QWS.' + quotename(@Table)
         + N' where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Org nvarchar(20) output, @Old varchar(2000) output, @Found bit output',
                   @inID, @Org output, @Old output, @Found output
if @Found = 0 BEGIN raiserror('That %s was not found.', 16, 1, @inRecord); return 1; END

---- security check (QWS.Security_Permissions; portal connections only)
declare @SecError varchar(400) = QWS.Session_Check('Notes_Save', @inRecord, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'QWS.UserID') as varchar(60)), @inBy)

set @inNotes = nullif(trim(replace(@inNotes, char(13) + char(10), char(10))), '')
if isnull(@inNotes, '') = isnull(trim(replace(@Old, char(13) + char(10), char(10))), '') BEGIN
    select Notes = @Old, Saved = cast(0 as bit)     -- nothing changed: no journal entry
    return 0
END

-- who: the person's name and user ID when it comes from the portal, otherwise whoever ran it
select  @Who = u.uFullName + ' (' + u.uLoginAccount + ')'
from    QWS.Users u
where   u.UsersID = cast(SESSION_CONTEXT(N'QWS.UsersID') as nvarchar(20)) and QWS.Session_IsPortal() = 1
set @Who = coalesce(@Who, @inBy)
declare @Header nvarchar(300) = format(@Now, 'dd MMM yyyy HH:mm', 'en-GB') + N' ' + nchar(183) + N' ' + @Who

-- a cleared note changes the Notes field only; a new or changed note goes to the top of the journal
set @sql = N'update QWS.' + quotename(@Table) + N'
    set  ' + quotename(@NotesCol) + N' = @Notes,
         ' + quotename(@HistCol) + N' = case when @Notes is null then ' + quotename(@HistCol) + N'
                  else concat(@Header, char(10), @Notes, char(10), replicate(''-'', 40), char(10), ' + quotename(@HistCol) + N') end,
         Modified = @Now, ModifiedBy = left(@By, 20)
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Notes varchar(2000), @Header nvarchar(300), @Now datetime, @By varchar(60)',
                   @inID, @inNotes, @Header, @Now, @inBy
select Notes = @inNotes, Saved = cast(1 as bit)
return 0
GO

---------------------------------------------------------------------------------------------- Session_PurgeIfDue
-- sign-in no longer purges: it only queues the purge when one is due
CREATE OR ALTER PROCEDURE QWS.Session_PurgeIfDue
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    queues a SessionPurge task instead of running the purge
set nocount on
declare @Hours int, @Last datetime
select  @Hours = isnull(cast(kSelectedValue as int), 24) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionPurgeHours'
select  @Last = max([DateTime]) from QWS.Logins_AuditTrail where Action = 'SessionPurge'
if (@Last is null or dateadd(hour, isnull(@Hours, 24), @Last) <= getdate())
   and not exists (select 1 from QWS.TaskQ where TaskType = 'SessionPurge' and tqStatus in ('Queued', 'Running'))
    insert into QWS.TaskQ (TaskType, Priority, RunAfter, tqStatus, RequestedBy, Requested)
    values ('SessionPurge', 8, getdate(), 'Queued', 'Session_Login', getdate())
return 0
GO

---------------------------------------------------------------------------------------------- Session_Login
CREATE OR ALTER PROCEDURE QWS.Session_Login (
        @inOrg          varchar(81),            -- company code (e.g. OURC)
        @inLoginAccount nvarchar(60),           -- user ID
        @inPasswordOk   bit,                    -- the portal's password check result
        @inClientInfo   varchar(200) = null     -- IP address / browser, kept with the session
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    runs the session purge when it is due (Session_PurgeIfDue)
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @UserID nvarchar(20), @OrgID nvarchar(20), @Now datetime = getdate(),
        @Token varchar(64), @Stage varchar(20), @MaxHours int

exec sp_set_session_context N'QWS.Portal', 1

select  @LoginsID = l.LoginsID, @Account = l.LoginAccount, @UserID = l.UsersID, @OrgID = l.OrganisationsID
from    QWS.Logins l
where   l.OrganisationsID = QWS.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
if @LoginsID is null BEGIN raiserror('Sign-in failed.', 16, 1); return 1; END

if exists (select 1 from QWS.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Login', @Account, 'LoginRefused', 'Logins', @LoginsID, @inClientInfo)
    raiserror('This account is locked or inactive.', 16, 1); return 1;
END

if exists (select 1 from QWS.Logins where LoginsID = @LoginsID and LoginPwdHash is null) BEGIN
    raiserror('This account has no password yet - use account set-up (Session_BeginSetup).', 16, 1); return 1;
END

if isnull(@inPasswordOk, 0) = 0 BEGIN
    update  QWS.Logins
    set     LoginFailedAttempts = LoginFailedAttempts + 1,
            LoginLockedUntil    = case when LoginFailedAttempts + 1 >= 5 then dateadd(minute, 15, @Now) else LoginLockedUntil end
    where   LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select  @Now, 'Session_Login', @Account, case when LoginLockedUntil > @Now then 'LoginFailedLocked' else 'LoginFailed' end,
            'Logins', @LoginsID, concat(LoginFailedAttempts, ' failed attempt(s); ', @inClientInfo)
    from    QWS.Logins where LoginsID = @LoginsID
    raiserror('Sign-in failed.', 16, 1); return 1;
END

update QWS.Logins set LastLogin = @Now, LoginFailedAttempts = 0, LoginLockedUntil = null where LoginsID = @LoginsID

exec QWS.Session_PurgeIfDue   -- housekeeping, at most every Security / SessionPurgeHours

select  @MaxHours = isnull(cast(kSelectedValue as int), 12) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionMaxHours'
set @Token = convert(varchar(64), crypt_gen_random(32), 2)
set @Stage = QWS.Session_NextStage(@LoginsID, 0)

insert into QWS.Sessions (OrganisationsID, UsersID, LoginsID, TokenHash, sStage, ActiveOrganisationsID, AccessLevel,
                          sStarted, sLastSeen, sExpires, sClientInfo)
values (@OrgID, @UserID, @LoginsID, hashbytes('SHA2_256', @Token), @Stage, @OrgID, 'Own',
        @Now, @Now, dateadd(hour, isnull(@MaxHours, 12), @Now), @inClientInfo)
update QWS.Sessions set SessionsID = concat('S', ID) where SessionsID is null and TokenHash = hashbytes('SHA2_256', @Token)

insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_Login', @Account, 'LoginSuccess', 'Logins', @LoginsID, concat('Next: ', @Stage, '; ', @inClientInfo))

select SessionToken = @Token, Stage = @Stage, v.UserName, v.Organisation, v.Role, TwoFactorEmail = v.Email,
       ExpiresAt = dateadd(hour, isnull(@MaxHours, 12), @Now)
from   QWS.Logins_View v where v.LoginsID = @LoginsID
return 0
GO

---------------------------------------------------------------------------------------------- Session_SignIn
---------------------------------------------------------------------------------------------- portal calls
CREATE OR ALTER PROCEDURE QWS.Session_SignIn (
        @inOrg          varchar(81),            -- company code (e.g. OURC)
        @inLoginAccount nvarchar(60),           -- user ID
        @inPassword     nvarchar(128),
        @inClientInfo   varchar(200) = null
)
as
--[Purpose : sign-in with a password: checks it against the stored hash and hands the result to Session_Login
--[          (which counts failures, locks the account and starts the session)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Stored varchar(255), @Ok bit
select  @Stored = l.LoginPwdHash
from    QWS.Logins l
where   l.OrganisationsID = QWS.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
set @Ok = QWS.Password_Verify(@inPassword, @Stored)
exec QWS.Session_Login @inOrg, @inLoginAccount, @inPasswordOk = @Ok, @inClientInfo = @inClientInfo
GO

---------------------------------------------------------------------------------------------- Session_Start2FA
CREATE OR ALTER PROCEDURE QWS.Session_Start2FA (@inToken varchar(64))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @LoginsID nvarchar(20), @Account nvarchar(60), @Code varchar(6), @Expires datetime, @Now datetime = getdate()

exec sp_set_session_context N'QWS.Portal', 1

select  @LoginsID = s.LoginsID from QWS.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'TwoFactor' and s.sEnded is null and s.sExpires > @Now
if @LoginsID is null BEGIN raiserror('No sign-in waiting for a code - please sign in again.', 16, 1); return 1; END
select @Account = LoginAccount from QWS.Logins where LoginsID = @LoginsID

set @Code    = right('000000' + cast(abs(cast(crypt_gen_random(4) as int)) % 1000000 as varchar(10)), 6)
set @Expires = dateadd(minute, 10, @Now)
update  QWS.Logins
set     Login2FACodeHash = hashbytes('SHA2_256', @LoginsID + ':' + @Code), Login2FACodeExpires = @Expires, Login2FAAttempts = 0
where   LoginsID = @LoginsID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
select  @Now, 'Session_Start2FA', @Account, '2FASent', 'Logins', @LoginsID, Email from QWS.Logins_View where LoginsID = @LoginsID

select Email, Code = @Code, ExpiresAt = @Expires from QWS.Logins_View where LoginsID = @LoginsID
return 0
GO

---------------------------------------------------------------------------------------------- Session_Verify2FA
CREATE OR ALTER PROCEDURE QWS.Session_Verify2FA (@inToken varchar(64), @inCode varchar(10))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @LoginsID nvarchar(20), @Account nvarchar(60), @Hash varbinary(32), @Expires datetime,
        @Attempts int, @Stage varchar(20), @Now datetime = getdate()

exec sp_set_session_context N'QWS.Portal', 1

select  @SessionID = s.ID, @LoginsID = s.LoginsID from QWS.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'TwoFactor' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('No sign-in waiting for a code - please sign in again.', 16, 1); return 1; END
select @Account = LoginAccount, @Hash = Login2FACodeHash, @Expires = Login2FACodeExpires, @Attempts = Login2FAAttempts
from   QWS.Logins where LoginsID = @LoginsID

if @Hash is null or @Expires <= @Now or isnull(@Attempts, 0) >= 5 BEGIN
    update QWS.Logins set Login2FACodeHash = null, Login2FACodeExpires = null where LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Verify2FA', @Account, '2FAFailed', 'Logins', @LoginsID, 'No valid code (expired, used or too many tries)')
    raiserror('The code has expired or been used - request a new one.', 16, 1); return 1;
END
if hashbytes('SHA2_256', @LoginsID + ':' + trim(@inCode)) <> @Hash BEGIN
    update QWS.Logins set Login2FAAttempts = isnull(Login2FAAttempts, 0) + 1 where LoginsID = @LoginsID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    values (@Now, 'Session_Verify2FA', @Account, '2FAFailed', 'Logins', @LoginsID, 'Wrong code')
    raiserror('That code is not correct.', 16, 1); return 1;
END

update QWS.Logins set LoginLast2FA = @Now, Login2FACodeHash = null, Login2FACodeExpires = null, Login2FAAttempts = null where LoginsID = @LoginsID
set @Stage = QWS.Session_NextStage(@LoginsID, 1)
update QWS.Sessions set s2FADone = 1, sStage = @Stage, sLastSeen = @Now where ID = @SessionID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_Verify2FA', @Account, '2FAVerified', 'Logins', @LoginsID, concat('Next: ', @Stage))

select Stage = @Stage
return 0
GO

---------------------------------------------------------------------------------------------- Session_BeginSetup
CREATE OR ALTER PROCEDURE QWS.Session_BeginSetup (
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

exec sp_set_session_context N'QWS.Portal', 1

select  @LoginsID = l.LoginsID, @Account = l.LoginAccount, @UserID = l.UsersID, @OrgID = l.OrganisationsID
from    QWS.Logins l
where   l.OrganisationsID = QWS.GETOrganisationID('GETID', @inOrg) and l.LoginAccount = lower(trim(@inLoginAccount))
        and l.LoginPwdHash is null
if @LoginsID is null BEGIN raiserror('Account set-up is not available for this user ID.', 16, 1); return 1; END
if exists (select 1 from QWS.Logins_View where LoginsID = @LoginsID and (IsLocked = 1 or IsActive = 0)) BEGIN
    raiserror('This account is locked or inactive.', 16, 1); return 1;
END

select  @MaxHours = isnull(cast(kSelectedValue as int), 12) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionMaxHours'
set @Token = convert(varchar(64), crypt_gen_random(32), 2)

insert into QWS.Sessions (OrganisationsID, UsersID, LoginsID, TokenHash, sStage, ActiveOrganisationsID, AccessLevel,
                          sStarted, sLastSeen, sExpires, sClientInfo)
values (@OrgID, @UserID, @LoginsID, hashbytes('SHA2_256', @Token), 'TwoFactor', @OrgID, 'Own',
        @Now, @Now, dateadd(hour, isnull(@MaxHours, 12), @Now), @inClientInfo)
update QWS.Sessions set SessionsID = concat('S', ID) where SessionsID is null and TokenHash = hashbytes('SHA2_256', @Token)

insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_BeginSetup', @Account, 'SetupStarted', 'Logins', @LoginsID, @inClientInfo)

select SessionToken = @Token, Stage = 'TwoFactor', v.UserName, v.Organisation, TwoFactorEmail = v.Email
from   QWS.Logins_View v where v.LoginsID = @LoginsID
return 0
GO

---------------------------------------------------------------------------------------------- Session_ChangePassword
CREATE OR ALTER PROCEDURE QWS.Session_ChangePassword (@inToken varchar(64), @inNewPwdHash varchar(255))
as
--[Purpose : the signed-in user sets a new password (required step, or self-service once Active).
--[          For self-service the portal should check the current password first (GETCREDENTIAL).
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @LoginsID nvarchar(20), @Account nvarchar(60), @Done bit, @Stage varchar(20), @Now datetime = getdate()

exec sp_set_session_context N'QWS.Portal', 1

select  @SessionID = s.ID, @LoginsID = s.LoginsID, @Done = s.s2FADone from QWS.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage in ('ChangePassword', 'Active') and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
if isnull(@inNewPwdHash, '') = '' BEGIN raiserror('A new password hash is required.', 16, 1); return 1; END
select @Account = LoginAccount from QWS.Logins where LoginsID = @LoginsID

update  QWS.Logins
set     LoginPwdHash = @inNewPwdHash, LoginPwdChanged = @Now, LoginMustChangePwd = 0, Modified = @Now, ModifiedBy = left(@Account, 20)
where   LoginsID = @LoginsID
set @Stage = case when (select sStage from QWS.Sessions where ID = @SessionID) = 'Active' then 'Active'
                  else QWS.Session_NextStage(@LoginsID, @Done) end
update QWS.Sessions set sStage = @Stage, sLastSeen = @Now where ID = @SessionID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_ChangePassword', @Account, 'PasswordChanged', 'Logins', @LoginsID, concat('Next: ', @Stage))

select Stage = @Stage
return 0
GO

---------------------------------------------------------------------------------------------- Session_SetPassword
CREATE OR ALTER PROCEDURE QWS.Session_SetPassword (
        @inToken            varchar(64),
        @inNewPassword      nvarchar(128),
        @inCurrentPassword  nvarchar(128) = null    -- required once the session is Active
)
as
--[Purpose : the signed-in user sets a new password (required step after sign-in / set-up, or self-service)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @LoginsID nvarchar(20), @Stage varchar(20), @Stored varchar(255), @Hash varchar(255), @rc int

select  @LoginsID = s.LoginsID, @Stage = s.sStage, @Stored = l.LoginPwdHash
from    QWS.Sessions s
join    QWS.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sEnded is null and s.sExpires > getdate()
if @LoginsID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END

if @Stage = 'Active' and QWS.Password_Verify(@inCurrentPassword, @Stored) = 0 BEGIN
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
    select getdate(), 'Session_SetPassword', LoginAccount, 'PasswordChangeRefused', 'Logins', LoginsID, 'current password incorrect'
    from   QWS.Logins where LoginsID = @LoginsID
    raiserror('The current password is incorrect.', 16, 1); return 1;
END
if @Stored is not null and QWS.Password_Verify(@inNewPassword, @Stored) = 1 BEGIN
    raiserror('The new password must be different from the current one.', 16, 1); return 1;
END

exec @rc = QWS.Password_New @inNewPassword, @Hash output
if @rc <> 0 return @rc
exec @rc = QWS.Session_ChangePassword @inToken, @Hash
return @rc
GO

---------------------------------------------------------------------------------------------- Session_Resume
CREATE OR ALTER PROCEDURE QWS.Session_Resume (@inToken varchar(64) = null, @inShowAll bit = 0)
as
--[Purpose : call at the start of every portal request. Marks the connection as the portal and, for a valid Active
--[          session, loads the user, role, active organisation and access level into SESSION_CONTEXT.
--[          With a persona on, the context is the persona's (view-only) unless @inShowAll = 1.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    persona (QWS.Persona, QWS.Real* keys) and @inShowAll
set nocount on
declare @SessionID bigint, @UsersID nvarchar(20), @OrgID nvarchar(20), @Level varchar(10), @LastSeen datetime,
        @Expires datetime, @Stage varchar(20), @Idle int, @Now datetime = getdate(),
        @HomeOrg nvarchar(20), @PUsers nvarchar(20), @POrg nvarchar(20), @RealUsersID nvarchar(20), @RealUserID nvarchar(60),
        @RealRole varchar(50), @IsPersona bit = 0, @ShowAll bit = 0

exec sp_set_session_context N'QWS.Portal',      1
exec sp_set_session_context N'QWS.UsersID',     null
exec sp_set_session_context N'QWS.UserID',      null
exec sp_set_session_context N'QWS.OrgID',       null
exec sp_set_session_context N'QWS.OrgName',     null
exec sp_set_session_context N'QWS.Level',       null
exec sp_set_session_context N'QWS.Role',        null
exec sp_set_session_context N'QWS.Persona',     null
exec sp_set_session_context N'QWS.ShowAll',     null
exec sp_set_session_context N'QWS.RealUsersID', null
exec sp_set_session_context N'QWS.RealUserID',  null
exec sp_set_session_context N'QWS.RealRole',    null
exec sp_set_session_context N'QWS.RealOrgID',   null

if @inToken is null return 0

select  @SessionID = ID, @UsersID = UsersID, @OrgID = ActiveOrganisationsID, @Level = AccessLevel,
        @LastSeen = sLastSeen, @Expires = sExpires, @Stage = sStage
from    QWS.Sessions
where   TokenHash = hashbytes('SHA2_256', @inToken) and sEnded is null
if @SessionID is null return 0

select  @Idle = isnull(cast(kSelectedValue as int), 30) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionIdleMinutes'

if @Expires <= @Now or dateadd(minute, isnull(@Idle, 30), @LastSeen) <= @Now BEGIN
    update QWS.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'Timed out' where ID = @SessionID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
    select @Now, 'Session_Resume', l.LoginAccount, 'SessionTimedOut', 'Sessions', s.SessionsID
    from   QWS.Sessions s join QWS.Logins l on l.LoginsID = s.LoginsID where s.ID = @SessionID
    return 0
END
if @Stage <> 'Active' return 0

-- the user must still be active, and a partner grant must still be valid
if not exists (select 1 from QWS.Users u join QWS.Keywords k on k.KeywordsID = u.StatusID where u.UsersID = @UsersID and k.kName = 'Active') BEGIN
    update QWS.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'User inactive' where ID = @SessionID
    return 0
END
if @Level in ('Full', 'ReadOnly') and not exists (select 1 from QWS.Users u join QWS.Keywords k on k.KeywordsID = u.uRoleID
                                                  where u.UsersID = @UsersID and k.kName = 'PortalAdmin') BEGIN
    set @Level = QWS.GetAccessLevel(@UsersID, @OrgID)
    if @Level is null BEGIN
        update QWS.Sessions set ActiveOrganisationsID = OrganisationsID, AccessLevel = 'Own' where ID = @SessionID
        select @OrgID = OrganisationsID, @Level = 'Own' from QWS.Sessions where ID = @SessionID
    END
    else if @Level <> (select AccessLevel from QWS.Sessions where ID = @SessionID)
        update QWS.Sessions set AccessLevel = @Level where ID = @SessionID
END

if datediff(second, @LastSeen, @Now) >= 60 update QWS.Sessions set sLastSeen = @Now where ID = @SessionID

-- the signed-in identity
select  @HomeOrg = OrganisationsID, @PUsers = PersonaUsersID, @POrg = PersonaOrganisationsID from QWS.Sessions where ID = @SessionID
select  @RealUsersID = u.UsersID, @RealUserID = u.uLoginAccount, @RealRole = k.kName
from    QWS.Users u left join QWS.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

-- persona: ends itself if the persona user has been deactivated
if @PUsers is not null and not exists (select 1 from QWS.Users u join QWS.Keywords k on k.KeywordsID = u.StatusID
                                       where u.UsersID = @PUsers and k.kName = 'Active') BEGIN
    update QWS.Sessions set PersonaUsersID = null, PersonaOrganisationsID = null, PersonaStarted = null where ID = @SessionID
    set @PUsers = null
END
if @PUsers is not null BEGIN
    if isnull(@inShowAll, 0) = 0 BEGIN
        select @UsersID = @PUsers, @OrgID = @POrg, @Level = 'ReadOnly', @IsPersona = 1
    END
    ELSE BEGIN
        select @OrgID = @POrg, @ShowAll = 1,
               @Level = case when @RealRole = 'PortalAdmin' then 'Full' when @POrg = @HomeOrg then 'Own'
                             else isnull(QWS.GetAccessLevel(@RealUsersID, @POrg), 'ReadOnly') end
    END
END

declare @UserID nvarchar(60), @Role varchar(50), @OrgName varchar(80)
select  @UserID = u.uLoginAccount, @Role = k.kName from QWS.Users u left join QWS.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID
select  @OrgName = oName from QWS.Organisations where OrganisationsID = @OrgID

exec sp_set_session_context N'QWS.UsersID',     @UsersID
exec sp_set_session_context N'QWS.UserID',      @UserID
exec sp_set_session_context N'QWS.OrgID',       @OrgID
exec sp_set_session_context N'QWS.OrgName',     @OrgName
exec sp_set_session_context N'QWS.Level',       @Level
exec sp_set_session_context N'QWS.Role',        @Role
exec sp_set_session_context N'QWS.Persona',     @IsPersona
exec sp_set_session_context N'QWS.ShowAll',     @ShowAll
exec sp_set_session_context N'QWS.RealUsersID', @RealUsersID
exec sp_set_session_context N'QWS.RealUserID',  @RealUserID
exec sp_set_session_context N'QWS.RealRole',    @RealRole
exec sp_set_session_context N'QWS.RealOrgID',   @HomeOrg

select  UsersID = @UsersID, UserID = @UserID, Role = @Role, OrganisationsID = @OrgID, Organisation = @OrgName,
        AccessLevel = @Level, SessionExpires = @Expires, IsPersona = @IsPersona, ShowAll = @ShowAll,
        SignedInUserID = @RealUserID, SignedInRole = @RealRole, PersonaAvailable = cast(case when @PUsers is null then 0 else 1 end as bit)
return 0
GO

---------------------------------------------------------------------------------------------- Session_End
CREATE OR ALTER PROCEDURE QWS.Session_End (@inToken varchar(64))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Now datetime = getdate()
select @SessionID = ID from QWS.Sessions where TokenHash = hashbytes('SHA2_256', @inToken) and sEnded is null
if @SessionID is not null BEGIN
    update QWS.Sessions set sStage = 'Ended', sEnded = @Now, sEndReason = 'Signed out' where ID = @SessionID
    insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
    select @Now, 'Session_End', l.LoginAccount, 'SignedOut', 'Sessions', s.SessionsID
    from   QWS.Sessions s join QWS.Logins l on l.LoginsID = s.LoginsID where s.ID = @SessionID
END
exec QWS.Session_Resume null
return 0
GO

---------------------------------------------------------------------------------------------- Session_ListOrganisations
CREATE OR ALTER PROCEDURE QWS.Session_ListOrganisations (@inToken varchar(64))
as
--[Purpose : the organisations the signed-in user can work in (own + partner grants; every organisation for a Portal Admin)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @UsersID nvarchar(20), @Role varchar(50), @Now datetime = getdate()
exec sp_set_session_context N'QWS.Portal', 1
select  @UsersID = s.UsersID from QWS.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @UsersID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
select @Role = k.kName from QWS.Users u join QWS.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

if @Role = 'PortalAdmin'
    select  o.OrganisationsID, Organisation = o.oName, LoginCode = o.oLoginCode,
            AccessLevel = case when o.OrganisationsID = u.OrganisationsID then 'Own' else 'Full' end,
            Via = case when o.OrganisationsID = u.OrganisationsID then 'Own organisation' else 'Portal Admin' end
    from    QWS.Organisations o cross join QWS.Users u
    where   u.UsersID = @UsersID and o.oName <> 'System'
    order by case when o.OrganisationsID = u.OrganisationsID then 0 else 1 end, o.oName
else
    select  OrganisationsID, Organisation, LoginCode, AccessLevel, Via
    from    QWS.User_Access_View where UsersID = @UsersID
    order by case Via when 'Own organisation' then 0 else 1 end, Organisation
return 0
GO

---------------------------------------------------------------------------------------------- Session_SwitchOrganisation
CREATE OR ALTER PROCEDURE QWS.Session_SwitchOrganisation (@inToken varchar(64), @inOrg varchar(81))
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SessionID bigint, @UsersID nvarchar(20), @HomeOrg nvarchar(20), @OrgID nvarchar(20), @Level varchar(10),
        @Role varchar(50), @Account nvarchar(60), @Now datetime = getdate()
exec sp_set_session_context N'QWS.Portal', 1
select  @SessionID = s.ID, @UsersID = s.UsersID, @HomeOrg = s.OrganisationsID from QWS.Sessions s
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END

set @OrgID = QWS.GETOrganisationID('GETID', @inOrg)
if @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
select @Role = k.kName, @Account = u.uLoginAccount from QWS.Users u left join QWS.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @UsersID

set @Level = case when @OrgID = @HomeOrg then 'Own'
                  when @Role = 'PortalAdmin' then 'Full'
                  else QWS.GetAccessLevel(@UsersID, @OrgID) end
if @Level is null BEGIN raiserror('You do not have access to %s.', 16, 1, @inOrg); return 1; END

update QWS.Sessions set ActiveOrganisationsID = @OrgID, AccessLevel = @Level, sLastSeen = @Now where ID = @SessionID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Session_SwitchOrganisation', @Account, 'SwitchOrganisation', 'Sessions', concat('S', @SessionID),
        concat(QWS.GETOrganisationID('GETNAME', @OrgID), ' (', @Level, ')'))

exec QWS.Session_Resume @inToken
return 0
GO

---------------------------------------------------------------------------------------------- Session_StartPersona
CREATE OR ALTER PROCEDURE QWS.Session_StartPersona (
        @inToken        varchar(64),
        @inOrg          varchar(81),            -- the persona's organisation (code, ID or /Name)
        @inUserID       nvarchar(60)            -- the persona's user ID
)
as
--[Purpose : see the portal as another user (view-only). Org Admin: own organisation, or with Full partner access;
--[          Portal Admin: anyone. Never yourself or someone with a higher role.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Admin nvarchar(20), @AdminHome nvarchar(20), @AdminRole varchar(50), @Account nvarchar(60),
        @TOrg nvarchar(20), @TUser nvarchar(20), @TRole varchar(50), @TName varchar(200), @Now datetime = getdate()

exec sp_set_session_context N'QWS.Portal', 1
select  @SessionID = s.ID, @Admin = s.UsersID, @AdminHome = s.OrganisationsID, @Account = l.LoginAccount
from    QWS.Sessions s join QWS.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sStage = 'Active' and s.sEnded is null and s.sExpires > @Now
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
select @AdminRole = k.kName from QWS.Users u join QWS.Keywords k on k.KeywordsID = u.uRoleID where u.UsersID = @Admin

set @TOrg = QWS.GETOrganisationID('GETID', @inOrg)
select  @TUser = u.UsersID, @TRole = isnull(k.kName, 'User'), @TName = concat(u.uFirstName, ' ', u.uLastName)
from    QWS.Users u
join    QWS.Keywords st on st.KeywordsID = u.StatusID and st.kName = 'Active'
left join QWS.Keywords k on k.KeywordsID = u.uRoleID
where   u.OrganisationsID = @TOrg and u.uLoginAccount = lower(trim(@inUserID))
if @TUser is null BEGIN raiserror('No active user %s in that organisation.', 16, 1, @inUserID); return 1; END
if @TUser = @Admin BEGIN raiserror('That is you.', 16, 1); return 1; END

if not (   @AdminRole = 'PortalAdmin'
        or (@AdminRole = 'OrgAdmin' and @TOrg = @AdminHome)
        or QWS.GetAccessLevel(@Admin, @TOrg) = 'Full' ) BEGIN
    raiserror('You can only take on the persona of users in organisations you administer.', 16, 1); return 1;
END
if (case @TRole when 'PortalAdmin' then 3 when 'OrgAdmin' then 2 else 1 end)
 > (case @AdminRole when 'PortalAdmin' then 3 when 'OrgAdmin' then 2 else 1 end) BEGIN
    raiserror('You cannot take on the persona of someone with a higher role.', 16, 1); return 1;
END

update QWS.Sessions set PersonaUsersID = @TUser, PersonaOrganisationsID = @TOrg, PersonaStarted = @Now where ID = @SessionID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
select @Now, 'Session_StartPersona', @Account, 'PersonaStarted', 'Users', @TUser, concat(@TName, ' (', lower(trim(@inUserID)), ') - ', oName)
from   QWS.Organisations where OrganisationsID = @TOrg

select PersonaUserID = lower(trim(@inUserID)), PersonaName = @TName, PersonaRole = @TRole,
       Organisation = (select oName from QWS.Organisations where OrganisationsID = @TOrg)
return 0
GO

---------------------------------------------------------------------------------------------- Session_EndPersona
CREATE OR ALTER PROCEDURE QWS.Session_EndPersona (@inToken varchar(64))
as
--[Purpose : back to being yourself
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SessionID bigint, @Account nvarchar(60), @PUsers nvarchar(20)
exec sp_set_session_context N'QWS.Portal', 1
select  @SessionID = s.ID, @Account = l.LoginAccount, @PUsers = s.PersonaUsersID
from    QWS.Sessions s join QWS.Logins l on l.LoginsID = s.LoginsID
where   s.TokenHash = hashbytes('SHA2_256', @inToken) and s.sEnded is null
if @SessionID is null BEGIN raiserror('Please sign in again.', 16, 1); return 1; END
if @PUsers is null return 0
update QWS.Sessions set PersonaUsersID = null, PersonaOrganisationsID = null, PersonaStarted = null where ID = @SessionID
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue)
values (getdate(), 'Session_EndPersona', @Account, 'PersonaEnded', 'Users', @PUsers)
return 0
GO

---------------------------------------------------------------------------------------------- Session_Purge
CREATE OR ALTER PROCEDURE QWS.Session_Purge (@inQuiet bit = 0)
as
--[Purpose : close abandoned sessions and delete ended ones older than the retention setting
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @Now datetime = getdate(), @Idle int, @Days int, @Closed int = 0, @Deleted int = 0, @Batch int = 1

select  @Idle = cast(kSelectedValue as int) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionIdleMinutes'
select  @Days = cast(kSelectedValue as int) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionRetentionDays'
select  @Idle = isnull(@Idle, 30), @Days = isnull(@Days, 90)

-- 1. abandoned sessions (never signed out, past a timeout)
update  QWS.Sessions
set     sStage = 'Ended', sEnded = @Now, sEndReason = 'Expired'
where   sEnded is null
and     ( sExpires <= @Now or dateadd(minute, @Idle, sLastSeen) <= @Now )
set @Closed = @@rowcount

-- 2. ended sessions past retention, in batches
while @Batch > 0 BEGIN
    delete top (5000) from QWS.Sessions where sEnded < dateadd(day, -@Days, @Now)
    set @Batch = @@rowcount
    set @Deleted += @Batch
END

-- 3. record it
insert into QWS.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, NewValue)
values (@Now, 'Session_Purge', 'System', 'SessionPurge', 'Sessions',
        concat('Closed ', @Closed, ' abandoned; deleted ', @Deleted, ' ended more than ', @Days, ' days ago'))

if isnull(@inQuiet, 0) = 0
    select  ClosedAbandoned = @Closed, Deleted = @Deleted, RetentionDays = @Days,
            Remaining = (select count(*) from QWS.Sessions),
            StillOpen = (select count(*) from QWS.Sessions where sEnded is null)
return 0
GO

---------------------------------------------------------------------------------------------- TaskQ_Request
---------------------------------------------------------------------------------------------- request / cancel
CREATE OR ALTER PROCEDURE QWS.TaskQ_Request (
        @inTaskType     varchar(50),
        @inOrg          varchar(81)   = null,   -- organisation the task is for (code, ID or '/Name'); NULL = system-wide
        @inPayload      nvarchar(max) = null,   -- JSON
        @inRunAfter     datetime      = null,   -- schedule for later; default now
        @inPriority     int           = 5,      -- 1 = most urgent
        @inBy           varchar(60)   = 'System'
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SecError varchar(400) = QWS.Session_Check('TaskQ_Request', @inTaskType, QWS.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = QWS.Session_UserID()

declare @OrgID nvarchar(20) = QWS.GETOrganisationID('GETID', @inOrg), @ID bigint
if not exists (select 1 from QWS.TaskQ_Types where TaskType = @inTaskType and Enabled = 1) BEGIN
    raiserror('Task type %s is unknown or disabled.', 16, 1, @inTaskType); return 1;
END
if @inOrg is not null and @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
if @inPayload is not null and isjson(@inPayload) = 0 BEGIN raiserror('@inPayload must be JSON.', 16, 1); return 1; END

insert into QWS.TaskQ (TaskType, OrganisationsID, Payload, Priority, RunAfter, tqStatus, RequestedBy, Requested)
values (@inTaskType, @OrgID, @inPayload, isnull(@inPriority, 5), isnull(@inRunAfter, getdate()), 'Queued', @inBy, getdate())
set @ID = scope_identity()

select TaskQID = @ID, TaskType = @inTaskType, Status = 'Queued', RunAfter = isnull(@inRunAfter, getdate())
return 0
GO

---------------------------------------------------------------------------------------------- TaskQ_Cancel
CREATE OR ALTER PROCEDURE QWS.TaskQ_Cancel (@inTaskQID bigint, @inBy varchar(60) = 'System')
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SecError varchar(400) = QWS.Session_Check('TaskQ_Cancel', '*', (select OrganisationsID from QWS.TaskQ where ID = @inTaskQID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if QWS.Session_IsPortal() = 1 set @inBy = QWS.Session_UserID()

update QWS.TaskQ set tqStatus = 'Cancelled', Finished = getdate(), LastError = concat('Cancelled by ', @inBy)
where  ID = @inTaskQID and tqStatus = 'Queued'
if @@rowcount = 0 BEGIN raiserror('Task %I64d is not queued (it may be running or finished).', 16, 1, @inTaskQID); return 1; END
select TaskQID = @inTaskQID, Status = 'Cancelled'
return 0
GO

---------------------------------------------------------------------------------------------- TaskQ_Manager
---------------------------------------------------------------------------------------------- the worker
CREATE OR ALTER PROCEDURE QWS.TaskQ_Manager (
        @inMaxTasks     int          = 50,      -- stop after this many tasks
        @inMaxSeconds   int          = 50,      -- or after this long (run it every minute)
        @inWorker       varchar(100) = null     -- name recorded on the tasks it runs
)
as
--[Purpose : queue due schedules, then claim and run queued tasks. Each task runs its TaskQ_Types procedure with
--[          @inTaskQID; an error marks it for retry (RetryMinutes x attempt) or Failed after MaxAttempts.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort off
if QWS.Session_IsPortal() = 1 BEGIN raiserror('The task worker does not run from the portal.', 16, 1); return 1; END

declare @Start datetime = getdate(), @Done int = 0, @Failed int = 0, @ID bigint, @Proc sysname, @Type varchar(50),
        @Max int, @Retry int, @Attempts int, @sql nvarchar(400), @err nvarchar(2000)
set @inWorker = coalesce(@inWorker, concat(host_name(), ' / ', app_name()))

-- 1. schedules that are due (one waiting instance per schedule)
insert into QWS.TaskQ (TaskType, Payload, Priority, RunAfter, tqStatus, ScheduleName, RequestedBy, Requested)
select  s.TaskType, s.Payload, 8, getdate(), 'Queued', s.ScheduleName, 'Schedule', getdate()
from    QWS.TaskQ_Schedules s
where   s.Enabled = 1 and s.NextRun <= getdate()
and     not exists (select 1 from QWS.TaskQ q where q.ScheduleName = s.ScheduleName and q.tqStatus in ('Queued', 'Running'))

update  QWS.TaskQ_Schedules
set     LastQueued = getdate(),
        NextRun    = dateadd(minute, EveryMinutes * (datediff(minute, NextRun, getdate()) / EveryMinutes + 1), NextRun)
where   Enabled = 1 and NextRun <= getdate()

-- 2. claim and run tasks
while @Done + @Failed < @inMaxTasks and datediff(second, @Start, getdate()) < @inMaxSeconds BEGIN
    set @ID = null
    ;with nxt as (
        select top (1) q.*
        from   QWS.TaskQ q with (rowlock, readpast, updlock)
        join   QWS.TaskQ_Types t on t.TaskType = q.TaskType and t.Enabled = 1
        where  q.tqStatus = 'Queued' and q.RunAfter <= getdate()
        order  by q.Priority, q.RunAfter, q.ID
    )
    update nxt set tqStatus = 'Running', Started = getdate(), Attempts = Attempts + 1, Worker = @inWorker, @ID = ID, @Type = TaskType

    if @ID is null break

    select @Proc = ProcName, @Max = MaxAttempts, @Retry = RetryMinutes from QWS.TaskQ_Types where TaskType = @Type
    select @Attempts = Attempts from QWS.TaskQ where ID = @ID
    set @sql = N'EXEC QWS.' + quotename(@Proc) + N' @inTaskQID = @id'

    BEGIN TRY
        exec sp_executesql @sql, N'@id bigint', @id = @ID
        update QWS.TaskQ set tqStatus = 'Done', Finished = getdate(), LastError = null where ID = @ID and tqStatus = 'Running'
        set @Done += 1
    END TRY
    BEGIN CATCH
        set @err = left(concat(error_message(), ' (', error_procedure(), ' line ', error_line(), ')'), 2000)
        if xact_state() <> 0 rollback
        update  QWS.TaskQ
        set     tqStatus  = case when @Attempts >= @Max then 'Failed' else 'Queued' end,
                RunAfter  = case when @Attempts >= @Max then RunAfter else dateadd(minute, @Retry * @Attempts, getdate()) end,
                Finished  = case when @Attempts >= @Max then getdate() end,
                LastError = @err
        where   ID = @ID
        set @Failed += 1
    END CATCH
END

select  Worker = @inWorker, TasksDone = @Done, TasksFailedOrRetrying = @Failed,
        StillQueued = (select count(*) from QWS.TaskQ where tqStatus = 'Queued'),
        Seconds = datediff(second, @Start, getdate())
return 0
GO

---------------------------------------------------------------------------------------------- TaskQ_RunAll
---------------------------------------------------------------------------------------------- task queue: one call for every schema
CREATE OR ALTER PROCEDURE QWS.TaskQ_RunAll (
        @inMaxSeconds   int = 50                -- per schema
)
as
--[Purpose : run the task queue (schedules, then queued tasks) for ACE and each premium schema in the directory.
--[          Call it every minute from a timed event. Never from the portal.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
if QWS.Session_IsPortal() = 1 BEGIN raiserror('The task worker does not run from the portal.', 16, 1); return 1; END
declare @s sysname, @sql nvarchar(400), @Worker varchar(100)

declare sc cursor local fast_forward for
    select 'QWS'
    union
    select o.oSchemaName from QWS.Organisations o
    where  o.oSchemaName is not null and o.oSchemaName <> 'QWS' and object_id(quotename(o.oSchemaName) + '.TaskQ_Manager', 'P') is not null
open sc; fetch next from sc into @s
while @@fetch_status = 0 BEGIN
    set @Worker = concat('TaskQ_RunAll / ', @s)
    set @sql = N'exec ' + quotename(@s) + N'.TaskQ_Manager @inMaxSeconds = @m, @inWorker = @w'
    begin try
        exec sp_executesql @sql, N'@m int, @w varchar(100)', @m = @inMaxSeconds, @w = @Worker
    end try
    begin catch
        print concat('TaskQ_RunAll: ', @s, ' failed - ', error_message())   -- carry on with the next schema
    end catch
    fetch next from sc into @s
END
close sc; deallocate sc
return 0
GO

---------------------------------------------------------------------------------------------- Task_SessionPurge
---------------------------------------------------------------------------------------------- housekeeping tasks
CREATE OR ALTER PROCEDURE QWS.Task_SessionPurge (@inTaskQID bigint)
as
set nocount on
exec QWS.Session_Purge @inQuiet = 1
update QWS.TaskQ set Result = (select top 1 NewValue from QWS.Logins_AuditTrail where Action = 'SessionPurge' order by ID desc) where ID = @inTaskQID
return 0
GO

---------------------------------------------------------------------------------------------- Task_TaskQPurge
CREATE OR ALTER PROCEDURE QWS.Task_TaskQPurge (@inTaskQID bigint)
as
set nocount on
declare @Days int, @Deleted int = 0, @Batch int = 1
select  @Days = isnull(cast(kSelectedValue as int), 30) from QWS.Keywords
where   OrganisationsID = QWS.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'TaskQRetentionDays'
set @Days = isnull(@Days, 30)
while @Batch > 0 BEGIN
    delete top (5000) from QWS.TaskQ where tqStatus in ('Done', 'Cancelled', 'Failed') and Finished < dateadd(day, -@Days, getdate())
    set @Batch = @@rowcount
    set @Deleted += @Batch
END
update QWS.TaskQ set Result = concat('Deleted ', @Deleted, ' finished task(s) older than ', @Days, ' days') where ID = @inTaskQID
return 0
GO

---------------------------------------------------------------------------------------------- Organisations_NoLoop
---------------------------------------------------------------------------------------------- 2. loop guard
CREATE OR ALTER TRIGGER QWS.Organisations_NoLoop ON QWS.Organisations
AFTER INSERT, UPDATE
AS
--[Purpose : an organisation can never report into itself, directly or further up
--[Version 1.0  02/11/26  Rab / Claude
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(ParentOrganisationsID) RETURN;
    DECLARE @Loops int;
    WITH up AS (
        SELECT Start = i.OrganisationsID, Anc = i.ParentOrganisationsID, Steps = 1 FROM inserted i WHERE i.ParentOrganisationsID IS NOT NULL
        UNION ALL
        SELECT up.Start, o.ParentOrganisationsID, up.Steps + 1
        FROM   up JOIN QWS.Organisations o ON o.OrganisationsID = up.Anc
        WHERE  o.ParentOrganisationsID IS NOT NULL AND up.Steps < 60 AND up.Anc <> up.Start
    )
    SELECT @Loops = COUNT(*) FROM up WHERE Anc = Start OR Steps >= 60;
    IF @Loops > 0 BEGIN
        RAISERROR('An organisation cannot report into itself or into one of the organisations below it.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END
GO
