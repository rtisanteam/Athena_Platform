-- Code: Procedure  Data_Upload  v1.2  A client's data file, from the workbook upload to the Data Harvester store
/*  STAGE    the portal sends the file's lines (a table-valued parameter, a few large batches) into <raw table>_Temp
    IMPORT   DHS_ImportFile without BULKIMPORT reads the staged lines; an earlier import of the same file is replaced;
             the upload is logged in Data_Uploads and every raw row gets a RawRowID
    MAP      saves changes to the column map (ForDataHub, titles, types ...), then BUILD with the store rebuilt
    BUILD    DHS_DataStoreBuild (which runs the validation), then the users' overrides are applied again
    OVERRIDE Accept (load it anyway) | Reject (keep it out, e.g. a warning) | Clear (undo) a row, with a reason
    OVERRIDERULE  the same for every row a rule flagged (e.g. reject all 3.05 warnings), or Clear them
    LOAD     DHS_DataStoreLoad: the store is refilled from the raw table, so the file is merged with the others
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Upload (
        @inCmd          varchar(12),                            -- STAGE | IMPORT | MAP | BUILD | OVERRIDE | OVERRIDERULE | LOAD
        @inWorkbookID   nvarchar(20)    = null,                 -- the workbook (its organisation's data set is used)
        @inQuestionID   nvarchar(20)    = null,                 -- IMPORT: the upload question
        @inLines        {[SchemaName]}.Data_Upload_Lines READONLY,  -- STAGE: the file's lines
        @inAppend       bit             = 0,                    -- STAGE: 0 = the first batch (starts the staging table again)
        @inFileName     varchar(200)    = null,                 -- IMPORT
        @inStorageURI   varchar(1000)   = null,                 -- IMPORT: where the file was saved
        @inDataDate     date            = null,                 -- IMPORT: the date the data relates to (required)
        @inFileDate     datetime        = null,                 -- IMPORT: the file's own date (last modified)
        @inPeriodStart  date            = null,                 -- IMPORT (default: the data date)
        @inPeriodEnd    date            = null,                 -- IMPORT
        @inJson         nvarchar(max)   = null,                 -- MAP: [{DataKey, ForDataHub, DesiredTitle, DesiredType, DesiredLength, DeDuplicateField, LoadIfNotNULL}]
        @inRebuild      bit             = 0,                    -- BUILD: rebuild the store (MAP always does)
        @inRowID        int             = null,                 -- OVERRIDE: RawRowID
        @inAction       varchar(10)     = null,                 -- OVERRIDE / OVERRIDERULE: Accept | Reject | Clear (Exclude = Reject)
        @inRuleCode     varchar(20)     = null,                 -- OVERRIDERULE: e.g. 3.05
        @inReason       nvarchar(500)   = null,                 -- OVERRIDE
        @inBy           varchar(60)     = 'System'
)
as
--[Purpose : a client's data file, from the workbook upload to the Data Harvester store
--[1.0              13/11/26    Rab / Claude    Initial release
--[1.2              20/11/26    Rab / Claude    data date (required) + file date; organisation and dates passed to DHS_ImportFile;
--[                                              the column problems kept on the upload; Reject (was Exclude); OVERRIDERULE
set nocount on
declare @Org nvarchar(20), @OrgName nvarchar(200), @Owner varchar(50), @Type varchar(70), @Sep varchar(1), @Header int,
        @Raw nvarchar(300), @Temp nvarchar(300), @sql nvarchar(max), @n int, @Now datetime = getdate(), @Msg nvarchar(2000),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
if @inCmd not in ('STAGE', 'IMPORT', 'MAP', 'BUILD', 'OVERRIDE', 'OVERRIDERULE', 'LOAD') BEGIN raiserror('Use STAGE, IMPORT, MAP, BUILD, OVERRIDE, OVERRIDERULE or LOAD.', 16, 1); return 1; END
if @inAction = 'Exclude' set @inAction = 'Reject'
if @inQuestionID is not null and @inWorkbookID is null select @inWorkbookID = WorkbooksID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID
select @Org = w.OrganisationsID, @OrgName = o.oName
from   {[SchemaName]}.Workbooks w join {[SchemaName]}.Organisations o on o.OrganisationsID = w.OrganisationsID where w.WorkbooksID = @inWorkbookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Data_Upload', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

-- the organisation's data set (made on its first upload: <name>_AR)
if not exists (select 1 from {[SchemaName]}.Data_Sets where OrganisationsID = @Org) BEGIN
    if @inCmd <> 'STAGE' BEGIN raiserror('No data has been uploaded for %s yet.', 16, 1, @OrgName); return 1; END
    insert into {[SchemaName]}.Data_Sets (StatusID, OrganisationsID, ReportOwner, ReportType, Created, CreatedBy)
    values (@Active, @Org, 'CFGC', concat(left(translate(trim(@OrgName), ' -.&''/', '______'), 60), '_AR'), @Now, @inBy)
END
select @Owner = ReportOwner, @Type = ReportType, @Sep = FieldSeparator, @Header = HeaderLine from {[SchemaName]}.Data_Sets where OrganisationsID = @Org
select @Raw  = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Raw_Data_', @Owner, '_', @Type))),
       @Temp = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Raw_Data_', @Owner, '_', @Type, '_Temp')))

BEGIN TRY
if @inCmd = 'STAGE' BEGIN
    if @inAppend = 0 or object_id(@Temp) is null BEGIN
        set @sql = concat('drop table if exists ', @Temp, '; create table ', @Temp, ' (LineNumber int not null primary key, LineText varchar(max) null);')
        exec (@sql)
    END
    set @sql = concat('insert into ', @Temp, ' (LineNumber, LineText) select LineNumber, LineText from @L; select @c = count(*) from ', @Temp)
    exec sp_executesql @sql, N'@L {[SchemaName]}.Data_Upload_Lines READONLY, @c int output', @L = @inLines, @c = @n output
    select ReportOwner = @Owner, ReportType = @Type, LinesStaged = @n
    return 0
END

if @inCmd = 'IMPORT' BEGIN
    set @inFileName = nullif(trim(replace(@inFileName, '''', '')), '')
    if @inFileName is null throw 50000, N'Give the file name.', 1
    if @inDataDate is null throw 50000, N'Give the data date: the date the data in the file relates to.', 1
    if object_id(@Temp) is null throw 50000, N'The file''s lines have not been sent yet (STAGE).', 1
    set @sql = concat('select @c = count(*) from ', @Temp)
    exec sp_executesql @sql, N'@c int output', @c = @n output
    declare @Start date = isnull(@inPeriodStart, @inDataDate)
    declare @End date = isnull(@inPeriodEnd, @Start)
    declare @ImportStarted datetime = getdate()
    -- the upload's log row (an earlier upload of the same file is replaced)
    delete {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @inFileName
    insert into {[SchemaName]}.Data_Uploads (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, ReportOwner, ReportType, SourceFileName,
           StorageURI, DataDate, FileDate, PeriodStart, PeriodEnd, LinesStaged, UploadStatus, UploadedBy, UploadedDate, Created, CreatedBy)
    values (@Active, @Org, @inWorkbookID, @inQuestionID, @Owner, @Type, @inFileName, @inStorageURI, @inDataDate, @inFileDate, @Start, @End, @n,
            'Staged', @inBy, @Now, @Now, @inBy)

    exec {[SchemaName]}.DHS_ImportFile @inFileName = @inFileName, @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL',
         @inPeriodStart = @Start, @inPeriodEnd = @End, @inFieldsep = @Sep, @inDataHeaderLine = @Header,
         @inOrganisationID = @Org, @inOrganisationName = @OrgName, @inDataDate = @inDataDate, @inFileDate = @inFileDate

    -- the column problems the import found (each mismatch and each missing column), for the screen
    declare @Issues nvarchar(max)
    select @Issues = string_agg(cast(MsgText as nvarchar(max)), char(10)) within group (order by MsgDate)
    from  (select distinct MsgDate, MsgText = trim(replace(replace(MsgText, '*** File and DB Check - ', ''), '  ', ' '))
           from   {[SchemaName]}.DHS_LogEvents
           where  MsgSource = 'DHS_ImportFile' and MsgDate >= @ImportStarted
           and   (MsgText like '*** File and DB Check - column mismatch : Column%' or MsgText like '*** File and DB Check - missing column%')) e

    -- every raw row gets a number, so a user can accept or reject it
    if object_id(@Raw) is not null and col_length(@Raw, 'RawRowID') is null BEGIN
        set @sql = concat('alter table ', @Raw, ' add RawRowID int identity(1, 1) not null')
        exec (@sql)
    END
    set @n = 0
    if object_id(@Raw) is not null BEGIN
        set @sql = concat('select @c = count(*) from ', @Raw, ' where SourceFileName = @f')
        exec sp_executesql @sql, N'@f varchar(200), @c int output', @f = @inFileName, @c = @n output
    END
    -- new data for this file: its earlier overrides no longer apply
    delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @inFileName
    update {[SchemaName]}.Data_Uploads set RowsImported = @n, UploadStatus = case when @n > 0 then 'Imported' else 'Failed' end,
           ColumnIssues = @Issues,
           Message = case when @n > 0 then null
                          when @Issues is not null then N'The file''s columns do not match this data set''s column map, so nothing was imported.'
                          else N'No rows were imported: see the Data Harvester event log (DHS_LogEvents).' end,
           Modified = @Now, ModifiedBy = @inBy
    where  ReportOwner = @Owner and ReportType = @Type and SourceFileName = @inFileName
    select * from {[SchemaName]}.Portal_Data_Uploads where ReportType = @Type and SourceFileName = @inFileName
    return 0
END

if @inCmd = 'MAP' BEGIN
    if isjson(@inJson) <> 1 throw 50000, N'No column map changes were given.', 1
    BEGIN TRAN
    update m set ForDataHub = j.ForDataHub, DesiredTitle = nullif(trim(j.DesiredTitle), ''), DesiredType = nullif(trim(j.DesiredType), ''),
                 DesiredLength = j.DesiredLength, DeDuplicateField = nullif(trim(j.DeDuplicateField), ''), LoadIfNotNULL = nullif(trim(j.LoadIfNotNULL), '')
    from   {[SchemaName]}.DHS_ConfigDataColumnMap m
    join   openjson(@inJson) with (DataKey varchar(200), ForDataHub int, DesiredTitle varchar(100), DesiredType varchar(50), DesiredLength int,
                                  DeDuplicateField varchar(10), LoadIfNotNULL varchar(10)) j on j.DataKey collate database_default = m.DataKey
    where  m.ReportOwner = @Owner and m.ReportType = @Type and isnull(m.ColumnType, '') <> 'System'
    COMMIT
    set @inRebuild = 1
    set @inCmd = 'BUILD'
END

if @inCmd = 'BUILD' BEGIN
    if object_id(@Raw) is null throw 50000, N'Upload a file first: there is no data to check.', 1
    declare @BuildCmd varchar(50) = case when @inRebuild = 1 then 'REBUILDSTORE' end
    exec {[SchemaName]}.DHS_DataStoreBuild @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL', @inCommand = @BuildCmd
    -- the users' decisions on rows, kept across checks
    if col_length(@Raw, 'RawRowID') is not null and exists (select 1 from {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type) BEGIN
        set @sql = concat('update r set DataValidationStatus = case o.OverrideAction when ''Accept'' then ''Accepted'' else ''Rejected'' end,',
                   ' DataValidation = left(concat(nullif(trim(trailing ''; '' from r.DataValidation), ''''), case when nullif(trim(trailing ''; '' from r.DataValidation), '''') is null then '''' else ''; '' end, ''['',',
                   ' case o.OverrideAction when ''Accept'' then ''Accepted'' else ''Rejected'' end, '' by '', o.OverriddenBy, ''] '', o.Reason), 2000)',
                   ' from ', @Raw, ' r join {[SchemaName]}.Data_Row_Overrides o on o.RawRowID = r.RawRowID and o.SourceFileName = r.SourceFileName',
                   ' where o.ReportOwner = @o and o.ReportType = @t')
        exec sp_executesql @sql, N'@o varchar(50), @t varchar(70)', @o = @Owner, @t = @Type
    END
    exec {[SchemaName]}.Data_Rows_View_Build
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Checked', Modified = @Now, ModifiedBy = @inBy
    where  ReportOwner = @Owner and ReportType = @Type and UploadStatus in ('Imported', 'Checked', 'Loaded')
    select * from {[SchemaName]}.Data_Validation_View where ReportType = @Type and OrganisationsID = @Org order by SortOrder, RuleCode
    return 0
END

if @inCmd = 'OVERRIDE' BEGIN
    if isnull(@inAction, '') not in ('Accept', 'Reject', 'Clear') throw 50000, N'Use Accept, Reject or Clear.', 1
    if col_length(@Raw, 'RawRowID') is null throw 50000, N'Rows can be overridden once a file has been uploaded here.', 1
    declare @File varchar(200), @St varchar(10), @Val varchar(2000)
    set @sql = concat('select @f = SourceFileName, @s = DataValidationStatus, @v = DataValidation from ', @Raw, ' where RawRowID = @id')
    exec sp_executesql @sql, N'@id int, @f varchar(200) output, @s varchar(10) output, @v varchar(2000) output',
         @id = @inRowID, @f = @File output, @s = @St output, @v = @Val output
    if @File is null throw 50000, N'Row not found.', 1
    if @inAction <> 'Clear' and nullif(trim(@inReason), '') is null throw 50000, N'Give a reason.', 1
    BEGIN TRAN
    -- the row's own validation result, from before any override
    select @St = OriginalStatus, @Val = OriginalValidation
    from   {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @File and RawRowID = @inRowID
    delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @File and RawRowID = @inRowID
    if @inAction = 'Clear'
        set @sql = concat('update ', @Raw, ' set DataValidationStatus = @s, DataValidation = @v where RawRowID = @id')
    ELSE BEGIN
        insert into {[SchemaName]}.Data_Row_Overrides (StatusID, OrganisationsID, ReportOwner, ReportType, SourceFileName, RawRowID, OverrideAction, Reason,
               OriginalStatus, OriginalValidation, OverriddenBy, OverriddenDate, Created, CreatedBy)
        values (@Active, @Org, @Owner, @Type, @File, @inRowID, @inAction, trim(@inReason), @St, @Val, @inBy, @Now, @Now, @inBy)
        set @sql = concat('update ', @Raw, ' set DataValidationStatus = case @a when ''Accept'' then ''Accepted'' else ''Rejected'' end,',
                   ' DataValidation = left(concat(nullif(trim(trailing ''; '' from @v), ''''), case when nullif(trim(trailing ''; '' from @v), '''') is null then '''' else ''; '' end, ''['', case @a when ''Accept'' then ''Accepted'' else ''Rejected'' end,',
                   ' '' by '', @by, ''] '', @r), 2000) where RawRowID = @id')
    END
    exec sp_executesql @sql, N'@id int, @s varchar(10), @v varchar(2000), @a varchar(10), @by varchar(60), @r nvarchar(500)',
         @id = @inRowID, @s = @St, @v = @Val, @a = @inAction, @by = @inBy, @r = @inReason
    COMMIT
    select RawRowID = @inRowID, SourceFileName = @File, Action = @inAction
    return 0
END

if @inCmd = 'OVERRIDERULE' BEGIN
    -- every row one rule flagged: Reject (e.g. all its warnings), Accept (e.g. all its rejections) or Clear the decisions made this way
    if isnull(@inAction, '') not in ('Accept', 'Reject', 'Clear') throw 50000, N'Use Accept, Reject or Clear.', 1
    if nullif(trim(@inRuleCode), '') is null throw 50000, N'Give the rule (e.g. 3.05).', 1
    if col_length(@Raw, 'RawRowID') is null throw 50000, N'Rows can be overridden once a file has been uploaded here.', 1
    if @inAction <> 'Clear' and nullif(trim(@inReason), '') is null throw 50000, N'Give a reason.', 1
    declare @Tag varchar(30) = concat('[', trim(@inRuleCode), ']'), @Done int
    BEGIN TRAN
    if @inAction = 'Clear' BEGIN
        set @sql = concat('update r set DataValidationStatus = o.OriginalStatus, DataValidation = o.OriginalValidation from ', @Raw, ' r',
                   ' join {[SchemaName]}.Data_Row_Overrides o on o.RawRowID = r.RawRowID and o.SourceFileName = r.SourceFileName',
                   ' where o.ReportOwner = @o and o.ReportType = @t and charindex(@tag, o.OriginalValidation) > 0')
        exec sp_executesql @sql, N'@o varchar(50), @t varchar(70), @tag varchar(30)', @o = @Owner, @t = @Type, @tag = @Tag
        delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and charindex(@Tag, OriginalValidation) > 0
        set @Done = @@rowcount
    END
    ELSE BEGIN
        -- Reject takes the rows the rule warned about; Accept the rows it rejected (rows already decided are left as they are)
        set @sql = concat('insert into {[SchemaName]}.Data_Row_Overrides (StatusID, OrganisationsID, ReportOwner, ReportType, SourceFileName, RawRowID,',
                   ' OverrideAction, Reason, OriginalStatus, OriginalValidation, OverriddenBy, OverriddenDate, Created, CreatedBy)',
                   ' select @act, @org, @o, @t, r.SourceFileName, r.RawRowID, @a, @r, r.DataValidationStatus, r.DataValidation, @by, @now, @now, @by',
                   ' from ', @Raw, ' r where charindex(@tag, r.DataValidation) > 0',
                   ' and r.DataValidationStatus = case @a when ''Reject'' then ''Warned'' else ''Rejected'' end',
                   ' and not exists (select 1 from {[SchemaName]}.Data_Row_Overrides x where x.ReportOwner = @o and x.ReportType = @t',
                   ' and x.SourceFileName = r.SourceFileName and x.RawRowID = r.RawRowID);',
                   ' select @n = @@rowcount;',
                   ' update r set DataValidationStatus = case @a when ''Accept'' then ''Accepted'' else ''Rejected'' end,',
                   ' DataValidation = left(concat(nullif(trim(trailing ''; '' from o.OriginalValidation), ''''), ''; ['', case @a when ''Accept'' then ''Accepted'' else ''Rejected'' end,',
                   ' '' by '', @by, ''] '', @r), 2000)',
                   ' from ', @Raw, ' r join {[SchemaName]}.Data_Row_Overrides o on o.RawRowID = r.RawRowID and o.SourceFileName = r.SourceFileName',
                   ' where o.ReportOwner = @o and o.ReportType = @t and o.OverriddenDate = @now and o.OverrideAction = @a and charindex(@tag, o.OriginalValidation) > 0')
        exec sp_executesql @sql, N'@act nvarchar(20), @org nvarchar(20), @o varchar(50), @t varchar(70), @a varchar(10), @r nvarchar(500), @by varchar(60), @now datetime, @tag varchar(30), @n int output',
             @act = @Active, @org = @Org, @o = @Owner, @t = @Type, @a = @inAction, @r = @inReason, @by = @inBy, @now = @Now, @tag = @Tag, @n = @Done output
    END
    COMMIT
    select RuleCode = @inRuleCode, Action = @inAction, Rows = @Done
    return 0
END

if @inCmd = 'LOAD' BEGIN    if object_id(@Raw) is null throw 50000, N'Upload a file first: there is no data to load.', 1
    if object_id(concat('{[SchemaName]}.DHS_AData_Store_', @Owner, '_', @Type)) is null
        exec {[SchemaName]}.DHS_DataStoreBuild @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL'
    exec {[SchemaName]}.DHS_DataStoreLoad @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL'
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Loaded', Modified = @Now, ModifiedBy = @inBy
    where  ReportOwner = @Owner and ReportType = @Type and UploadStatus in ('Imported', 'Checked', 'Loaded')
    select top 1 ReportType, RowsLoaded = RowsCounted, LoadedDate = ProcessDate from {[SchemaName]}.DHS_LogValidation
    where  ReportType = @Type and Step = 'Load' order by ProcessDate desc, ID desc
    return 0
END
END TRY
BEGIN CATCH
    if @@TRANCOUNT > 0 ROLLBACK;
    set @Msg = error_message()
    if @inCmd = 'IMPORT' and @inFileName is not null
        update {[SchemaName]}.Data_Uploads set UploadStatus = 'Failed', Message = left(@Msg, 2000), Modified = @Now, ModifiedBy = @inBy
        where  ReportOwner = @Owner and ReportType = @Type and SourceFileName = @inFileName;
    THROW;
END CATCH
