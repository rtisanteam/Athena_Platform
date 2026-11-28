-- Code: Procedure  Data_Check  v1.1  A file check (Tools > Check a file): a data set of its own for checking a file outside the workbook
/*  A file check runs a client's file through the same steps as the workbook's data import (Data_Upload: upload, column map,
    checks, load; Data_Process: the processed data), but into a data set of its own, so nothing touches the workbook's data:
    a Data_Sets row with a CheckName, ReportOwner CFGC (so the standard checks apply) and ReportType CHK_000001, CHK_000002 ...
    Its raw table, data store, processed data and column map are therefore its own. The data import procedures are given
    @inDataSetID (an upload of a check finds it by itself).
    NEW     @inPlaybookID (the workbook whose checks and calculations it uses), @inFileKind, @inName (unique for the
            organisation): the data set, with a copy of the column map of the organisation's own data set of that kind (so
            the headings known already match); at most @Max (4) checks per organisation: delete one to make space
    DELETE  @inDataSetID: its tables and views are dropped, and its column map, uploads, history and decisions removed
    The list is the view Portal_Data_Checks.
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Check (
        @inCmd          varchar(10),                            -- NEW | DELETE
        @inPlaybookID   nvarchar(20)    = null,                 -- NEW: the workbook (Playbooks, Workbook level) whose rules it uses
        @inFileKind     varchar(30)     = 'Transactions',       -- NEW: the kind of file (DataFileKind)
        @inName         nvarchar(100)   = null,                 -- NEW: the name people give it
        @inDataSetID    nvarchar(20)    = null,                 -- DELETE: the check (Data_Sets)
        @inBy           varchar(60)     = 'System'
)
as
--[Purpose : a file check: its own data set, made with a copy of the column map, and removed with all its tables
--[1.0              28/11/26    Rab / Claude    Initial release (phase 1: one file per check; at most 4 checks per organisation)
--[1.1              28/11/26    Rab / Claude    any schema: the owner is CFGC in CFG and the schema's name elsewhere (ACE)
set nocount on
set xact_abort on
declare @Max int = 4,                                           -- checks an organisation can have at once (Rab, 28 Nov 2026)
        @Org nvarchar(20), @Owner varchar(50) = case '{[SchemaName]}' when 'CFG' then 'CFGC' else '{[SchemaName]}' end, @Type varchar(70), @ProdType varchar(70), @Sep varchar(1), @Header int, @Page int,
        @Now datetime = getdate(), @Msg nvarchar(2000), @sql nvarchar(max), @n int, @Name sysname, @Kind char(2),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('NEW', 'DELETE') BEGIN raiserror('Use NEW or DELETE.', 16, 1); return 1; END

BEGIN TRY
if @inCmd = 'NEW' BEGIN
    select @Org = OrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and {[SchemaName]}.KWName(LevelID) = 'Workbook'
    if @Org is null throw 50000, N'Choose the workbook whose checks and calculations the file check uses.', 1
END
else BEGIN
    select @Org = OrganisationsID, @Owner = ReportOwner, @Type = ReportType
    from   {[SchemaName]}.Data_Sets where Data_SetsID = @inDataSetID and CheckName is not null
    if @Org is null throw 50000, N'File check not found.', 1
END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Data_Check', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

---------------------------------------------------------------------------------------------- NEW
if @inCmd = 'NEW' BEGIN
    set @inName = nullif(trim(@inName), '')
    set @inFileKind = coalesce(nullif(trim(@inFileKind), ''), 'Transactions')
    if @inName is null throw 50000, N'Give the check a name.', 1
    if {[SchemaName]}.GETKeywordID('GETID', '/System', 'DataFileKind', @inFileKind) is null throw 50000, N'Choose the kind of file.', 1
    if exists (select 1 from {[SchemaName]}.Data_Sets where OrganisationsID = @Org and CheckName = @inName)
        throw 50000, N'There is a check with this name already: give it another name.', 1
    select @n = count(*) from {[SchemaName]}.Data_Sets where OrganisationsID = @Org and CheckName is not null
    if @n >= @Max BEGIN
        set @Msg = concat(N'There are ', @n, N' file checks already (', @Max, N' at most): delete one to make space.');
        throw 50000, @Msg, 1
    END
    -- the organisation's own data set of this kind: its file settings and its column map are the starting point
    select @ProdType = ReportType, @Sep = FieldSeparator, @Header = HeaderLine, @Page = CodePage
    from   {[SchemaName]}.Data_Sets where OrganisationsID = @Org and FileKind = @inFileKind and CheckName is null and ReportOwner = @Owner
    BEGIN TRAN
    -- the next number (across every organisation: the tables are named after it)
    select @n = isnull(max(try_cast(substring(ReportType, 5, 10) as int)), 0) + 1
    from   {[SchemaName]}.Data_Sets with (updlock, holdlock) where ReportType like 'CHK[_]%'
    set @Type = concat('CHK_', format(@n, '000000'))
    insert into {[SchemaName]}.Data_Sets (StatusID, OrganisationsID, FileKind, ReportOwner, ReportType, FieldSeparator, HeaderLine, CodePage,
           CheckName, CheckPlaybookID, CheckSeries, Created, CreatedBy)
    values (@Active, @Org, @inFileKind, @Owner, @Type, isnull(@Sep, '~'), isnull(@Header, 1), isnull(@Page, 1252),
            @inName, @inPlaybookID, 0, @Now, @inBy)
    select @inDataSetID = Data_SetsID from {[SchemaName]}.Data_Sets where ReportOwner = @Owner and ReportType = @Type
    -- the column map: a copy of the organisation's, renamed to the check's tables and keys
    if @ProdType is not null BEGIN
        declare @From varchar(150) = concat(@Owner, '_', @ProdType), @To varchar(150) = concat(@Owner, '_', @Type)
        insert into {[SchemaName]}.DHS_ConfigDataColumnMap (ColumnType, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart,
               SourcePeriodEnd, SourceTable, SourceView, DataKey, SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength,
               DHRAWColumnName, DHColumnName, ForDataHub, DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL,
               ForHubAutoDetect, SourceColumnHeader, SourceColumnAliases, MapConfirmed, MapConfirmedBy)
        select ColumnType, ReportOwner, @Type, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd,
               replace(SourceTable, @From, @To), replace(SourceView, @From, @To),
               case when DataKey like @From + '[_]%' then concat(@To, substring(DataKey, len(@From) + 1, 200)) else DataKey end,
               SourceColumnNumber, SourceColumnName, SourceColumnType, SourceColumnLength, DHRAWColumnName, DHColumnName, ForDataHub,
               DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL, ForHubAutoDetect, SourceColumnHeader,
               SourceColumnAliases, MapConfirmed, MapConfirmedBy
        from   {[SchemaName]}.DHS_ConfigDataColumnMap
        where  ReportOwner = @Owner and ReportType = @ProdType
        set @n = @@rowcount
    END
    COMMIT
    set @Msg = concat(N'File check started: ', @inName, N' (', @inFileKind, N' file, ', @Type, N'), with the checks and calculations of workbook ',
                      (select ShortName from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID), N'. ',
                      case when @ProdType is null then N'The organisation has no column map for this kind of file yet: the first file builds one.'
                           else concat(N'Column map copied from ', @ProdType, N' (', @n, N' rows).') end)
    exec {[SchemaName]}.Notes_Log @inTable = 'Data_Sets', @inID = @inDataSetID, @inBy = @inBy, @inText = @Msg
    select Data_SetsID = @inDataSetID, ReportType = @Type, CheckName = @inName
    return 0
END

---------------------------------------------------------------------------------------------- DELETE
if @inCmd = 'DELETE' BEGIN
    if @Type not like 'CHK[_]%' throw 50000, N'Only a file check can be deleted here.', 1
    -- its tables and views: <anything>_CFGC_CHK_000001 and <anything>_CFGC_CHK_000001_<anything> (e.g. _Temp, _Replaced)
    declare @Objects table (Name sysname, Kind char(2))
    insert @Objects
    select o.name, o.type from sys.objects o
    where  o.schema_id = schema_id('{[SchemaName]}') and o.type in ('U', 'V')
    and   (o.name like concat('%[_]', @Owner, '[_]', replace(@Type, '_', '[_]')) or o.name like concat('%[_]', @Owner, '[_]', replace(@Type, '_', '[_]'), '[_]%'))
    BEGIN TRAN
    declare d cursor local fast_forward for select Name, Kind from @Objects order by case Kind when 'V' then 0 else 1 end
    open d; fetch next from d into @Name, @Kind
    while @@fetch_status = 0 BEGIN
        set @sql = concat(case @Kind when 'V' then 'drop view ' else 'drop table ' end, '{[SchemaName]}.', quotename(@Name))
        exec (@sql)
        fetch next from d into @Name, @Kind
    END
    close d; deallocate d
    delete e from {[SchemaName]}.Data_Upload_Events e join {[SchemaName]}.Data_Uploads u on u.Data_UploadsID = e.Data_UploadsID
    where  u.ReportOwner = @Owner and u.ReportType = @Type
    delete c from {[SchemaName]}.Data_Upload_Columns c join {[SchemaName]}.Data_Uploads u on u.Data_UploadsID = c.Data_UploadsID
    where  u.ReportOwner = @Owner and u.ReportType = @Type
    delete {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.Data_Rule_Overrides where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.DHS_ConfigDataColumnMap where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.DHS_LogValidation where ReportType = @Type
    delete {[SchemaName]}.DHS_LogDataProcessing where ReportType = @Type
    delete {[SchemaName]}.Data_Sets where Data_SetsID = @inDataSetID
    COMMIT
    -- the rows view joins every data set's raw view: rebuilt without this one
    exec {[SchemaName]}.Data_Rows_View_Build
    select Data_SetsID = @inDataSetID, ReportType = @Type, ObjectsDropped = (select count(*) from @Objects)
    return 0
END
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
