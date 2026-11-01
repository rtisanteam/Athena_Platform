/*  31_ACE_getkeywordid_fix_schema_owner.sql
    1. ACE.GETKeywordID v1.2
       - looking up by organisation ID compared kName with @Kname, which was never set, so it always returned NULL
       - the organisation is now found with ACE.GETOrganisationID, so an ID, '/' + name or login code all work
       - tables are schema-qualified (ACE.Keywords), so premium copies use their own schema's tables
    2. The ACE schema is owned by AppLogin_ACE (was dbo), the same as premium schemas.
       AppLogin_ACE has CONTROL on the schema, which allows it to take ownership. Ownership replaces that grant.
       No ACE module uses EXECUTE AS or references objects in other schemas, so nothing else changes.
    Safe to run again.
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- GETKeywordID v1.2
CREATE OR ALTER FUNCTION ACE.GETKeywordID(	@inCMD					varchar(20),  -- GETID / GETNAME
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
		from	ACE.Keywords
		where	OrganisationsID		=	ACE.GETOrganisationID('GETID', @inOrganisationsID)
		and 	KCategoryName		=	@inKCategoryName
		and		KName				=	@inKName
	END --- return ID for name


	IF 	@inCMD	=	'GETNAME'	BEGIN --- return name for ID
		select	@retValue			= KName
		from	ACE.Keywords
		where	KeywordsID		=	@inOrganisationsID
	END --- return name for ID


	RETURN  (@retValue)
END
GO

---------------------------------------------------------------------------------------------- schema owner
DECLARE @Schema sysname = 'ACE', @Owner sysname = 'AppLogin_ACE';
IF (SELECT USER_NAME(principal_id) FROM sys.schemas WHERE name = @Schema) <> @Owner BEGIN
    EXEC ('ALTER AUTHORIZATION ON SCHEMA::' + @Schema + ' TO ' + @Owner);
    PRINT CONCAT('Schema ', @Schema, ' is now owned by ', @Owner, '.');
END
ELSE PRINT CONCAT('Schema ', @Schema, ' is already owned by ', @Owner, '.');
GO

---------------------------------------------------------------------------------------------- check
SELECT  ById        = ACE.GETKeywordID('GETID', ACE.GETOrganisationID('GETID', '/System'), 'RecordState', 'Active'),
        ByName      = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        ByCode      = ACE.GETKeywordID('GETID', 'SYST', 'RecordState', 'Active'),
        NameOfId    = ACE.GETKeywordID('GETNAME', ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), null, null),
        SchemaOwner = (SELECT USER_NAME(principal_id) FROM sys.schemas WHERE name = 'ACE');
GO
