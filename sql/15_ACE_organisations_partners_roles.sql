/*  AthenaCE - partner organisations with their own clients, user access roles, and organisation set-up.

    Keywords (/System):
      OrgType   Partner        an organisation that manages compliance for its own client organisations
      UserRole  PortalAdmin    Rtisan staff: set up organisations (only allowed in AthenaCE / System)
                OrgAdmin       manages their organisation's users, groups and playbooks
                User           completes assigned work
    Schema (appended to base + Transactions_ tables in the same order):
      Organisations.ParentOrganisationsID  nvarchar(20) NULL   the partner / parent that manages this organisation
      Users.uRoleID                        nvarchar(20) NULL   UserRole KeywordsID (existing users default to User)

    ACE.Organisations_Manage
      'ADD'        @inName, @inType [, @inParent] [, @inAddress1, @inPostCode, @inCountry, @inEmail, @inWebsite, @inNotes]
                   type = Customer / Partner / Admin; parent = OrganisationsID or '/Name';
                   address and postcode default to 'TBC'; the default groups are created
      'SETPARENT'  @inOrg, @inParent        '' clears the parent; cycles are refused
    ACE.Users_Manage v1.1   @inRole on ADD (default User) and UPDATE
    Views:
      ACE.Organisations_View   type, parent, schema, status, user and group counts
      ACE.Users_View           gains Role
    Proper access enforcement (login, session context, row-level security, a partner's staff working
    inside its clients) comes with the security work; these columns are what it will use.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @SysOrg, @Active, k.kFieldName, k.kCategoryName, k.kName, k.kDescription, k.kOrder, GETDATE(), 'System'
FROM   (VALUES ('Organisations.oTypeID', 'OrgType',  'Partner',     'Manages compliance for its own clients', 4),
               ('Users.uRoleID',         'UserRole', 'PortalAdmin', 'Rtisan portal administrator',            1),
               ('Users.uRoleID',         'UserRole', 'OrgAdmin',    'Manages users, groups and playbooks',    2),
               ('Users.uRoleID',         'UserRole', 'User',        'Completes assigned work',                3)) k (kFieldName, kCategoryName, kName, kDescription, kOrder)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = k.kCategoryName AND x.kName = k.kName);
GO

IF COL_LENGTH('ACE.Organisations', 'ParentOrganisationsID') IS NULL
    ALTER TABLE ACE.Organisations ADD ParentOrganisationsID nvarchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_Organisations', 'ParentOrganisationsID') IS NULL
    ALTER TABLE ACE.Transactions_Organisations ADD ParentOrganisationsID nvarchar(20) NULL;
IF COL_LENGTH('ACE.Users', 'uRoleID') IS NULL
    ALTER TABLE ACE.Users ADD uRoleID nvarchar(20) NULL;
IF COL_LENGTH('ACE.Transactions_Users', 'uRoleID') IS NULL
    ALTER TABLE ACE.Transactions_Users ADD uRoleID nvarchar(20) NULL;
GO

UPDATE ACE.Users SET uRoleID = ACE.GETKeywordID('GETID', '/System', 'UserRole', 'User') WHERE uRoleID IS NULL;
GO

---------------------------------------------------------------------------------------------- views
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
            Role            =   kr.kName
from        ACE.Users           u
join        ACE.Organisations   o   on  o.OrganisationsID = u.OrganisationsID
left join   ACE.Keywords        ks  on  ks.KeywordsID = u.StatusID
left join   ACE.Keywords        kr  on  kr.KeywordsID = u.uRoleID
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
            Clients             =   ( select count(*) from ACE.Organisations c where c.ParentOrganisationsID = o.OrganisationsID )
from        ACE.Organisations   o
left join   ACE.Organisations   p   on  p.OrganisationsID = o.ParentOrganisationsID
left join   ACE.Keywords        kt  on  kt.KeywordsID = o.oTypeID
left join   ACE.Keywords        ks  on  ks.KeywordsID = o.StatusID
GO

---------------------------------------------------------------------------------------------- Organisations_Manage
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
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Organisations_Manage 'ADD', @inName = 'Example Ltd', @inType = 'Customer', @inParent = '/The Firm Ltd'
    exec ACE.Organisations_Manage 'SETPARENT', @inOrg = '/Example Ltd', @inParent = ''
    select * from ACE.Organisations_View
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @OrgID      varchar(20),
            @ParentID   varchar(20),
            @TypeID     varchar(20),
            @Walk       varchar(20),
            @Depth      int         =   0,
            @Now        datetime    =   getdate()

if @inCmd not in ('ADD', 'SETPARENT') BEGIN raiserror('Unknown command %s - use ADD or SETPARENT.', 16, 1, @inCmd); return 1; END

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
                                       oEmail, oWebsite, oNotes, ParentOrganisationsID, Created, CreatedBy)
        values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inName, @inSchema, @TypeID,
                isnull(nullif(trim(@inAddress1), ''), 'TBC'), isnull(nullif(trim(@inPostCode), ''), 'TBC'), @inCountry,
                @inEmail, @inWebsite, @inNotes, @ParentID, @Now, @inBy)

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

select * from ACE.Organisations_View where OrganisationsID = @OrgID
return 0
GO

---------------------------------------------------------------------------------------------- Users_Manage v1.1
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

