/*  40_ACE_organisation_admin.sql  (release 6.11.2.002 - admin screens)

    ACE.Organisations_Edit - what an organisation's Org Admin can do from the portal:
        'ADDCHILD'  @inOrg = the parent (the organisation they are working in), @inName [, address, email, website, notes]
                    adds a Customer organisation reporting into it, with a company code and the default groups.
        'UPDATE'    @inOrg [, @inName, address fields, @inEmail, @inWebsite, @inNotes]   the organisation's details
    (Creating a new top-level customer, and moving an organisation to another tree, stay with Portal Admins:
     Organisations_Manage ADD / SETPARENT.)
    ACE.Portal_Organisation_Settings - the session organisation's details, logo and sign-in policy, for the settings screen.
    Safe to run again.
*/
SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE ACE.Organisations_Edit (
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
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Organisations_Edit', @inCmd, ACE.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @Org nvarchar(20) = ACE.GETOrganisationID('GETID', @inOrg), @New nvarchar(20), @Now datetime = getdate()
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
    if exists (select 1 from ACE.Organisations where oName = @inName) BEGIN raiserror('There is already an organisation called "%s".', 16, 1, @inName); return 1; END
    BEGIN TRAN
        insert into ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, ParentOrganisationsID, oAddress1, oAddress2, oTown, oCounty,
                                       oPostCode, oCountry, oEmail, oWebsite, oNotes, Created, CreatedBy)
        select  ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inName, p.oSchemaName,
                ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'), p.OrganisationsID,
                coalesce(nullif(trim(@inAddress1), ''), 'TBC'), nullif(trim(@inAddress2), ''), nullif(trim(@inTown), ''), nullif(trim(@inCounty), ''),
                coalesce(nullif(trim(@inPostCode), ''), 'TBC'), coalesce(nullif(trim(@inCountry), ''), p.oCountry, 'United Kingdom'),
                nullif(trim(@inEmail), ''), nullif(trim(@inWebsite), ''), nullif(trim(@inNotes), ''), @Now, left(@inBy, 20)
        from    ACE.Organisations p where p.OrganisationsID = @Org
        set @New = ACE.GETOrganisationID('GETID', '/' + @inName)
        update ACE.Organisations set oLoginCode = ACE.GenerateOrgCode(oName, OrganisationsID) where OrganisationsID = @New and oLoginCode is null
        insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select  k.StatusID, @New, k.kName, k.kDescription, @Now, left(@inBy, 20)
        from    ACE.Keywords k
        where   k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'DefaultGroup'
        order   by k.kOrder
    COMMIT
    select * from ACE.Organisations_Tree_View where OrganisationsID = @New
    return 0
END

-- UPDATE: only what is given; empty text clears an optional field
if @inName is not null and exists (select 1 from ACE.Organisations where oName = @inName and OrganisationsID <> @Org) BEGIN
    raiserror('There is already an organisation called "%s".', 16, 1, @inName); return 1;
END
update  ACE.Organisations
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
select * from ACE.Organisations_Tree_View where OrganisationsID = @Org
return 0
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Organisations_Edit', '*', 'OrgAdmin', 'add an organisation below your own; edit your organisation''s details')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

CREATE OR ALTER VIEW ACE.Portal_Organisation_Settings
as
select      o.OrganisationsID, Organisation = o.oName, LoginCode = o.oLoginCode, OrgType = kt.kName,
            ReportsInto = p.oName,
            Address1 = o.oAddress1, Address2 = o.oAddress2, Town = o.oTown, County = o.oCounty, PostCode = o.oPostCode, Country = o.oCountry,
            Email = o.oEmail, Website = o.oWebsite, Notes = o.oNotes, LogoPath = o.oLogoPath,
            PasswordExpiryDays = o.oPasswordExpiryDays, TwoFactorDays = o.oTwoFactorDays, Force2FA = o.oForce2FA
from        ACE.Organisations o
left join   ACE.Organisations p  on p.OrganisationsID = o.ParentOrganisationsID
left join   ACE.Keywords      kt on kt.KeywordsID = o.oTypeID
where       o.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))
GO
