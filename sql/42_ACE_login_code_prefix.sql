/*  42_ACE_login_code_prefix.sql  (release 6.11.9.001 - company codes start with the product prefix)

    Every Rtisan product's company codes start with its own three letters, so a code can never belong to two products
    and the hub can route by the first three letters alone:  ACE = Athena-CE, CFG = CFGC, QWK = QwikWins, LOC = Locus.

        ATHE -> ACEADMIN    ACED -> ACEDEMO    TFDE -> ACETFDE    THEF -> ACEFIRM    SYST -> ACESYS

    Codes ignore case (they are stored in capitals), so ACEDemo and ACEDEMO are the same code.
    Organisations.oLoginCodeOld keeps the code an organisation had before: sign-in (Directory_Resolve) and every lookup
    by code (GETOrganisationID) still accept it, so nobody is locked out. Clear oLoginCodeOld to retire an old code.

    ACE.LoginCode_Prefix()              'ACE' - the one place the prefix is set
    ACE.LoginCode_Problem(@Code, @Org)  why a code cannot be used (null = fine): wrong prefix, wrong shape, or already
                                        used (as a current or old code) by another organisation
    ACE.GenerateOrgCode                 v2: ACE + the first 4, 5, 6 ... letters of the name
    ACE.Organisations_Manage, ACE.Directory_Register   check codes with LoginCode_Problem; SETCODE keeps the old code
    CK_Organisations_LoginCode          the database refuses a code without the prefix
    Safe to run again.
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- 1. old-code column
IF COL_LENGTH('ACE.Organisations', 'oLoginCodeOld') IS NULL
    ALTER TABLE ACE.Organisations ADD oLoginCodeOld varchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_Organisations', 'oLoginCodeOld') IS NULL
    ALTER TABLE ACE.Transactions_Organisations ADD oLoginCodeOld varchar(20) NULL;
GO
-- the archive copies with SELECT *, so Transactions_Organisations must still line up (3 audit columns first)
IF EXISTS (SELECT 1 FROM sys.columns b WHERE b.object_id = OBJECT_ID('ACE.Organisations')
           AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('ACE.Transactions_Organisations')
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_Organisations no longer lines up with Organisations.', 16, 1);
GO

---------------------------------------------------------------------------------------------- 2. prefix and checks
CREATE OR ALTER FUNCTION ACE.LoginCode_Prefix ()
RETURNS varchar(3)
AS
--[Purpose : the product prefix every Athena-CE company code starts with (CFGC: CFG, QwikWins: QWK, Locus: LOC)
--[Version 1.0  09/11/26  Rab / Claude  Initial release
BEGIN
    RETURN 'AC' + 'E';      -- written in two parts so a premium-schema rebuild (which rewrites 'ACE') leaves it alone
END
GO

CREATE OR ALTER FUNCTION ACE.LoginCode_Problem (
        @inCode             varchar(20),
        @inOrganisationsID  nvarchar(20) = null     -- the organisation the code is for (null = a new one)
)
RETURNS varchar(200)
AS
--[Purpose : why @inCode cannot be used as a company code; null = it can
--[Version 1.0  09/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @Code varchar(20) = UPPER(TRIM(@inCode)), @Prefix varchar(3) = ACE.LoginCode_Prefix();
    IF ISNULL(@Code, '') = '' RETURN 'A company code is required.';
    IF LEFT(@Code, LEN(@Prefix)) <> @Prefix
        RETURN CONCAT('Company codes start with ', @Prefix, ', for example ', @Prefix, 'FIRM.');
    IF LEN(@Code) < LEN(@Prefix) + 2 OR @Code LIKE '%[^A-Z0-9]%'
        RETURN CONCAT('Company codes are ', @Prefix, ' followed by 2 to ', 20 - LEN(@Prefix), ' letters or digits.');
    IF EXISTS (SELECT 1 FROM ACE.Organisations
               WHERE (oLoginCode = @Code OR oLoginCodeOld = @Code) AND OrganisationsID <> ISNULL(@inOrganisationsID, ''))
        RETURN CONCAT('Company code ', @Code, ' is already used.');
    RETURN NULL;
END
GO

CREATE OR ALTER FUNCTION ACE.GenerateOrgCode (
        @inName             varchar(80),
        @inOrganisationsID  nvarchar(20) = null
)
RETURNS varchar(20)
AS
--[Owner Rtisan Ltd
--[Name     : ACE.GenerateOrgCode
--[Purpose  : organisation login code: the product prefix + the first 4, 5, 6 ... letters/digits of the name until
--[           unique; then a number
--[Version 1.0  01/11/26  Rab / Claude  Initial release
--[Version 2.0  09/11/26  Rab / Claude  starts with ACE.LoginCode_Prefix(); old codes (oLoginCodeOld) are not reused
BEGIN
    DECLARE @Prefix varchar(3) = ACE.LoginCode_Prefix(), @Clean varchar(80) = '', @c char(1), @i int = 1, @n int, @Code varchar(20);

    WHILE @i <= LEN(@inName) BEGIN
        SET @c = UPPER(SUBSTRING(@inName, @i, 1));
        IF @c LIKE '[A-Z0-9]' SET @Clean += @c;
        SET @i += 1;
    END
    IF LEN(@Clean) < 4 SET @Clean = LEFT(@Clean + 'ORG0', 4);

    SET @n = 4;
    WHILE @n <= LEN(@Clean) AND LEN(@Prefix) + @n <= 20 BEGIN
        SET @Code = @Prefix + LEFT(@Clean, @n);
        IF ACE.LoginCode_Problem(@Code, @inOrganisationsID) IS NULL RETURN @Code;
        SET @n += 1;
    END

    SET @n = 2;
    WHILE 1 = 1 BEGIN
        SET @Code = @Prefix + LEFT(@Clean, 4) + CAST(@n AS varchar(10));
        IF ACE.LoginCode_Problem(@Code, @inOrganisationsID) IS NULL RETURN @Code;
        SET @n += 1;
    END
    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- 3. lookups accept old codes
CREATE OR ALTER FUNCTION [ACE].[GETOrganisationID]	(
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
		select @ID = OrganisationsID from ACE.Organisations where oName = substring(@inFindOrganisation,2,99)
	END
	ELSE BEGIN --- look up using ID, then login code, then previous login code
		select @ID = OrganisationsID from ACE.Organisations where OrganisationsID = @inFindOrganisation
		if @ID is null
			select @ID = OrganisationsID from ACE.Organisations where oLoginCode = upper(ltrim(rtrim(@inFindOrganisation)))
		if @ID is null
			select @ID = OrganisationsID from ACE.Organisations where oLoginCodeOld = upper(ltrim(rtrim(@inFindOrganisation)))
	END

	IF 	@inCMD	=	'GETID'		select @retValue = @ID
	IF 	@inCMD	=	'GETNAME'	select @retValue = oName from ACE.Organisations where OrganisationsID = @ID

	RETURN  (@retValue)
END
GO

CREATE OR ALTER PROCEDURE ACE.Directory_Resolve (@inCode varchar(81))
as
--[Purpose : sign-in step 0 - which schema holds the organisation with this company code (no row = unknown code)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              09/11/26    Rab / Claude    also accepts the previous code (oLoginCodeOld); returns the current one
set nocount on
declare @Code varchar(81) = upper(trim(@inCode))
select  top 1 LoginCode = o.oLoginCode, Organisation = o.oName, SchemaName = isnull(nullif(o.oSchemaName, ''), 'ACE')
from    ACE.Organisations o join ACE.Keywords k on k.KeywordsID = o.StatusID
where   (o.oLoginCode = @Code or o.oLoginCodeOld = @Code) and k.kName = 'Active'
order by case when o.oLoginCode = @Code then 0 else 1 end
return 0
GO

---------------------------------------------------------------------------------------------- 4. procedures that set codes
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
--[1.2              09/11/26    Rab / Claude    codes start with the product prefix (ACE) and may not reuse another organisation's old code


---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Organisations_Manage', @inCmd, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)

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
declare @CodeError varchar(200) = case when @Code is not null then ACE.LoginCode_Problem(@Code, ACE.GETOrganisationID('GETID', @inOrg)) end
if @CodeError is not null BEGIN raiserror('%s', 16, 1, @CodeError); return 1; END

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
    -- the code being replaced keeps working at sign-in until oLoginCodeOld is cleared
    update ACE.Organisations set oLoginCodeOld = case when oLoginCode <> @Code then oLoginCode else oLoginCodeOld end,
                                 oLoginCode = @Code, Modified = @Now, ModifiedBy = @inBy
    where  OrganisationsID = @OrgID and isnull(oLoginCode, '') <> @Code
END

select * from ACE.Organisations_View where OrganisationsID = @OrgID
return 0


GO

CREATE OR ALTER PROCEDURE ACE.Directory_Register (
        @inName     varchar(80),
        @inCode     varchar(20),
        @inSchema   sysname,
        @inBy       varchar(20)  = 'System'
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              09/11/26    Rab / Claude    codes checked by ACE.LoginCode_Problem (ACE prefix, not another organisation's code)
set nocount on
set xact_abort on
declare @SecError varchar(400) = ACE.Session_Check('Directory_Register', '*', null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)

declare @Code varchar(20) = upper(trim(@inCode)), @Name varchar(80) = trim(@inName), @OrgID nvarchar(20), @Now datetime = getdate()
if isnull(@Name, '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
if @Code is null BEGIN raiserror('@inCode is required.', 16, 1); return 1; END
declare @CodeError varchar(200) = ACE.LoginCode_Problem(@Code, ACE.GETOrganisationID('GETID', '/' + @Name))
if @CodeError is not null BEGIN raiserror('%s', 16, 1, @CodeError); return 1; END
if schema_id(@inSchema) is null BEGIN raiserror('Schema %s does not exist.', 16, 1, @inSchema); return 1; END

select @OrgID = OrganisationsID from ACE.Organisations where oName = @Name
if @OrgID is null
    insert into ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry, oLoginCode, oNotes, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Name, @inSchema,
            ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'), 'TBC', 'TBC', 'United Kingdom', @Code,
            concat('Premium client - data held in schema ', @inSchema, '. Directory entry only.'), @Now, @inBy)
else
    update ACE.Organisations set oSchemaName = @inSchema, oLoginCode = @Code, Modified = @Now, ModifiedBy = @inBy,
                                 oLoginCodeOld = case when isnull(oLoginCode, '') not in ('', @Code) then oLoginCode else oLoginCodeOld end
    where  OrganisationsID = @OrgID and (isnull(oSchemaName, '') <> @inSchema or isnull(oLoginCode, '') <> @Code)

select Organisation = oName, LoginCode = oLoginCode, SchemaName = oSchemaName from ACE.Organisations where oName = @Name
return 0


GO

---------------------------------------------------------------------------------------------- 5. new codes
-- matched on the current code, so running again changes nothing; the old code is kept in oLoginCodeOld
UPDATE o SET oLoginCodeOld = o.oLoginCode, oLoginCode = n.NewCode, Modified = GETDATE(), ModifiedBy = 'System'
FROM   ACE.Organisations o
JOIN   (VALUES ('ATHE', 'ACEADMIN'), ('ACED', 'ACEDEMO'), ('TFDE', 'ACETFDE'), ('THEF', 'ACEFIRM'), ('SYST', 'ACESYS')) n (OldCode, NewCode)
       ON n.OldCode = o.oLoginCode;

-- any other organisation without the prefix gets a generated one (its old code keeps working)
DECLARE @OrgID nvarchar(20);
DECLARE orgs CURSOR LOCAL FAST_FORWARD FOR
    SELECT OrganisationsID FROM ACE.Organisations WHERE ISNULL(oLoginCode, '') NOT LIKE ACE.LoginCode_Prefix() + '%' ORDER BY ID;
OPEN orgs; FETCH NEXT FROM orgs INTO @OrgID;
WHILE @@FETCH_STATUS = 0 BEGIN
    UPDATE ACE.Organisations SET oLoginCodeOld = NULLIF(oLoginCode, ''), oLoginCode = ACE.GenerateOrgCode(oName, OrganisationsID),
                                 Modified = GETDATE(), ModifiedBy = 'System'
    WHERE  OrganisationsID = @OrgID;
    FETCH NEXT FROM orgs INTO @OrgID;
END
CLOSE orgs; DEALLOCATE orgs;
GO

IF OBJECT_ID('ACE.CK_Organisations_LoginCode') IS NULL
    ALTER TABLE ACE.Organisations WITH CHECK ADD CONSTRAINT CK_Organisations_LoginCode CHECK (oLoginCode LIKE 'ACE%');
GO

SELECT Organisation = oName, LoginCode = oLoginCode, OldCode = oLoginCodeOld FROM ACE.Organisations ORDER BY oLoginCode;
GO
