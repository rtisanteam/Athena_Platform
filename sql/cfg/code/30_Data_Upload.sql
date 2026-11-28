-- Code: Procedure  Data_Upload  v3.1  A client's data file, from the workbook upload to the Data Harvester store
/*  The portal reads the file itself (CSV or Excel) and works by column NAME; DHS_ImportFile still works by position, but
    the portal always sends the columns in the column map's own order, so the order in the client's file does not matter.
    PROFILE     records the upload and its columns (header as it is, a unique key, longest value, samples) with the field
                each matched (by key or by an alias); Mapped when every column matched, otherwise Needs mapping.
                An earlier upload with the same file name OR data date is replaced by this one: when this one is LOADED.
    MAPCOLUMNS  for each file column: Map (to an existing field) or Add (a new field in the column map, with its settings);
                a column mapped by hand to a field with another key becomes an alias of that field, so the next file matches
    REJECTFILE  the upload is rejected (with a reason); its rows are taken out, and any upload it was replacing is put back
    STAGE       the portal sends the rows (already in map order, the first line the map keys) into <raw table>_Temp
    IMPORT      the rows of the uploads it replaces are set aside (Data_Upload_Hold), so they are out of the checks; then
                DHS_ImportFile reads the staged lines; every raw row gets a RawRowID
    MAP         saves changes to the column map (ForDataHub, titles, types ...), then BUILD with the store rebuilt; each
                loaded column's store field confirmed (Confirmed: MapConfirmed / By); only confirmations changed: no rebuild
    BUILD       DHS_DataStoreBuild (which runs the validation), then the users' overrides are applied again
    OVERRIDE    Include (load it although a check flagged it) | Exclude (keep it out, e.g. a warning) | Clear (undo) a row, with
                a reason; not on a loaded file (it is read-only: upload a replacement to change its data)
    OVERRIDERULE  the same for every row a rule flagged (e.g. exclude all 3.05 warnings), or Clear them
    LOAD        in one transaction: the uploads being replaced are Superseded (their set-aside rows deleted), then
                DHS_DataStoreLoad refills the store from the raw table, and each file's rows loaded are recorded
    Every step is written to the file's history (Data_Upload_Events).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Upload (
        @inCmd          varchar(12),                            -- PROFILE | MAPCOLUMNS | REJECTFILE | STAGE | IMPORT | MAP | BUILD | OVERRIDE | OVERRIDERULE | LOAD
        @inWorkbookID   nvarchar(20)    = null,                 -- the workbook (its organisation's data set is used) - the old engine
        @inQuestionID   nvarchar(20)    = null,                 -- PROFILE: the upload question - the old engine
        @inPlaybookID   nvarchar(20)    = null,                 -- the workbook (Playbooks, Workbook level) - the restructured engine
        @inAnswerDataID nvarchar(20)    = null,                 -- PROFILE: the workbook's upload item (Playbooks_AnswerData)
        @inFileKind     varchar(30)     = null,                 -- which file (DataFileKind): Transactions (default) | Supplier ... - each
                                                                -- kind has its own data set, tables and column map; the upload item's
                                                                -- own kind, or the upload's, when those are given
        @inDataSetID    nvarchar(20)    = null,                 -- a file check (Data_Sets with a CheckName): its own data set instead of the
                                                                -- organisation's, with its workbook's rules and kind of file (2.9)
        @inUploadID     nvarchar(20)    = null,                 -- MAPCOLUMNS, REJECTFILE, IMPORT: the upload (Data_Uploads)
        @inLines        {[SchemaName]}.Data_Upload_Lines READONLY,  -- STAGE: the lines
        @inAppend       bit             = 0,                    -- STAGE: 0 = the first batch (starts the staging table again)
        @inFileName     varchar(200)    = null,                 -- PROFILE
        @inStorageURI   varchar(1000)   = null,                 -- PROFILE: where the file was saved
        @inFormat       varchar(100)    = null,                 -- PROFILE: how the portal read it
        @inRows         int             = null,                 -- PROFILE: data rows in the file
        @inDataDate     date            = null,                 -- PROFILE: the date the data relates to (required)
        @inFileDate     datetime        = null,                 -- PROFILE: the file's own date (last modified)
        @inPeriodStart  date            = null,                 -- PROFILE (default: the data date)
        @inPeriodEnd    date            = null,                 -- PROFILE
        @inJson         nvarchar(max)   = null,                 -- PROFILE: the columns; MAPCOLUMNS: the decisions; MAP: the map changes
        @inRebuild      bit             = 0,                    -- BUILD: rebuild the store (MAP always does)
        @inRowID        int             = null,                 -- OVERRIDE: RawRowID
        @inAction       varchar(10)     = null,                 -- OVERRIDE / OVERRIDERULE: Include | Exclude | Clear (Accept, Reject: the old names)
        @inRuleCode     varchar(20)     = null,                 -- OVERRIDERULE: e.g. 3.05
        @inReason       nvarchar(500)   = null,                 -- OVERRIDE, REJECTFILE
        @inBy           varchar(60)     = 'System'
)
as
--[Purpose : a client's data file, from the workbook upload to the Data Harvester store
--[1.0              13/11/26    Rab / Claude    Initial release
--[1.2              20/11/26    Rab / Claude    data date (required) + file date; organisation and dates passed to DHS_ImportFile;
--[                                              the column problems kept on the upload; Reject (was Exclude); OVERRIDERULE
--[2.0              20/11/26    Rab / Claude    columns matched by name: PROFILE, MAPCOLUMNS, REJECTFILE; IMPORT from a mapped upload
--[                                              row decisions are Include / Exclude (were Accept / Reject)
--[2.1              21/11/26    Rab / Claude    replace by file name or data date at LOAD (Superseded); rows set aside meanwhile;
--[                                              a loaded file is read-only; each file's history (Data_Upload_Events)
--[2.2              26/11/26    Rab / Claude    the restructured engine (@inPlaybookID, @inAnswerDataID); a data set per kind of file (@inFileKind:
--[                                              Transactions, Supplier ...), each with its own tables, column map and checks
--[2.3              26/11/26    Rab / Claude    REJECTFILE also clears the workbook's upload item (the question can take a new file)
--[2.4              26/11/26    Rab / Claude    LOAD: a workbook question whose file was loaded is cleared for the next file (date, file, comment)
--[2.5              26/11/26    Rab / Claude    IMPORT: the workbook question's data date is cleared, so a file cannot be uploaded over it by accident
--[2.6              26/11/26    Rab / Claude    the data date belongs to the file: set on the question at PROFILE, cleared on REJECTFILE and LOAD (the 2.5
--[                                              clear at IMPORT is gone); one file at a time on a workbook question
--[2.7              26/11/26    Rab / Claude    #Files in the database's collation (the server's default differs: BUILD and LOAD failed there)
--[2.8              27/11/26    Rab / Claude    MAP: each loaded column's store field confirmed (MapConfirmed); names checked (letters, digits, _;
--[                                              one column per name); only confirmations changed: saved without rebuilding the store
--[2.9              28/11/26    Rab / Claude    @inDataSetID: a file check (Tools > Check a file) uses its own data set; an upload of a check
--[                                              finds it by itself; a check takes one file (remove it to upload another)
--[3.0              28/11/26    Rab / Claude    any schema: a new data set's owner is CFGC in CFG (as before) and the schema's name elsewhere (ACE)
--[3.1              28/11/26    Rab / Claude    LOAD clears only the question's file, date and comment: its settings (numbers, choices) stay
set nocount on
declare @Org nvarchar(20), @OrgName nvarchar(200), @Owner varchar(50), @Type varchar(70), @Sep varchar(1), @Header int,
        @Raw nvarchar(300), @Temp nvarchar(300), @RawPlain varchar(100), @ViewPlain varchar(100), @sql nvarchar(max), @n int,
        @Now datetime = getdate(), @Msg nvarchar(2000), @UploadID nvarchar(20), @Status varchar(20), @Held int,
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
-- what this command did, for each file's history (written to Data_Upload_Events at the end of the command)
declare @Ev table (Seq int identity primary key, UploadID nvarchar(20), EventType varchar(30), Detail nvarchar(2000), Rows int)
-- the uploads a command works through (replaced, restored, superseded)
declare @Ups table (ID nvarchar(20) primary key, FileName varchar(200), RowsHeld int, RowsLoaded int, ByID nvarchar(20), ByFile varchar(200), UploadedAt datetime)
declare @CurID nvarchar(20), @CurFile varchar(200)
if @inCmd not in ('PROFILE', 'MAPCOLUMNS', 'REJECTFILE', 'STAGE', 'IMPORT', 'MAP', 'BUILD', 'OVERRIDE', 'OVERRIDERULE', 'LOAD')
BEGIN raiserror('Use PROFILE, MAPCOLUMNS, REJECTFILE, STAGE, IMPORT, MAP, BUILD, OVERRIDE, OVERRIDERULE or LOAD.', 16, 1); return 1; END
if @inQuestionID is not null and @inWorkbookID is null select @inWorkbookID = WorkbooksID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID
if @inAnswerDataID is not null
    select @inPlaybookID = coalesce(@inPlaybookID, PlaybooksID), @inFileKind = coalesce(DataSetKind, @inFileKind)
    from   {[SchemaName]}.Playbooks_AnswerData where Playbooks_AnswerDataID = @inAnswerDataID
if @inUploadID is not null and @inWorkbookID is null and @inPlaybookID is null
    select @inWorkbookID = WorkbooksID, @inPlaybookID = PlaybooksID, @inFileKind = coalesce(@inFileKind, FileKind)
    from   {[SchemaName]}.Data_Uploads where Data_UploadsID = @inUploadID
-- a file check: its own data set, its workbook (for the organisation and the rules) and its kind of file; an upload of a check
-- (MAPCOLUMNS, STAGE, IMPORT, REJECTFILE give only the upload) finds its check by itself (2.9)
if @inUploadID is not null and @inDataSetID is null
    select @inDataSetID = s.Data_SetsID
    from   {[SchemaName]}.Data_Uploads u join {[SchemaName]}.Data_Sets s on s.ReportOwner = u.ReportOwner and s.ReportType = u.ReportType
    where  u.Data_UploadsID = @inUploadID and s.CheckName is not null
if @inDataSetID is not null BEGIN
    select @inPlaybookID = CheckPlaybookID, @inFileKind = FileKind, @inWorkbookID = null, @inQuestionID = null, @inAnswerDataID = null
    from   {[SchemaName]}.Data_Sets where Data_SetsID = @inDataSetID and CheckName is not null
    if @@rowcount = 0 BEGIN raiserror('File check not found.', 16, 1); return 1; END
END
set @inFileKind = coalesce(nullif(trim(@inFileKind), ''), 'Transactions')
if {[SchemaName]}.GETKeywordID('GETID', '/System', 'DataFileKind', @inFileKind) is null
BEGIN raiserror('%s is not a kind of data file (keywords DataFileKind).', 16, 1, @inFileKind); return 1; END
if @inPlaybookID is not null
    select @Org = w.OrganisationsID, @OrgName = o.oName
    from   {[SchemaName]}.Playbooks w join {[SchemaName]}.Organisations o on o.OrganisationsID = w.OrganisationsID
    where  w.PlaybooksID = @inPlaybookID and {[SchemaName]}.KWName(w.LevelID) = 'Workbook'
else
    select @Org = w.OrganisationsID, @OrgName = o.oName
    from   {[SchemaName]}.Workbooks w join {[SchemaName]}.Organisations o on o.OrganisationsID = w.OrganisationsID where w.WorkbooksID = @inWorkbookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Data_Upload', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

-- the organisation's data set for this kind of file (made on its first upload: <name>_AR for Transactions, <name>_<kind> otherwise)
if @inDataSetID is null and not exists (select 1 from {[SchemaName]}.Data_Sets where OrganisationsID = @Org and FileKind = @inFileKind and CheckName is null) BEGIN
    if @inCmd not in ('PROFILE', 'STAGE') BEGIN raiserror('No %s file has been uploaded for %s yet.', 16, 1, @inFileKind, @OrgName); return 1; END
    insert into {[SchemaName]}.Data_Sets (StatusID, OrganisationsID, FileKind, ReportOwner, ReportType, Created, CreatedBy)
    values (@Active, @Org, @inFileKind, case '{[SchemaName]}' when 'CFG' then 'CFGC' else '{[SchemaName]}' end,   -- the owner: CFGC in CFG (as ever), the schema elsewhere (3.0)
            concat(left(translate(trim(@OrgName), ' -.&''/', '______'), 50), '_', case @inFileKind when 'Transactions' then 'AR' else left(@inFileKind, 18) end), @Now, @inBy)
END
select @Owner = ReportOwner, @Type = ReportType, @Sep = FieldSeparator, @Header = HeaderLine
from   {[SchemaName]}.Data_Sets
where  (@inDataSetID is null and OrganisationsID = @Org and FileKind = @inFileKind and CheckName is null) or Data_SetsID = @inDataSetID
select @Raw       = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Raw_Data_', @Owner, '_', @Type))),
       @Temp      = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Raw_Data_', @Owner, '_', @Type, '_Temp'))),
       @RawPlain  = concat('{[SchemaName]}.DHS_AData_Raw_Data_', @Owner, '_', @Type),
       @ViewPlain = concat('{[SchemaName]}.DHS_AllData_Data_View_', @Owner, '_', @Type)
if @inUploadID is not null BEGIN
    select @UploadID = Data_UploadsID, @Status = UploadStatus, @inFileName = SourceFileName, @Held = RowsHeld
    from   {[SchemaName]}.Data_Uploads where Data_UploadsID = @inUploadID and ReportOwner = @Owner and ReportType = @Type
    if @UploadID is null BEGIN raiserror('Upload not found.', 16, 1); return 1; END
END
-- the rows set aside while a replacement is checked (Data_Upload_Hold)
declare @HeldTable nvarchar(300) = concat(@RawPlain, '_Replaced')
-- a row decision whose row is gone (neither in the raw table nor set aside) no longer applies
declare @Orphans nvarchar(max) = concat(
    'delete o from {[SchemaName]}.Data_Row_Overrides o where o.ReportOwner = @o and o.ReportType = @t and o.SourceFileName = @f',
    case when object_id(@Raw) is not null and col_length(@Raw, 'RawRowID') is not null
         then concat(' and not exists (select 1 from ', @Raw, ' r where r.RawRowID = o.RawRowID)') end,
    case when object_id(@HeldTable) is not null
         then concat(' and not exists (select 1 from ', @HeldTable, ' h where h.RawRowID = o.RawRowID)') end, ';')
-- each file's rows by result (BUILD, LOAD)
-- the database's collation, not tempdb's: the server's default can differ from the database's (2.7)
create table #Files (FileName varchar(200) collate database_default primary key, Total int, Rejected int, Warned int, Included int, Excluded int, Loadable int)
declare @CountFiles nvarchar(max) = concat(
    'insert #Files select SourceFileName, count(*), sum(iif(DataValidationStatus = ''Rejected'', 1, 0)), sum(iif(DataValidationStatus = ''Warned'', 1, 0)),',
    ' sum(iif(DataValidationStatus = ''Included'', 1, 0)), sum(iif(DataValidationStatus = ''Excluded'', 1, 0)),',
    ' sum(iif(isnull(DataValidationStatus, '''') not in (''Rejected'', ''Excluded''), 1, 0)) from ', @Raw, ' group by SourceFileName')

BEGIN TRY
if @inCmd = 'PROFILE' BEGIN
    set @inFileName = nullif(trim(replace(@inFileName, '''', '')), '')
    if @inFileName is null throw 50000, N'Give the file name.', 1
    if @inDataDate is null throw 50000, N'Give the data date: the date the data in the file relates to.', 1
    if isjson(@inJson) <> 1 throw 50000, N'No columns were given.', 1
    -- one file at a time on a workbook question: the one in hand is loaded or removed before another is uploaded (2.6)
    if @inAnswerDataID is not null and exists (select 1 from {[SchemaName]}.Data_Uploads where Playbooks_AnswerDataID = @inAnswerDataID
               and UploadStatus in ('Profiled', 'Needs mapping', 'Mapped', 'Imported', 'Checked', 'Failed'))
        throw 50000, N'A file on this question is not loaded yet: load it or remove it before uploading another.', 1
    -- a file check takes one file: remove it to check another (2.9)
    if @inDataSetID is not null and exists (select 1 from {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type
               and UploadStatus not in ('Rejected', 'Superseded'))
        throw 50000, N'This check has its file already: remove it (Files tab) to check another file, or start a new check.', 1
    declare @PStart date = isnull(@inPeriodStart, @inDataDate)
    BEGIN TRAN
    insert into {[SchemaName]}.Data_Uploads (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, PlaybooksID, Playbooks_AnswerDataID, FileKind,
           ReportOwner, ReportType, SourceFileName,
           StorageURI, FileFormat, DataDate, FileDate, PeriodStart, PeriodEnd, LinesStaged, UploadStatus, UploadedBy, UploadedDate, Created, CreatedBy)
    values (@Active, @Org, @inWorkbookID, @inQuestionID, @inPlaybookID, @inAnswerDataID, @inFileKind, @Owner, @Type, @inFileName, @inStorageURI, @inFormat, @inDataDate, @inFileDate,
            @PStart, isnull(@inPeriodEnd, @PStart), @inRows, 'Profiled', @inBy, @Now, @Now, @inBy)
    select top 1 @UploadID = Data_UploadsID from {[SchemaName]}.Data_Uploads
    where  ReportOwner = @Owner and ReportType = @Type and SourceFileName = @inFileName order by ID desc
    -- the restructured engine: the workbook's upload item shows the file, and the upload starts the workbook
    if @inAnswerDataID is not null BEGIN
        update {[SchemaName]}.Playbooks_AnswerData
        set    UploadID = @UploadID, ValueText = @inFileName, AnsweredBy = @inBy, AnsweredDate = @Now, Modified = @Now, ModifiedBy = @inBy
        where  Playbooks_AnswerDataID = @inAnswerDataID
        -- the data date belongs to the file: the answer's Date item takes it (for formulas), and is cleared again when the file
        -- is removed or loaded (2.6)
        update dd set ValueDate = @inDataDate, AnsweredBy = @inBy, AnsweredDate = @Now, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Playbooks_AnswerData dd
        join   {[SchemaName]}.Playbooks_AnswerData ud on ud.Playbooks_AnswersID = dd.Playbooks_AnswersID and ud.Playbooks_AnswerDataID = @inAnswerDataID
        where  {[SchemaName]}.KWName(dd.ResponseTypeID) = 'Date'
        update {[SchemaName]}.Playbooks set StartedDate = @Now, Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID and StartedDate is null
        declare @UpQ nvarchar(20) = (select a.Playbooks_QuestionsID from {[SchemaName]}.Playbooks_AnswerData d
                                     join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID where d.Playbooks_AnswerDataID = @inAnswerDataID)
        declare @UpText nvarchar(500) = concat(@inFileKind, N' file uploaded: ', @inFileName, N' (', format(@inRows, 'N0'), N' rows, data date ', format(@inDataDate, 'dd/MM/yyyy'), N')')
        exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks_Questions', @inID = @UpQ, @inText = @UpText, @inBy = @inBy
    END
    insert @Ev (UploadID, EventType, Detail, Rows)
    values (@UploadID, 'Uploaded', concat(format(@inRows, 'N0'), N' rows, data date ', format(@inDataDate, 'dd/MM/yyyy'), N' (', @inFormat, N')'), @inRows)

    -- an earlier upload with the same file name or the same data date is replaced by this one when this one is loaded: its
    -- rows stay in the data until then. One that never imported any rows has nothing to keep, so it is superseded now.
    update u set SupersededByID = @UploadID,
                 SupersededDate = case when isnull(u.RowsImported, 0) = 0 or u.UploadStatus not in ('Imported', 'Checked', 'Loaded') then @Now end,
                 UploadStatus   = case when isnull(u.RowsImported, 0) = 0 or u.UploadStatus not in ('Imported', 'Checked', 'Loaded') then 'Superseded' else u.UploadStatus end,
                 Modified = @Now, ModifiedBy = @inBy
    output inserted.Data_UploadsID, inserted.SourceFileName, null, inserted.RowsLoaded, null, case when inserted.UploadStatus = 'Superseded' then 'now' end, inserted.UploadedDate into @Ups
    from   {[SchemaName]}.Data_Uploads u
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.Data_UploadsID <> @UploadID
    and   (u.SourceFileName = @inFileName or u.DataDate = @inDataDate)
    and    u.UploadStatus not in ('Rejected', 'Superseded') and u.SupersededByID is null
    if exists (select 1 from @Ups) BEGIN
        insert @Ev (UploadID, EventType, Detail)
        select @UploadID, 'Replacing', concat(N'Replaces ', string_agg(cast(concat(FileName, N' (uploaded ', format(UploadedAt, 'dd/MM/yyyy HH:mm'), N')') as nvarchar(max)), N', '), N' (same file name or data date) when it is loaded')
        from   @Ups
        insert @Ev (UploadID, EventType, Detail)
        select ID, case when ByFile = 'now' then 'Superseded' else 'Being replaced' end,
               concat(N'By ', @inFileName, N' (uploaded ', format(@Now, 'dd/MM/yyyy HH:mm'), N')',
                      case when ByFile = 'now' then N': it had no rows imported' else N': its rows stay in the data until that file is loaded' end)
        from   @Ups
    END
    insert into {[SchemaName]}.Data_Upload_Columns (StatusID, OrganisationsID, Data_UploadsID, FilePosition, HeaderText, ColumnKey, MaxLength, Samples,
           MatchType, DataKey, Created, CreatedBy)
    select @Active, @Org, @UploadID, j.Position, j.Header, j.ColumnKey, j.MaxLength, j.Samples, j.MatchType,
           case when j.MatchType in ('Matched', 'Alias', 'Suggested') then nullif(j.DataKey, '') end, @Now, @inBy
    from   openjson(@inJson) with (Position int, Header nvarchar(1000), ColumnKey varchar(100) '$.Key', MaxLength int, Samples nvarchar(1000),
                                  MatchType varchar(20), DataKey varchar(100)) j
    -- a matched field must exist, and feed only one column
    update c set MatchType = 'New', DataKey = null
    from   {[SchemaName]}.Data_Upload_Columns c
    where  c.Data_UploadsID = @UploadID and c.DataKey is not null
    and   (not exists (select 1 from {[SchemaName]}.DHS_ConfigDataColumnMap m where m.ReportOwner = @Owner and m.ReportType = @Type
                       and m.ColumnType = 'Report' and m.DataKey = c.DataKey)
           or exists (select 1 from {[SchemaName]}.Data_Upload_Columns x where x.Data_UploadsID = @UploadID and x.DataKey = c.DataKey and x.FilePosition < c.FilePosition))
    select @n = count(*) from {[SchemaName]}.Data_Upload_Columns where Data_UploadsID = @UploadID and MatchType not in ('Matched', 'Alias')
    update {[SchemaName]}.Data_Uploads
    set    UploadStatus = case when @n = 0 then 'Mapped' else 'Needs mapping' end,
           Message = case when @n = 0 then null
                          when not exists (select 1 from {[SchemaName]}.DHS_ConfigDataColumnMap where ReportOwner = @Owner and ReportType = @Type and ColumnType = 'Report')
                          then N'The first file for this data set: check the proposed column map, then save it to import the file.'
                          else concat(@n, N' column(s) did not match the data set by name: map them, then import.') end
    where  Data_UploadsID = @UploadID
    if @n > 0 insert @Ev (UploadID, EventType, Detail, Rows) values (@UploadID, 'Needs mapping', concat(@n, N' column(s) did not match the data set by name'), @n)
    COMMIT
    select * from {[SchemaName]}.Portal_Data_Uploads where Data_UploadsID = @UploadID
    goto Done
END

if @inCmd = 'MAPCOLUMNS' BEGIN
    if @UploadID is null throw 50000, N'Give the upload.', 1
    if @Status = 'Rejected' throw 50000, N'This upload was rejected: upload the file again.', 1
    if @Status in ('Imported', 'Checked', 'Loaded', 'Superseded') throw 50000, N'This file has been imported already: upload it again to map its columns again.', 1
    if isjson(@inJson) <> 1 throw 50000, N'No decisions were given.', 1
    declare @Dec table (Position int primary key, Act varchar(10), DataKey varchar(100), ForDataHub bit, DesiredTitle varchar(100), DeDuplicateField varchar(50),
                        DesiredType varchar(10), DesiredLength int, LoadIfNotNULL varchar(10), ForHubAutoDetect varchar(50), NewKey varchar(100), Num int)
    insert @Dec (Position, Act, DataKey, ForDataHub, DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL, ForHubAutoDetect)
    select Position, Act, nullif(trim(DataKey), ''), ForDataHub, nullif(trim(DesiredTitle), ''), upper(isnull(nullif(trim(DeDuplicateField), ''), 'NO')),
           lower(isnull(nullif(trim(DesiredType), ''), 'varchar')), DesiredLength, upper(isnull(nullif(trim(LoadIfNotNULL), ''), 'YES')),
           upper(isnull(nullif(trim(ForHubAutoDetect), ''), 'YES'))
    from   openjson(@inJson) with (Position int, Act varchar(10) '$.Action', DataKey varchar(100), ForDataHub bit, DesiredTitle varchar(100),
                                  DeDuplicateField varchar(50), DesiredType varchar(10), DesiredLength int, LoadIfNotNULL varchar(10), ForHubAutoDetect varchar(50))
    -- every column of the file, each mapped or added
    if exists (select 1 from {[SchemaName]}.Data_Upload_Columns c where c.Data_UploadsID = @UploadID and not exists (select 1 from @Dec d where d.Position = c.FilePosition))
       or exists (select 1 from @Dec where isnull(Act, '') not in ('Map', 'Add'))
        throw 50000, N'Map each column of the file to a field, or add it as a new field.', 1
    if exists (select 1 from @Dec d where not exists (select 1 from {[SchemaName]}.Data_Upload_Columns c where c.Data_UploadsID = @UploadID and c.FilePosition = d.Position))
        throw 50000, N'A column is not in this upload.', 1
    if exists (select 1 from @Dec d where d.Act = 'Map' and not exists (select 1 from {[SchemaName]}.DHS_ConfigDataColumnMap m
               where m.ReportOwner = @Owner and m.ReportType = @Type and m.ColumnType = 'Report' and m.DataKey = d.DataKey))
        throw 50000, N'A column is mapped to a field this data set does not have.', 1
    select @Msg = string_agg(cast(f.DesiredTitle as nvarchar(max)), ', ')
    from  (select m.DesiredTitle from @Dec d join {[SchemaName]}.DHS_ConfigDataColumnMap m on m.DataKey = d.DataKey and m.ReportOwner = @Owner and m.ReportType = @Type
           where d.Act = 'Map' group by m.DesiredTitle having count(*) > 1) f
    if @Msg is not null BEGIN set @Msg = concat(N'Two columns of the file are mapped to the same field: ', @Msg, N'.'); throw 50000, @Msg, 1; END
    if exists (select 1 from @Dec where Act = 'Add' and (DesiredTitle is null or DesiredTitle like '%[^A-Za-z0-9_]%' or DesiredTitle like '[0-9]%'))
        throw 50000, N'Give each new field a name of letters, digits and _ only (not starting with a digit).', 1
    if exists (select 1 from @Dec where Act = 'Add' and DesiredType not in ('varchar', 'int', 'real', 'money', 'datetime', 'date'))
        throw 50000, N'Use a type of varchar, int, real, money, datetime or date.', 1
    if exists (select 1 from @Dec where Act = 'Add' and DesiredType = 'varchar' and isnull(DesiredLength, 0) not between 1 and 8000)
        throw 50000, N'Give each new text (varchar) field a length from 1 to 8000.', 1
    select @Msg = string_agg(cast(t as nvarchar(max)), ', ')
    from  (select t from (select t = DesiredTitle from {[SchemaName]}.DHS_ConfigDataColumnMap where ReportOwner = @Owner and ReportType = @Type
                          union all select DesiredTitle from @Dec where Act = 'Add') x group by t having count(*) > 1) d
    if @Msg is not null BEGIN set @Msg = concat(N'These names are used by more than one field: ', @Msg, N'. Give each new field its own name.'); throw 50000, @Msg, 1; END

    BEGIN TRAN
    declare @Next int
    select @Next = isnull(max(SourceColumnNumber), 0) from {[SchemaName]}.DHS_ConfigDataColumnMap where ReportOwner = @Owner and ReportType = @Type and ColumnType = 'Report'
    ;with a as (select Position, n = @Next + row_number() over (order by Position) from @Dec where Act = 'Add')
    update d set Num = a.n, NewKey = concat(@Owner, '_', @Type, '_C', format(a.n, '00000')) from @Dec d join a on a.Position = d.Position
    insert into {[SchemaName]}.DHS_ConfigDataColumnMap (ColumnType, ReportOwner, ReportType, ReportScope, SourceFileName, SourcePeriodStart, SourcePeriodEnd,
           SourceTable, SourceView, DataKey, SourceColumnNumber, SourceColumnName, SourceColumnHeader, SourceColumnType, SourceColumnLength, DHRAWColumnName,
           DHColumnName, ForDataHub, DesiredTitle, DeDuplicateField, DesiredType, DesiredLength, LoadIfNotNULL, ForHubAutoDetect)
    select 'Report', @Owner, @Type, 'ALL', @inFileName, u.PeriodStart, u.PeriodEnd, @RawPlain, @ViewPlain, d.NewKey, d.Num, c.ColumnKey, c.HeaderText,
           'Char', 8000, concat('C', format(d.Num, '00000')), null, isnull(d.ForDataHub, 1), d.DesiredTitle, d.DeDuplicateField, d.DesiredType,
           case when d.DesiredType = 'varchar' then d.DesiredLength else 0 end, d.LoadIfNotNULL, d.ForHubAutoDetect
    from   @Dec d
    join   {[SchemaName]}.Data_Upload_Columns c on c.Data_UploadsID = @UploadID and c.FilePosition = d.Position
    join   {[SchemaName]}.Data_Uploads u on u.Data_UploadsID = @UploadID
    where  d.Act = 'Add'
    order  by d.Num
    update c set DataKey = isnull(d.NewKey, d.DataKey),
                 MatchType = case when d.Act = 'Add' then 'Added'
                                  when d.DataKey = c.DataKey and c.MatchType in ('Matched', 'Alias') then c.MatchType else 'Mapped' end,
                 Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Data_Upload_Columns c join @Dec d on d.Position = c.FilePosition
    where  c.Data_UploadsID = @UploadID
    -- a column mapped by hand: its key becomes an alias of the field, so the next file with this header matches by itself
    update m set SourceColumnAliases = concat_ws('|', nullif(m.SourceColumnAliases, ''), c.ColumnKey)
    from   {[SchemaName]}.DHS_ConfigDataColumnMap m
    join   {[SchemaName]}.Data_Upload_Columns c on c.DataKey = m.DataKey and c.Data_UploadsID = @UploadID
    where  m.ReportOwner = @Owner and m.ReportType = @Type and c.MatchType = 'Mapped' and c.ColumnKey <> m.SourceColumnName
    and    charindex(concat('|', c.ColumnKey, '|'), concat('|', isnull(m.SourceColumnAliases, ''), '|')) = 0
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Mapped', Message = null, Modified = @Now, ModifiedBy = @inBy where Data_UploadsID = @UploadID
    insert @Ev (UploadID, EventType, Detail)
    select @UploadID, 'Columns mapped',
           concat(sum(iif(Act = 'Add', 1, 0)), N' new field(s) added to the data set, ', sum(iif(Act = 'Map', 1, 0)), N' column(s) mapped to existing fields')
    from   @Dec
    COMMIT
    select * from {[SchemaName]}.Portal_Data_Uploads where Data_UploadsID = @UploadID
    goto Done
END

if @inCmd = 'REJECTFILE' BEGIN
    if @UploadID is null throw 50000, N'Give the upload.', 1
    if nullif(trim(@inReason), '') is null throw 50000, N'Give a reason.', 1
    if @Status = 'Loaded' throw 50000, N'This file is loaded, so it can no longer be rejected. To change its data, upload a replacement (same file name or data date).', 1
    if @Status in ('Rejected', 'Superseded') throw 50000, N'This file has been rejected or replaced already.', 1
    BEGIN TRAN
    -- its own rows: in the raw table once it was imported (not before: rows there with its name may be an earlier upload's),
    -- or set aside if it was itself being replaced
    set @n = 0
    if @Held is not null
        exec {[SchemaName]}.Data_Upload_Hold @inCmd = 'DROP', @inRaw = @RawPlain, @inUploadID = @UploadID, @outRows = @n output
    else if object_id(@Raw) is not null and @Status not in ('Profiled', 'Needs mapping', 'Mapped') BEGIN
        set @sql = concat('delete ', @Raw, ' where SourceFileName = @f; set @n = @@rowcount;')
        exec sp_executesql @sql, N'@f varchar(200), @n int output', @f = @inFileName, @n = @n output
    END
    insert @Ev (UploadID, EventType, Detail, Rows)
    values (@UploadID, 'Rejected', left(concat(trim(@inReason), case when @n > 0 then concat(N' (', format(@n, 'N0'), N' rows taken out)') end), 2000), @n)
    -- the uploads it was replacing are put back as they were
    insert @Ups (ID, FileName, RowsHeld)
    select Data_UploadsID, SourceFileName, RowsHeld from {[SchemaName]}.Data_Uploads where SupersededByID = @UploadID and UploadStatus <> 'Superseded'
    declare r cursor local fast_forward for select ID, FileName from @Ups where RowsHeld is not null
    open r; fetch next from r into @CurID, @CurFile
    while @@fetch_status = 0 BEGIN
        exec {[SchemaName]}.Data_Upload_Hold @inCmd = 'RESTORE', @inRaw = @RawPlain, @inUploadID = @CurID, @outRows = @n output
        update @Ups set RowsHeld = @n where ID = @CurID
        fetch next from r into @CurID, @CurFile
    END
    close r; deallocate r
    update u set SupersededByID = null, RowsHeld = null, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Data_Uploads u join @Ups p on p.ID = u.Data_UploadsID
    insert @Ev (UploadID, EventType, Detail, Rows)
    select ID, 'Restored', concat(@inFileName, N' was rejected, so this file is no longer being replaced',
                                  case when RowsHeld > 0 then concat(N': its ', format(RowsHeld, 'N0'), N' rows are back in the checks') end), RowsHeld
    from   @Ups
    -- decisions on rows that are gone
    exec sp_executesql @Orphans, N'@o varchar(50), @t varchar(70), @f varchar(200)', @o = @Owner, @t = @Type, @f = @inFileName
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Rejected', RowsImported = 0, RowsHeld = null, SupersededByID = null,
           Message = left(concat(N'Rejected by ', @inBy, N': ', trim(@inReason)), 2000), Modified = @Now, ModifiedBy = @inBy
    where  Data_UploadsID = @UploadID
    -- the workbook's upload item lets go of it, so the question can take a new file (2.3)
    declare @RejQ nvarchar(20) = (select top 1 a.Playbooks_QuestionsID from {[SchemaName]}.Playbooks_AnswerData d
                                  join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID where d.UploadID = @UploadID)
    -- and its Date item (the file's data date) (2.6)
    update dd set ValueDate = null, AnsweredBy = null, AnsweredDate = null, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_AnswerData dd
    join   {[SchemaName]}.Playbooks_AnswerData ud on ud.Playbooks_AnswersID = dd.Playbooks_AnswersID and ud.UploadID = @UploadID
    where  {[SchemaName]}.KWName(dd.ResponseTypeID) = 'Date'
    update {[SchemaName]}.Playbooks_AnswerData set UploadID = null, ValueText = null, Modified = @Now, ModifiedBy = @inBy where UploadID = @UploadID
    if @RejQ is not null BEGIN
        declare @RejText nvarchar(2000) = left(concat(N'File removed: ', @inFileName, N'. Reason: ', trim(@inReason)), 2000)
        exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks_Questions', @inID = @RejQ, @inText = @RejText, @inBy = @inBy
    END
    COMMIT
    select * from {[SchemaName]}.Portal_Data_Uploads where Data_UploadsID = @UploadID
    goto Done
END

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
    if @UploadID is null throw 50000, N'Give the upload.', 1
    if @Status in ('Profiled', 'Needs mapping') throw 50000, N'Map the columns of the file first.', 1
    if @Status = 'Rejected' throw 50000, N'This upload was rejected: upload the file again.', 1
    if @Status in ('Loaded', 'Superseded') throw 50000, N'This file has been loaded (or replaced) already: upload it again to import it again.', 1
    if object_id(@Temp) is null throw 50000, N'The rows of the file have not been sent yet (STAGE).', 1
    -- the uploads this one replaces: their rows are set aside, out of the checks (the data store keeps them until this is loaded)
    insert @Ups (ID, FileName)
    select Data_UploadsID, SourceFileName from {[SchemaName]}.Data_Uploads
    where  SupersededByID = @UploadID and UploadStatus in ('Imported', 'Checked', 'Loaded') and RowsHeld is null
    if exists (select 1 from @Ups) BEGIN
        BEGIN TRAN
        declare h cursor local fast_forward for select ID, FileName from @Ups
        open h; fetch next from h into @CurID, @CurFile
        while @@fetch_status = 0 BEGIN
            exec {[SchemaName]}.Data_Upload_Hold @inCmd = 'HOLD', @inRaw = @RawPlain, @inUploadID = @CurID, @inFileName = @CurFile, @outRows = @n output
            update {[SchemaName]}.Data_Uploads set RowsHeld = @n, Modified = @Now, ModifiedBy = @inBy where Data_UploadsID = @CurID
            insert @Ev (UploadID, EventType, Detail, Rows)
            values (@CurID, 'Set aside', concat(format(@n, 'N0'), N' rows set aside while ', @inFileName,
                                               N' is checked: out of the checks, still in the data until it is loaded'), @n)
            fetch next from h into @CurID, @CurFile
        END
        close h; deallocate h
        COMMIT
        -- the set-aside table may be new: decisions on its rows are kept
        set @Orphans = concat(
            'delete o from {[SchemaName]}.Data_Row_Overrides o where o.ReportOwner = @o and o.ReportType = @t and o.SourceFileName = @f',
            ' and not exists (select 1 from ', @Raw, ' r where r.RawRowID = o.RawRowID)',
            case when object_id(@HeldTable) is not null then concat(' and not exists (select 1 from ', @HeldTable, ' h where h.RawRowID = o.RawRowID)') end, ';')
    END
    declare @DataDate date, @FileDate datetime, @Start date, @End date, @ImportStarted datetime = getdate()
    select @DataDate = DataDate, @FileDate = FileDate, @Start = PeriodStart, @End = PeriodEnd from {[SchemaName]}.Data_Uploads where Data_UploadsID = @UploadID
    -- fields added to the column map since the raw table was made get their raw column first (DHS_ImportFile only adds
    -- columns it finds beyond the end of the map)
    if object_id(@Raw) is not null BEGIN
        select @sql = string_agg(cast(concat('alter table ', @Raw, ' add ', quotename(DHRAWColumnName), ' varchar(max) null;') as nvarchar(max)), ' ')
        from   {[SchemaName]}.DHS_ConfigDataColumnMap
        where  ReportOwner = @Owner and ReportType = @Type and ColumnType = 'Report' and col_length(@Raw, DHRAWColumnName) is null
        if @sql is not null exec (@sql)
    END
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Staged', Message = null, ColumnIssues = null, Modified = @Now, ModifiedBy = @inBy where Data_UploadsID = @UploadID

    -- the portal staged the rows in the map order, separated by char(31), with the map keys as the first line
    declare @StageSep varchar(1) = char(31)
    exec {[SchemaName]}.DHS_ImportFile @inFileName = @inFileName, @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL',
         @inPeriodStart = @Start, @inPeriodEnd = @End, @inFieldsep = @StageSep, @inDataHeaderLine = 1,
         @inOrganisationID = @Org, @inOrganisationName = @OrgName, @inDataDate = @DataDate, @inFileDate = @FileDate

    -- any column problems the import still found (it should find none: the portal sends the map order)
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
    -- new data for this file: decisions on rows of an earlier import of it no longer apply (those on rows set aside are kept)
    if col_length(@Raw, 'RawRowID') is not null
        exec sp_executesql @Orphans, N'@o varchar(50), @t varchar(70), @f varchar(200)', @o = @Owner, @t = @Type, @f = @inFileName
    insert @Ev (UploadID, EventType, Detail, Rows)
    values (@UploadID, case when @n > 0 then 'Imported' else 'Import failed' end,
            case when @n > 0 then concat(format(@n, 'N0'), N' rows imported') when @Issues is not null then left(@Issues, 2000) else N'No rows were imported' end, @n)
    update {[SchemaName]}.Data_Uploads set RowsImported = @n, UploadStatus = case when @n > 0 then 'Imported' else 'Failed' end,
           ColumnIssues = @Issues,
           Message = case when @n > 0 then null
                          when @Issues is not null then N'The rows did not line up with the column map, so nothing was imported.'
                          else N'No rows were imported: see the Data Harvester event log (DHS_LogEvents).' end,
           Modified = @Now, ModifiedBy = @inBy
    where  Data_UploadsID = @UploadID
    select * from {[SchemaName]}.Portal_Data_Uploads where Data_UploadsID = @UploadID
    goto Done
END

if @inCmd = 'MAP' BEGIN
    if isjson(@inJson) <> 1 throw 50000, N'No column map changes were given.', 1
    declare @MapJ table (DataKey varchar(200) primary key, ForDataHub int, DesiredTitle varchar(100), DesiredType varchar(50), DesiredLength int,
                         DeDuplicateField varchar(10), LoadIfNotNULL varchar(10), ForHubAutoDetect varchar(50), Confirmed bit)
    insert @MapJ
    select DataKey, ForDataHub, nullif(trim(DesiredTitle), ''), nullif(trim(DesiredType), ''), DesiredLength, nullif(trim(DeDuplicateField), ''),
           nullif(trim(LoadIfNotNULL), ''), nullif(trim(ForHubAutoDetect), ''), Confirmed
    from   openjson(@inJson) with (DataKey varchar(200), ForDataHub int, DesiredTitle varchar(100), DesiredType varchar(50), DesiredLength int,
                                  DeDuplicateField varchar(10), LoadIfNotNULL varchar(10), ForHubAutoDetect varchar(50), Confirmed bit)
    if exists (select 1 from @MapJ where ForDataHub = 1 and (DesiredTitle is null or DesiredTitle like '%[^A-Za-z0-9_]%' or DesiredTitle like '[0-9_]%'))
        throw 50000, N'Give each loaded column a store field name of letters, digits and _ only (starting with a letter).', 1
    select @Msg = string_agg(cast(t as nvarchar(max)), ', ')
    from  (select t from (select t = isnull(j.DesiredTitle, m.DesiredTitle)
                          from {[SchemaName]}.DHS_ConfigDataColumnMap m left join @MapJ j on j.DataKey collate database_default = m.DataKey
                          where m.ReportOwner = @Owner and m.ReportType = @Type and isnull(m.ColumnType, '') <> 'System' and isnull(j.ForDataHub, m.ForDataHub) = 1) x
           group by t having count(*) > 1) d
    if @Msg is not null BEGIN set @Msg = concat(N'More than one column is stored as: ', @Msg, N'. Give each its own store field.'); throw 50000, @Msg, 1; END
    -- anything other than the confirmations changed: the store is rebuilt (2.8); only confirmations: saved as they are
    declare @Structural bit = case when exists (
        select 1 from {[SchemaName]}.DHS_ConfigDataColumnMap m join @MapJ j on j.DataKey collate database_default = m.DataKey
        where  m.ReportOwner = @Owner and m.ReportType = @Type
        and   (isnull(m.ForDataHub, -1) <> isnull(j.ForDataHub, -1) or isnull(m.DesiredTitle, '') collate Latin1_General_CS_AS <> isnull(j.DesiredTitle, '')
               or isnull(m.DesiredType, '') <> isnull(j.DesiredType, '') or isnull(m.DesiredLength, -1) <> isnull(j.DesiredLength, -1)
               or isnull(m.DeDuplicateField, '') <> isnull(j.DeDuplicateField, '') or isnull(m.LoadIfNotNULL, '') <> isnull(j.LoadIfNotNULL, '')
               or (j.ForHubAutoDetect is not null and isnull(m.ForHubAutoDetect, '') <> j.ForHubAutoDetect))) then 1 else 0 end
    BEGIN TRAN
    update m set ForDataHub = j.ForDataHub, DesiredTitle = j.DesiredTitle, DesiredType = j.DesiredType,
                 DesiredLength = j.DesiredLength, DeDuplicateField = j.DeDuplicateField, LoadIfNotNULL = j.LoadIfNotNULL,
                 ForHubAutoDetect = isnull(j.ForHubAutoDetect, m.ForHubAutoDetect),
                 -- confirmed: kept when it was confirmed already as it is; a column not loaded needs no confirmation
                 MapConfirmed = case when j.Confirmed = 1 and j.ForDataHub = 1
                                     then case when m.MapConfirmed is not null and isnull(m.DesiredTitle, '') collate Latin1_General_CS_AS = isnull(j.DesiredTitle, '')
                                               then m.MapConfirmed else @Now end end,
                 MapConfirmedBy = case when j.Confirmed = 1 and j.ForDataHub = 1
                                       then case when m.MapConfirmed is not null and isnull(m.DesiredTitle, '') collate Latin1_General_CS_AS = isnull(j.DesiredTitle, '')
                                                 then m.MapConfirmedBy else @inBy end end
    from   {[SchemaName]}.DHS_ConfigDataColumnMap m
    join   @MapJ j on j.DataKey collate database_default = m.DataKey
    where  m.ReportOwner = @Owner and m.ReportType = @Type and isnull(m.ColumnType, '') <> 'System'
    COMMIT
    if @Structural = 0 BEGIN
        select * from {[SchemaName]}.Data_Validation_View where ReportType = @Type and OrganisationsID = @Org order by SortOrder, RuleCode
        goto Done
    END
    set @inRebuild = 1
    set @inCmd = 'BUILD'
END

-- a user decision on a row: Include (load it although a check flagged it) or Exclude (keep it out); Accept / Reject are the old names
if @inAction in ('Accept', 'Accepted') set @inAction = 'Include'
if @inAction in ('Reject', 'Rejected') set @inAction = 'Exclude'

-- a decision on a whole rule (Data_Rule_Overrides: one row per rule, not one per data row) applied to the rows it covers:
-- Exclude takes the rows the rule warned about, Include the rows it rejected. The text added to DataValidation,
-- "; [Excluded: all <rule>, by <who>] <reason>", is how Clear finds the rows again and restores them.
declare @RuleApply nvarchar(max) = concat(
    'update r set DataValidationStatus = case a.OverrideAction when ''Include'' then ''Included'' else ''Excluded'' end,',
    ' DataValidation = left(concat(nullif(trim(trailing ''; '' from r.DataValidation), ''''), ''; ['', case a.OverrideAction when ''Include'' then ''Included'' else ''Excluded'' end,',
    ' '': all '', a.RuleCode, '', by '', a.OverriddenBy, ''] '', a.Reason), 2000)',
    ' from ', @Raw, ' r join {[SchemaName]}.Data_Rule_Overrides a on charindex(concat(''['', a.RuleCode, '']''), r.DataValidation) > 0',
    '  and r.DataValidationStatus = case a.OverrideAction when ''Exclude'' then ''Warned'' else ''Rejected'' end',
    ' where a.ReportOwner = @o and a.ReportType = @t and (@code is null or a.RuleCode = @code); set @n = @@rowcount;')

if @inCmd = 'BUILD' BEGIN
    if object_id(@Raw) is null throw 50000, N'Upload a file first: there is no data to check.', 1
    declare @BuildCmd varchar(50) = case when @inRebuild = 1 then 'REBUILDSTORE' end
    exec {[SchemaName]}.DHS_DataStoreBuild @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL', @inCommand = @BuildCmd
    -- the users' decisions on rows, kept across checks
    if col_length(@Raw, 'RawRowID') is not null and exists (select 1 from {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type) BEGIN
        set @sql = concat('update r set DataValidationStatus = case o.OverrideAction when ''Include'' then ''Included'' else ''Excluded'' end,',
                   ' DataValidation = left(concat(nullif(trim(trailing ''; '' from r.DataValidation), ''''), case when nullif(trim(trailing ''; '' from r.DataValidation), '''') is null then '''' else ''; '' end, ''['',',
                   ' case o.OverrideAction when ''Include'' then ''Included'' else ''Excluded'' end, '' by '', o.OverriddenBy, ''] '', o.Reason), 2000)',
                   ' from ', @Raw, ' r join {[SchemaName]}.Data_Row_Overrides o on o.RawRowID = r.RawRowID and o.SourceFileName = r.SourceFileName',
                   ' where o.ReportOwner = @o and o.ReportType = @t')
        exec sp_executesql @sql, N'@o varchar(50), @t varchar(70)', @o = @Owner, @t = @Type
    END
    -- then the decisions on whole rules (rows a user decided one by one are already Included / Excluded, so left alone)
    if col_length(@Raw, 'RawRowID') is not null
        exec sp_executesql @RuleApply, N'@o varchar(50), @t varchar(70), @code varchar(20), @n int output', @o = @Owner, @t = @Type, @code = null, @n = @n output
    exec {[SchemaName]}.Data_Rows_View_Build
    -- the files not loaded yet are Checked (a loaded file stays Loaded: it is checked with the others, but read-only), each
    -- with what the checks found in it
    update {[SchemaName]}.Data_Uploads set UploadStatus = 'Checked', Modified = @Now, ModifiedBy = @inBy
    where  ReportOwner = @Owner and ReportType = @Type and UploadStatus = 'Imported'
    exec (@CountFiles)
    insert @Ev (UploadID, EventType, Detail, Rows)
    select u.Data_UploadsID, 'Checked',
           concat(format(f.Total, 'N0'), N' rows: ', format(f.Rejected, 'N0'), N' rejected, ', format(f.Warned, 'N0'), N' warned, ',
                  format(f.Total - f.Rejected - f.Warned - f.Included - f.Excluded, 'N0'), N' passed',
                  case when f.Included + f.Excluded > 0 then concat(N' (', f.Included, N' included, ', f.Excluded, N' excluded by decisions)') end,
                  case when @inRebuild = 1 then N'; after a change to the column map' end), f.Total
    from   {[SchemaName]}.Data_Uploads u join #Files f on f.FileName = u.SourceFileName
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus = 'Checked' and u.RowsHeld is null
    select * from {[SchemaName]}.Data_Validation_View where ReportType = @Type and OrganisationsID = @Org order by SortOrder, RuleCode
    goto Done
END

if @inCmd = 'OVERRIDE' BEGIN
    if isnull(@inAction, '') not in ('Include', 'Exclude', 'Clear') throw 50000, N'Use Include, Exclude or Clear.', 1
    if col_length(@Raw, 'RawRowID') is null throw 50000, N'Rows can be included or excluded once a file has been uploaded here.', 1
    declare @File varchar(200), @St varchar(10), @Val varchar(2000), @RowNo int
    set @sql = concat('select @f = SourceFileName, @s = DataValidationStatus, @v = DataValidation, @rn = ',
                      iif(col_length(@Raw, 'SourceRowNumber') is null, 'null', 'SourceRowNumber'), ' from ', @Raw, ' where RawRowID = @id')
    exec sp_executesql @sql, N'@id int, @f varchar(200) output, @s varchar(10) output, @v varchar(2000) output, @rn int output',
         @id = @inRowID, @f = @File output, @s = @St output, @v = @Val output, @rn = @RowNo output
    if @File is null throw 50000, N'Row not found.', 1
    if @inAction <> 'Clear' and nullif(trim(@inReason), '') is null throw 50000, N'Give a reason.', 1
    -- the row's file: once loaded it is read-only
    select top 1 @UploadID = Data_UploadsID, @Status = UploadStatus from {[SchemaName]}.Data_Uploads
    where  ReportOwner = @Owner and ReportType = @Type and SourceFileName = @File and UploadStatus in ('Imported', 'Checked', 'Loaded') and RowsHeld is null
    order  by ID desc
    if @Status = 'Loaded' throw 50000, N'This row''s file has been loaded, so its rows can no longer be changed. To change its data, upload a replacement (same file name or data date).', 1
    if @UploadID is not null
        insert @Ev (UploadID, EventType, Detail)
        values (@UploadID, 'Row decision', left(concat(N'Row ', isnull(cast(@RowNo as varchar(10)), concat('#', @inRowID)), N': ',
                case @inAction when 'Include' then N'included' when 'Exclude' then N'excluded' else N'decision undone' end,
                case when @inAction <> 'Clear' then concat(N' (was ', isnull(nullif(@St, ''), 'Passed'), N'): ', trim(@inReason)) end), 2000))
    -- a row decided by a decision on its whole rule: its own result is what came before that decision
    declare @RuleMark int = charindex(concat('; [', @St, ': all '), @Val)
    if @St in ('Included', 'Excluded') and @RuleMark > 0
        select @Val = nullif(left(@Val, @RuleMark - 1), ''), @St = case @St when 'Excluded' then 'Warned' else 'Rejected' end
    BEGIN TRAN
    -- the row's own validation result, from before any decision
    select @St = OriginalStatus, @Val = OriginalValidation
    from   {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @File and RawRowID = @inRowID
    delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type and SourceFileName = @File and RawRowID = @inRowID
    if @inAction = 'Clear'
        set @sql = concat('update ', @Raw, ' set DataValidationStatus = @s, DataValidation = @v where RawRowID = @id')
    ELSE BEGIN
        insert into {[SchemaName]}.Data_Row_Overrides (StatusID, OrganisationsID, ReportOwner, ReportType, SourceFileName, RawRowID, OverrideAction, Reason,
               OriginalStatus, OriginalValidation, OverriddenBy, OverriddenDate, Created, CreatedBy)
        values (@Active, @Org, @Owner, @Type, @File, @inRowID, @inAction, trim(@inReason), @St, @Val, @inBy, @Now, @Now, @inBy)
        set @sql = concat('update ', @Raw, ' set DataValidationStatus = case @a when ''Include'' then ''Included'' else ''Excluded'' end,',
                   ' DataValidation = left(concat(nullif(trim(trailing ''; '' from @v), ''''), case when nullif(trim(trailing ''; '' from @v), '''') is null then '''' else ''; '' end, ''['', case @a when ''Include'' then ''Included'' else ''Excluded'' end,',
                   ' '' by '', @by, ''] '', @r), 2000) where RawRowID = @id')
    END
    exec sp_executesql @sql, N'@id int, @s varchar(10), @v varchar(2000), @a varchar(10), @by varchar(60), @r nvarchar(500)',
         @id = @inRowID, @s = @St, @v = @Val, @a = @inAction, @by = @inBy, @r = @inReason
    COMMIT
    select RawRowID = @inRowID, SourceFileName = @File, Action = @inAction
    goto Done
END

if @inCmd = 'OVERRIDERULE' BEGIN
    -- a decision on every row one rule flagged, kept as ONE row (Data_Rule_Overrides) and applied in one statement:
    -- Exclude = the rows it warned about are kept out; Include = the rows it rejected are loaded; Clear = undo
    if isnull(@inAction, '') not in ('Include', 'Exclude', 'Clear') throw 50000, N'Use Include, Exclude or Clear.', 1
    if nullif(trim(@inRuleCode), '') is null throw 50000, N'Give the rule (e.g. 3.05).', 1
    if col_length(@Raw, 'RawRowID') is null throw 50000, N'Rows can be included or excluded once a file has been uploaded here.', 1
    if @inAction <> 'Clear' and nullif(trim(@inReason), '') is null throw 50000, N'Give a reason.', 1
    set @inRuleCode = trim(@inRuleCode)
    declare @Done int = 0, @Undone int = 0
    BEGIN TRAN
    -- first undo any earlier decision on this rule: its rows go back to what the check found
    set @sql = concat('update r set DataValidationStatus = case r.DataValidationStatus when ''Excluded'' then ''Warned'' else ''Rejected'' end,',
               ' DataValidation = nullif(left(r.DataValidation, p.At - 1), '''')',
               ' from ', @Raw, ' r cross apply (select At = charindex(concat(''; ['', r.DataValidationStatus, '': all '', @code, '', by ''), r.DataValidation)) p',
               ' where r.DataValidationStatus in (''Included'', ''Excluded'') and p.At > 0; set @n = @@rowcount;')
    exec sp_executesql @sql, N'@code varchar(20), @n int output', @code = @inRuleCode, @n = @Undone output
    delete {[SchemaName]}.Data_Rule_Overrides where ReportOwner = @Owner and ReportType = @Type and RuleCode = @inRuleCode
    if @inAction <> 'Clear' BEGIN
        insert into {[SchemaName]}.Data_Rule_Overrides (StatusID, OrganisationsID, ReportOwner, ReportType, RuleCode, OverrideAction, Reason,
               OverriddenBy, OverriddenDate, Created, CreatedBy)
        values (@Active, @Org, @Owner, @Type, @inRuleCode, @inAction, trim(@inReason), @inBy, @Now, @Now, @inBy)
        exec sp_executesql @RuleApply, N'@o varchar(50), @t varchar(70), @code varchar(20), @n int output', @o = @Owner, @t = @Type, @code = @inRuleCode, @n = @Done output
    END
    -- each file not loaded yet records it (the decision covers every file in the data set)
    insert @Ev (UploadID, EventType, Detail, Rows)
    select Data_UploadsID, 'Rule decision',
           left(case @inAction when 'Clear' then concat(N'Decision on every row ', @inRuleCode, N' flagged undone (', format(@Undone, 'N0'), N' rows, all files)')
                else concat(case @inAction when 'Include' then N'Included' else N'Excluded' end, N' every row ', @inRuleCode, N' flagged (',
                            format(@Done, 'N0'), N' rows, all files): ', trim(@inReason)) end, 2000),
           case when @inAction = 'Clear' then @Undone else @Done end
    from   {[SchemaName]}.Data_Uploads
    where  ReportOwner = @Owner and ReportType = @Type and UploadStatus in ('Imported', 'Checked') and RowsHeld is null
    COMMIT
    select RuleCode = @inRuleCode, Action = @inAction, Rows = case when @inAction = 'Clear' then @Undone else @Done end
    goto Done
END

if @inCmd = 'LOAD' BEGIN
    if object_id(@Raw) is null throw 50000, N'Upload a file first: there is no data to load.', 1
    if exists (select 1 from {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type and UploadStatus = 'Imported')
        throw 50000, N'A file has been imported since the checks last ran: run the checks first, then load.', 1
    if object_id(concat('{[SchemaName]}.DHS_AData_Store_', @Owner, '_', @Type)) is null
        exec {[SchemaName]}.DHS_DataStoreBuild @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL'
    BEGIN TRAN
    -- 1. the uploads replaced by a file loaded now (or by an upload replaced in turn) are superseded
    while 1 = 1 BEGIN
        insert @Ups (ID, FileName, RowsHeld, RowsLoaded, ByID, ByFile)
        select u.Data_UploadsID, u.SourceFileName, u.RowsHeld, u.RowsLoaded, n.Data_UploadsID, n.SourceFileName
        from   {[SchemaName]}.Data_Uploads u
        join   {[SchemaName]}.Data_Uploads n on n.Data_UploadsID = u.SupersededByID
        where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus not in ('Superseded', 'Rejected')
        and   (n.UploadStatus = 'Checked' or exists (select 1 from @Ups p where p.ID = n.Data_UploadsID))
        and    not exists (select 1 from @Ups p where p.ID = u.Data_UploadsID)
        if @@rowcount = 0 break
    END
    declare s cursor local fast_forward for select ID, FileName from @Ups
    open s; fetch next from s into @CurID, @CurFile
    while @@fetch_status = 0 BEGIN
        -- decisions on its set-aside rows go with them
        if object_id(@HeldTable) is not null BEGIN
            set @sql = concat('delete o from {[SchemaName]}.Data_Row_Overrides o where o.ReportOwner = @o and o.ReportType = @t and o.SourceFileName = @f',
                              ' and exists (select 1 from ', @HeldTable, ' h where h.HeldForUploadID = @id and h.RawRowID = o.RawRowID)')
            exec sp_executesql @sql, N'@o varchar(50), @t varchar(70), @f varchar(200), @id nvarchar(20)', @o = @Owner, @t = @Type, @f = @CurFile, @id = @CurID
        END
        exec {[SchemaName]}.Data_Upload_Hold @inCmd = 'DROP', @inRaw = @RawPlain, @inUploadID = @CurID, @outRows = @n output
        fetch next from s into @CurID, @CurFile
    END
    close s; deallocate s
    update u set UploadStatus = 'Superseded', SupersededDate = @Now, RowsHeld = null, RowsLoaded = 0, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Data_Uploads u join @Ups p on p.ID = u.Data_UploadsID
    insert @Ev (UploadID, EventType, Detail, Rows)
    select ID, 'Superseded', concat(N'Replaced by ', ByFile, N', loaded now',
                                    case when isnull(RowsHeld, 0) > 0 then concat(N': its ', format(RowsHeld, 'N0'), N' rows were taken out of the data') else N'' end), RowsHeld
    from   @Ups

    -- 2. the store is refilled from the raw table (every file there, without rejected and excluded rows)
    exec {[SchemaName]}.DHS_DataStoreLoad @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL'

    -- 3. what each file has in the data now
    exec (@CountFiles)
    insert @Ev (UploadID, EventType, Detail, Rows)
    select u.Data_UploadsID, 'Loaded',
           concat(format(f.Loadable, 'N0'), N' rows loaded; ', format(f.Total - f.Loadable, 'N0'), N' left out (', f.Rejected, N' rejected, ', f.Excluded, N' excluded)',
                  case when exists (select 1 from @Ups p where p.ByID = u.Data_UploadsID)
                       then concat(N'; replaced ', (select string_agg(cast(p.FileName as nvarchar(max)), N', ') from @Ups p where p.ByID = u.Data_UploadsID)) end), f.Loadable
    from   {[SchemaName]}.Data_Uploads u join #Files f on f.FileName = u.SourceFileName
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus = 'Checked' and u.RowsHeld is null
    -- a file loaded before, whose rows loaded changed (the checks or a decision on a whole rule changed them)
    insert @Ev (UploadID, EventType, Detail, Rows)
    select u.Data_UploadsID, 'Reloaded', concat(format(f.Loadable, 'N0'), N' rows in the data now (was ', format(u.RowsLoaded, 'N0'), N')'), f.Loadable
    from   {[SchemaName]}.Data_Uploads u join #Files f on f.FileName = u.SourceFileName
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus = 'Loaded' and u.RowsHeld is null and isnull(u.RowsLoaded, -1) <> f.Loadable
    update u set UploadStatus = 'Loaded', RowsLoaded = f.Loadable, LoadedDate = case when u.UploadStatus = 'Checked' then @Now else u.LoadedDate end,
                 Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Data_Uploads u join #Files f on f.FileName = u.SourceFileName
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus in ('Checked', 'Loaded') and u.RowsHeld is null
    -- a workbook question whose file was loaded now is ready for the next file: its data date, file and comment are
    -- cleared (what was given is in the question's notes history, the file in Data_Uploads) (2.4)
    declare @Fresh table (AnswerID nvarchar(20), QuestionID nvarchar(20), Txt nvarchar(1000))
    insert @Fresh (AnswerID, QuestionID, Txt)
    select d.Playbooks_AnswersID, a.Playbooks_QuestionsID,
           concat(N'Loaded: ', u.SourceFileName, N' (data date ', format(u.DataDate, 'dd/MM/yyyy'), N', ', format(u.RowsLoaded, 'N0'),
                  N' rows). Ready for the next file: its data date, file and comment were cleared.')
    from   {[SchemaName]}.Data_Uploads u
    join   {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = u.Playbooks_AnswerDataID and d.UploadID = u.Data_UploadsID
    join   {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
    where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus = 'Loaded' and u.LoadedDate = @Now
    update d set ValueText = null, ValueDate = null, ValueNumber = null, UploadID = null, AnsweredBy = null, AnsweredDate = null,
                 Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_AnswerData d join @Fresh f on f.AnswerID = d.Playbooks_AnswersID
    -- only the file, its date and the comment: settings on the same answer (a number, a choice, e.g. the policy's days) stay (3.1)
    where  {[SchemaName]}.KWName(d.ResponseTypeID) in ('Upload', 'Date', 'Text', 'TextLong')
    declare @FrQ nvarchar(20), @FrT nvarchar(1000)
    declare fr cursor local fast_forward for select QuestionID, Txt from @Fresh
    open fr; fetch next from fr into @FrQ, @FrT
    while @@fetch_status = 0 BEGIN
        exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks_Questions', @inID = @FrQ, @inText = @FrT, @inBy = @inBy
        fetch next from fr into @FrQ, @FrT
    END
    close fr; deallocate fr
    COMMIT
    select top 1 ReportType, RowsLoaded = RowsCounted, LoadedDate = ProcessDate from {[SchemaName]}.DHS_LogValidation
    where  ReportType = @Type and Step = 'Load' order by ProcessDate desc, ID desc
    goto Done
END
return 0

-- the history of each file this command touched
Done:
if exists (select 1 from @Ev)
    insert into {[SchemaName]}.Data_Upload_Events (StatusID, OrganisationsID, Data_UploadsID, EventDate, EventBy, EventType, Detail, [RowCount], Created, CreatedBy)
    select @Active, @Org, UploadID, @Now, @inBy, EventType, Detail, Rows, @Now, @inBy from @Ev order by Seq
return 0
END TRY
BEGIN CATCH
    if @@TRANCOUNT > 0 ROLLBACK;
    set @Msg = error_message()
    if @inCmd = 'IMPORT' and @UploadID is not null
        update {[SchemaName]}.Data_Uploads set UploadStatus = 'Failed', Message = left(@Msg, 2000), Modified = @Now, ModifiedBy = @inBy
        where  Data_UploadsID = @UploadID;
    THROW;
END CATCH
