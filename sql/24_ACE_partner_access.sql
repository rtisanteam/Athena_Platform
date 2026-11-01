/*  AthenaCE - partner access: explicit grants letting a partner's staff work inside a client organisation.

    A partner (e.g. The Firm Ltd) manages compliance for its clients (e.g. OurClient, whose ParentOrganisationsID is
    The Firm). Nobody at the partner can see a client's data unless they hold an active grant:
      Full      - acts like an Org Admin in the client organisation
      ReadOnly  - sees progress, answers and the Statement of Applicability; changes nothing
    Grants are explicit per person and per client; being in the partner organisation gives nothing on its own.

    Who may grant or revoke (@inGrantedBy = the acting user's UsersID; NULL = setup script):
      a PortalAdmin, an OrgAdmin of the partner organisation, or an OrgAdmin of the client organisation
      (so the client can always see and remove partner access to its own data).
    A grant only works while: it is active and not revoked, it has not expired, the user is active, and the client
    is still a client of the user's organisation (re-parenting the client ends the partner's grants).
    Revoking keeps the row (status Inactive, revoked by / date), so the history survives with auditing switched off.

    Table ACE.Partner_Access (+ Transactions_Partner_Access, MasterTrigger from the CodeStore template)
    ACE.GetAccessLevel(@UsersID, @OrganisationsID)  'Own' / 'Full' / 'ReadOnly' / NULL - for the portal now and for
                                                    row-level security in the security work
    ACE.Partner_Access_Manage
      'GRANT'   @inOrg (partner), @inUser, @inClient, @inLevel [, @inExpires] [, @inGrantedBy]   also changes level / expiry
      'REVOKE'  @inOrg, @inUser, @inClient [, @inGrantedBy]
      'LIST'    @inClient or @inOrg
        organisations: login code (e.g. OURC), OrganisationsID or '/Name'; user: UsersID, email or user ID
    ACE.GETOrganisationID v1.2 also accepts the login code, so every procedure taking an organisation accepts codes.
    Views:
      ACE.Partner_Access_View   every grant with partner, client, person, level, status and who granted / revoked it
      ACE.User_Access_View      each user's organisations: their own plus active grants (the portal's client list)
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF OBJECT_ID('ACE.Partner_Access') IS NULL
CREATE TABLE ACE.Partner_Access (
    ID                      bigint IDENTITY(1,1) NOT NULL,
    Partner_AccessID        nvarchar(20)  NULL,
    StatusID                nvarchar(20)  NULL,
    OrganisationsID         nvarchar(20)  NOT NULL,     -- the partner organisation (the user's own)
    UsersID                 nvarchar(20)  NOT NULL,     -- the partner's staff member
    ClientOrganisationsID   nvarchar(20)  NOT NULL,     -- the client they may work in
    paLevel                 varchar(10)   NOT NULL CONSTRAINT CK_Partner_Access_Level CHECK (paLevel IN ('Full', 'ReadOnly')),
    paExpires               datetime      NULL,
    paGrantedBy             varchar(60)   NULL,
    paGrantedDate           datetime      NULL,
    paRevokedBy             varchar(60)   NULL,
    paRevokedDate           datetime      NULL,
    Created                 datetime      NULL,
    CreatedBy               varchar(20)   NULL,
    Modified                datetime      NULL,
    ModifiedBy              varchar(20)   NULL,
    CONSTRAINT PK_Partner_Access PRIMARY KEY CLUSTERED (ID)
);

IF OBJECT_ID('ACE.Transactions_Partner_Access') IS NULL
CREATE TABLE ACE.Transactions_Partner_Access (
    ActionType              varchar(10)   NULL,
    ActionDate              datetime      NULL,
    ArchiveFromTable        varchar(20)   NULL,
    ID                      bigint        NULL,
    Partner_AccessID        nvarchar(20)  NULL,
    StatusID                nvarchar(20)  NULL,
    OrganisationsID         nvarchar(20)  NULL,
    UsersID                 nvarchar(20)  NULL,
    ClientOrganisationsID   nvarchar(20)  NULL,
    paLevel                 varchar(10)   NULL,
    paExpires               datetime      NULL,
    paGrantedBy             varchar(60)   NULL,
    paGrantedDate           datetime      NULL,
    paRevokedBy             varchar(60)   NULL,
    paRevokedDate           datetime      NULL,
    Created                 datetime      NULL,
    CreatedBy               varchar(20)   NULL,
    Modified                datetime      NULL,
    ModifiedBy              varchar(20)   NULL
);
GO

-- MasterTrigger from the CodeStore template (latest version)
DECLARE @tpl varchar(max), @sql nvarchar(max);
EXEC ACE.CodeStore_Manage 'GETCODE', '/System', 'Trigger', 'Default_Transactions_MasterTrigger', NULL, NULL, NULL, NULL, @tpl OUT;
IF @tpl IS NULL BEGIN RAISERROR('Trigger template not found in the CodeStore.', 16, 1); RETURN; END
SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'ACE'), '{@TableName}', 'Partner_Access');
IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
EXEC sp_executesql @sql;
GO

---------------------------------------------------------------------------------------------- GETOrganisationID v1.2: also accepts the login code
CREATE OR ALTER FUNCTION ACE.GETOrganisationID	(	
	@inCMD					varchar(10),  --- GETID / GETNAME
	@inFindOrganisation			varchar(81)   --- OrganisationsID, '/' + organisation name (up to 80 characters), or login code
) 
RETURNS nvarchar(100) 
WITH EXECUTE AS CALLER
AS 
--[Owner Rtisan Ltd 
--[Name			:	ACE_GETOrganisationID
--[Type			:	User Function
--[Purpose		:	Provide ID of given organisation
--[Version 1.2


--[ChangeLog
--[Version			Date		Author			Description
--[1.0				01/01/21	Rab				Initial release version 
--[1.1				01/11/26	Rab / Claude	@inFindOrganisation widened to 81 for 80-character names
--[1.2				01/11/26	Rab / Claude	falls back to the organisation login code (oLoginCode) when no ID matches


BEGIN

	declare		@retValue			varchar(100)
				

	IF 	@inCMD	=	'GETID'	BEGIN --- return ID for name
		if SUBSTRING(@inFindOrganisation,1,1)='/'  BEGIN --- look up using name
			select @retValue	= OrganisationsID 
			from ACE.Organisations 
			where oName		= 	substring(@inFindOrganisation,2,99)
		END  --- look up using name	
		ELSE BEGIN --- look up using ID		
			select @retValue	= OrganisationsID 
			from ACE.Organisations 
			where OrganisationsID		= 	@inFindOrganisation

			if @retValue is null	--- look up using login code
				select @retValue	= OrganisationsID 
				from ACE.Organisations 
				where oLoginCode		= 	upper(ltrim(rtrim(@inFindOrganisation)))
		END  --- look up using ID
	END --- return ID for name
	


	IF 	@inCMD	=	'GETNAME'	BEGIN --- return ID for name
		if SUBSTRING(@inFindOrganisation,1,1)='/'  BEGIN --- look up using name
			select @retValue	= oName 
			from ACE.Organisations 
			where oName		= 	substring(@inFindOrganisation,2,99)
		END  --- look up using name	
		ELSE BEGIN --- look up using ID		
			select @retValue	= oName 
			from ACE.Organisations 
			where OrganisationsID		= 	@inFindOrganisation

			if @retValue is null	--- look up using login code
				select @retValue	= oName 
				from ACE.Organisations 
				where oLoginCode		= 	upper(ltrim(rtrim(@inFindOrganisation)))
		END  --- look up using ID
	END --- return ID for name

	RETURN  (@retValue) 
	
END
GO
---------------------------------------------------------------------------------------------- access level
CREATE OR ALTER FUNCTION ACE.GetAccessLevel (@inUsersID nvarchar(20), @inOrganisationsID nvarchar(20))
RETURNS varchar(10)
AS
--[Owner Rtisan Ltd
--[Name     : ACE.GetAccessLevel
--[Purpose  : what a user may do in an organisation: Own (their organisation), Full / ReadOnly (partner grant), NULL (nothing)
--[Version 1.0  01/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @UserOrg nvarchar(20), @Level varchar(10);

    SELECT  @UserOrg = u.OrganisationsID
    FROM    ACE.Users u JOIN ACE.Keywords k ON k.KeywordsID = u.StatusID
    WHERE   u.UsersID = @inUsersID AND k.kName = 'Active';
    IF @UserOrg IS NULL RETURN NULL;                      -- unknown or inactive user
    IF @UserOrg = @inOrganisationsID RETURN 'Own';

    SELECT  TOP 1 @Level = pa.paLevel
    FROM    ACE.Partner_Access pa
    JOIN    ACE.Keywords k        ON k.KeywordsID = pa.StatusID AND k.kName = 'Active'
    JOIN    ACE.Organisations c   ON c.OrganisationsID = pa.ClientOrganisationsID
    WHERE   pa.UsersID = @inUsersID
    AND     pa.ClientOrganisationsID = @inOrganisationsID
    AND     pa.paRevokedDate IS NULL
    AND     (pa.paExpires IS NULL OR pa.paExpires > GETDATE())
    AND     c.ParentOrganisationsID = @UserOrg            -- still a client of the user's organisation
    ORDER   BY CASE pa.paLevel WHEN 'Full' THEN 0 ELSE 1 END;

    RETURN @Level;
END
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW ACE.Partner_Access_View
as
select      pa.Partner_AccessID,
            Partner             =   po.oName,
            PartnerCode         =   po.oLoginCode,
            pa.OrganisationsID,
            Client              =   co.oName,
            ClientCode          =   co.oLoginCode,
            pa.ClientOrganisationsID,
            pa.UsersID,
            PersonName          =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            UserID              =   u.uLoginAccount,
            JobTitle            =   u.uJobTitle,
            AccessLevel         =   pa.paLevel,
            pa.paExpires        as  Expires,
            GrantStatus         =   case when pa.paRevokedDate is not null                         then 'Revoked'
                                         when pa.paExpires is not null and pa.paExpires <= getdate() then 'Expired'
                                         when co.ParentOrganisationsID <> pa.OrganisationsID
                                           or co.ParentOrganisationsID is null                      then 'No longer a client'
                                         when ku.kName <> 'Active'                                  then 'User inactive'
                                         else 'Active' end,
            EffectiveLevel      =   ACE.GetAccessLevel(pa.UsersID, pa.ClientOrganisationsID),
            GrantedBy           =   coalesce(gb.uFullName, pa.paGrantedBy),
            pa.paGrantedDate    as  GrantedDate,
            RevokedBy           =   coalesce(rb.uFullName, pa.paRevokedBy),
            pa.paRevokedDate    as  RevokedDate
from        ACE.Partner_Access  pa
join        ACE.Organisations   po  on  po.OrganisationsID = pa.OrganisationsID
join        ACE.Organisations   co  on  co.OrganisationsID = pa.ClientOrganisationsID
join        ACE.Users           u   on  u.UsersID = pa.UsersID
left join   ACE.Keywords        ku  on  ku.KeywordsID = u.StatusID
left join   ACE.Users           gb  on  gb.UsersID = pa.paGrantedBy
left join   ACE.Users           rb  on  rb.UsersID = pa.paRevokedBy
GO

CREATE OR ALTER VIEW ACE.User_Access_View
as
select      u.UsersID,
            UserName            =   coalesce(nullif(u.uFullName, ''), u.uFirstName + ' ' + u.uLastName),
            UserID              =   u.uLoginAccount,
            HomeOrganisation    =   ho.oName,
            o.OrganisationsID,
            Organisation        =   o.oName,
            LoginCode           =   o.oLoginCode,
            AccessLevel         =   ACE.GetAccessLevel(u.UsersID, o.OrganisationsID),
            Via                 =   case when o.OrganisationsID = u.OrganisationsID then 'Own organisation' else 'Partner grant' end,
            Expires             =   ( select min(pa.paExpires) from ACE.Partner_Access pa
                                      where pa.UsersID = u.UsersID and pa.ClientOrganisationsID = o.OrganisationsID
                                      and pa.paRevokedDate is null )
from        ACE.Users           u
join        ACE.Organisations   ho  on  ho.OrganisationsID = u.OrganisationsID
join        ACE.Organisations   o   on  o.OrganisationsID = u.OrganisationsID
                                    or  o.OrganisationsID in (select pa.ClientOrganisationsID from ACE.Partner_Access pa where pa.UsersID = u.UsersID)
where       ACE.GetAccessLevel(u.UsersID, o.OrganisationsID) is not null
GO

---------------------------------------------------------------------------------------------- procedure
CREATE OR ALTER PROCEDURE ACE.Partner_Access_Manage (
        @inCmd          varchar(20),            -- GRANT | REVOKE | LIST
        @inOrg          varchar(81)   = null,   -- partner organisation (login code, OrganisationsID or '/Name')
        @inUser         varchar(60)   = null,   -- partner staff member: UsersID, email or user ID
        @inClient       varchar(81)   = null,   -- client organisation (login code, OrganisationsID or '/Name')
        @inLevel        varchar(10)   = null,   -- Full | ReadOnly
        @inExpires      datetime      = null,
        @inGrantedBy    nvarchar(20)  = null,   -- UsersID of the person granting / revoking (NULL = setup script)
        @inBy           varchar(20)   = 'System'
)
as

/*----------  testing code
    exec ACE.Partner_Access_Manage 'GRANT',  @inOrg = 'THEF', @inUser = '<consultant user ID>', @inClient = 'OURC', @inLevel = 'ReadOnly'
    exec ACE.Partner_Access_Manage 'REVOKE', @inOrg = 'THEF', @inUser = '<consultant user ID>', @inClient = 'OURC'
    exec ACE.Partner_Access_Manage 'LIST',   @inClient = 'OURC'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @OrgID      nvarchar(20),
            @ClientID   nvarchar(20),
            @UserID     nvarchar(20),
            @GrantID    nvarchar(20),
            @Role       varchar(50),
            @RoleOrg    nvarchar(20),
            @Active     varchar(20)     =   ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
            @Inactive   varchar(20)     =   ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Inactive'),
            @Now        datetime        =   getdate()

if @inCmd not in ('GRANT', 'REVOKE', 'LIST') BEGIN raiserror('Unknown command %s - use GRANT, REVOKE or LIST.', 16, 1, @inCmd); return 1; END

-- organisations: login code, OrganisationsID or /Name
select @OrgID    = coalesce(ACE.GETOrganisationID('GETID', @inOrg),
                            (select OrganisationsID from ACE.Organisations where oLoginCode = upper(trim(@inOrg))))
select @ClientID = coalesce(ACE.GETOrganisationID('GETID', @inClient),
                            (select OrganisationsID from ACE.Organisations where oLoginCode = upper(trim(@inClient))))

if @inCmd = 'LIST' BEGIN
    if @OrgID is null and @ClientID is null BEGIN raiserror('Give @inClient or @inOrg.', 16, 1); return 1; END
    select  * from ACE.Partner_Access_View
    where   (@ClientID is null or ClientOrganisationsID = @ClientID) and (@OrgID is null or OrganisationsID = @OrgID)
    order by Client, PersonName, GrantedDate
    return 0
END

if @OrgID    is null BEGIN raiserror('Partner organisation %s not found.', 16, 1, @inOrg);    return 1; END
if @ClientID is null BEGIN raiserror('Client organisation %s not found.', 16, 1, @inClient); return 1; END
if not exists (select 1 from ACE.Organisations where OrganisationsID = @ClientID and ParentOrganisationsID = @OrgID) BEGIN
    raiserror('%s is not a client of %s, so partner access cannot be given.', 16, 1, @inClient, @inOrg); return 1;
END

select  @UserID = UsersID from ACE.Users
where   OrganisationsID = @OrgID and ( UsersID = @inUser or uEmailAddress = lower(trim(@inUser)) or uLoginAccount = lower(trim(@inUser)) )
if @UserID is null BEGIN raiserror('User %s not found in the partner organisation.', 16, 1, @inUser); return 1; END

-- who is acting: PortalAdmin, or OrgAdmin of the partner or of the client
if @inGrantedBy is not null BEGIN
    select  @Role = k.kName, @RoleOrg = u.OrganisationsID
    from    ACE.Users u join ACE.Keywords k on k.KeywordsID = u.uRoleID
    join    ACE.Keywords ks on ks.KeywordsID = u.StatusID and ks.kName = 'Active'
    where   u.UsersID = @inGrantedBy
    if not ( @Role = 'PortalAdmin' or (@Role = 'OrgAdmin' and @RoleOrg in (@OrgID, @ClientID)) ) BEGIN
        raiserror('Only a Portal Admin, or an Org Admin of the partner or the client, can grant or revoke partner access.', 16, 1); return 1;
    END
END

select  @GrantID = Partner_AccessID
from    ACE.Partner_Access
where   UsersID = @UserID and ClientOrganisationsID = @ClientID and paRevokedDate is null and StatusID = @Active

---------------------------------------------------------------------------------------------- GRANT
if @inCmd = 'GRANT' BEGIN
    if @inLevel is null or @inLevel not in ('Full', 'ReadOnly') BEGIN raiserror('@inLevel must be Full or ReadOnly.', 16, 1); return 1; END
    if @inExpires is not null and @inExpires <= @Now BEGIN raiserror('@inExpires must be in the future.', 16, 1); return 1; END
    if not exists (select 1 from ACE.Users u join ACE.Keywords k on k.KeywordsID = u.StatusID where u.UsersID = @UserID and k.kName = 'Active') BEGIN
        raiserror('User %s is not active.', 16, 1, @inUser); return 1;
    END

    if @GrantID is null
        insert into ACE.Partner_Access (StatusID, OrganisationsID, UsersID, ClientOrganisationsID, paLevel, paExpires,
                                        paGrantedBy, paGrantedDate, Created, CreatedBy)
        values (@Active, @OrgID, @UserID, @ClientID, @inLevel, @inExpires, isnull(@inGrantedBy, 'Setup'), @Now, @Now, @inBy)
    else
        update  ACE.Partner_Access
        set     paLevel = @inLevel, paExpires = @inExpires, paGrantedBy = isnull(@inGrantedBy, 'Setup'), paGrantedDate = @Now,
                Modified = @Now, ModifiedBy = @inBy
        where   Partner_AccessID = @GrantID
END

---------------------------------------------------------------------------------------------- REVOKE
if @inCmd = 'REVOKE' BEGIN
    if @GrantID is null BEGIN raiserror('%s has no active access to %s.', 16, 1, @inUser, @inClient); return 1; END
    update  ACE.Partner_Access
    set     StatusID = @Inactive, paRevokedBy = isnull(@inGrantedBy, 'Setup'), paRevokedDate = @Now, Modified = @Now, ModifiedBy = @inBy
    where   Partner_AccessID = @GrantID
END

select  * from ACE.Partner_Access_View
where   UsersID = @UserID and ClientOrganisationsID = @ClientID
order by GrantedDate desc
return 0
GO

