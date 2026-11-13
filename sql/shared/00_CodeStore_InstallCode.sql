/*  00_CodeStore_InstallCode.sql  (shared, {[SchemaName]} template - Rtisan platform 6.11.13)

    Installs a procedure, view or function whose code is kept in {[SchemaName]}.CodeStore, the counterpart of
    CodeStore_InstallTable. The code is one CREATE OR ALTER statement written for any schema: {[SchemaName]} stands for
    the schema (in names, in dynamic SQL strings and in SESSION_CONTEXT keys) and is replaced with this procedure's own
    schema when it is installed, so the same CodeStore item installs into ACE, CFG or a premium schema.
        CSCategory   Procedure | View | Function
        CSName       the object's name
        CSVersion    the latest version is installed unless one is given
    EXEC {[SchemaName]}.CodeStore_InstallCode 'Data_Upload'                    -- latest version, any code category
    EXEC {[SchemaName]}.CodeStore_InstallCode 'Data_Upload', 'Procedure', 1.0  -- a given version
    sql/shared/install-code.ps1 stores a folder of code files in CodeStore and installs each.
    Not available from the portal (Security_Permissions has no row, so it is denied).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.CodeStore_InstallCode (
        @inName         sysname,
        @inCategory     varchar(20) = null,
        @inVersion      real        = null
)
as
--[ChangeLog
--[1.0              13/11/26    Rab / Claude    Initial release
set nocount on
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('CodeStore_InstallCode', 'INSTALL', null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

-- the placeholder is built in two parts, so installing this procedure does not replace it
declare @Placeholder nvarchar(20) = N'{[Schema' + N'Name]}', @Schema sysname = OBJECT_SCHEMA_NAME(@@PROCID),
        @Code nvarchar(max), @Cat varchar(20), @Ver real, @Sys nvarchar(20) = {[SchemaName]}.GETOrganisationID('GETID', '/System')

select  top 1 @Code = CSCodeString, @Cat = CSCategory, @Ver = CSVersion
from    {[SchemaName]}.CodeStore
where   OrganisationsID = @Sys and CSName = @inName
and     CSCategory in ('Procedure', 'View', 'Function') and (@inCategory is null or CSCategory = @inCategory)
and     (@inVersion is null or CSVersion = @inVersion)
order   by CSVersion desc
if @Code is null BEGIN raiserror('No code for %s in CodeStore.', 16, 1, @inName); return 1; END

set @Code = replace(@Code, @Placeholder, @Schema)
exec sp_executesql @Code
print concat('Installed ', @Schema, '.', @inName, ' (', @Cat, ' v', @Ver, ').')
return 0
GO
