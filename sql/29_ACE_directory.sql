/*  AthenaCE - organisation directory: routes sign-in to the schema that holds an organisation's data.

    Standard clients live in ACE. A premium client's data lives in its own schema (e.g. ACE_RVER); ACE keeps a
    directory entry for it: an Organisations row with its name, company code (oLoginCode) and oSchemaName.
    Sign-in is unchanged for the user - COMPANY CODE + USER ID + PASSWORD - the portal resolves the code first:

        EXEC ACE.Directory_Resolve 'RVER'   -> SchemaName ACE_RVER: call ACE_RVER.Logins_Manage / ACE_RVER.Session_Login ...
                                             -> SchemaName ACE:      call ACE.Logins_Manage / ACE.Session_Login ...

    ACE.Directory_Register  @inName, @inCode, @inSchema    add or update a premium client's directory entry (Portal Admin)
    ACE.Directory_Resolve   @inCode                         company code -> organisation and schema (no sign-in needed)
    ACE.Directory_View      organisations whose data is held in another schema
    Directory entries have no users, groups or data in ACE; the seeding in scripts 11 and 13 skips them.
    rebuild.ps1 -Schema <S> -PremiumOrgName ... -PremiumOrgCode ... creates the organisation in <S> and registers it here.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Directory_Register', '*', 'PortalAdmin', 'register a premium client schema'),
              ('Directory_Resolve',  '*', 'Public',      'sign-in step 0')) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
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
set nocount on
set xact_abort on
declare @SecError varchar(400) = ACE.Session_Check('Directory_Register', '*', null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = left(ACE.Session_UserID(), 20)

declare @Code varchar(20) = upper(trim(@inCode)), @Name varchar(80) = trim(@inName), @OrgID nvarchar(20), @Now datetime = getdate()
if isnull(@Name, '') = '' BEGIN raiserror('@inName is required.', 16, 1); return 1; END
if @Code is null or len(@Code) < 4 or @Code like '%[^A-Z0-9]%' BEGIN raiserror('Organisation codes are 4 to 20 letters or digits.', 16, 1); return 1; END
if schema_id(@inSchema) is null BEGIN raiserror('Schema %s does not exist.', 16, 1, @inSchema); return 1; END
if exists (select 1 from ACE.Organisations where oLoginCode = @Code and oName <> @Name) BEGIN
    raiserror('Organisation code %s is already used by another organisation.', 16, 1, @Code); return 1;
END

select @OrgID = OrganisationsID from ACE.Organisations where oName = @Name
if @OrgID is null
    insert into ACE.Organisations (StatusID, oName, oSchemaName, oTypeID, oAddress1, oPostCode, oCountry, oLoginCode, oNotes, Created, CreatedBy)
    values (ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Name, @inSchema,
            ACE.GETKeywordID('GETID', '/System', 'OrgType', 'Customer'), 'TBC', 'TBC', 'United Kingdom', @Code,
            concat('Premium client - data held in schema ', @inSchema, '. Directory entry only.'), @Now, @inBy)
else
    update ACE.Organisations set oSchemaName = @inSchema, oLoginCode = @Code, Modified = @Now, ModifiedBy = @inBy
    where  OrganisationsID = @OrgID and (isnull(oSchemaName, '') <> @inSchema or isnull(oLoginCode, '') <> @Code)

select Organisation = oName, LoginCode = oLoginCode, SchemaName = oSchemaName from ACE.Organisations where oName = @Name
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Directory_Resolve (@inCode varchar(81))
as
--[Purpose : sign-in step 0 - which schema holds the organisation with this company code (no row = unknown code)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
select  LoginCode = o.oLoginCode, Organisation = o.oName, SchemaName = isnull(nullif(o.oSchemaName, ''), 'ACE')
from    ACE.Organisations o join ACE.Keywords k on k.KeywordsID = o.StatusID
where   o.oLoginCode = upper(trim(@inCode)) and k.kName = 'Active'
return 0
GO

CREATE OR ALTER VIEW ACE.Directory_View
as
select  Organisation = o.oName, LoginCode = o.oLoginCode, SchemaName = o.oSchemaName, Status = k.kName, o.Created, o.oNotes
from    ACE.Organisations o left join ACE.Keywords k on k.KeywordsID = o.StatusID
where   isnull(o.oSchemaName, 'ACE') <> 'ACE'
GO
