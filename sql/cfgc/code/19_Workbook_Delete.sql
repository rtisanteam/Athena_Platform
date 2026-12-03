-- Code: Procedure  Workbook_Delete  v1.0  Deletes a workbook with its answers, documents, uploaded data and file checks (to start again after testing)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Delete (
        @inCmd          varchar(10),                -- PREVIEW | DELETE
        @inPlaybookID   nvarchar(20),               -- the workbook (a Playbooks row at the Workbook level)
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : a workbook taken out completely, e.g. to start again after testing it (Rab, 1 Dec 2026: "as app admin ... and
--[          the admin for the org as well. Just give them a couple of are you sure as it will delete data").
--[    PREVIEW  what DELETE would remove (one row), for the portal's first "are you sure"
--[    DELETE   removes, in one transaction:
--[               the workbook's questions, answers, answer items (documents, dates, text), rules and rule lines, and the workbook
--[               its file checks (Tools > Check a file on this workbook): their tables, column map, uploads and history
--[               the files uploaded to it: in a data set no other workbook has uploaded to, the whole data set goes (its raw
--[               and store tables, processed data, column map, uploads and history), so the next upload starts afresh; in a
--[               data set shared with another workbook, only this workbook's files (their rows, decisions and history) and
--[               the store is refilled from what is left (unless another workbook has a file checked but not loaded yet)
--[             It returns the same row as PREVIEW. The Library playbook it came from notes the deletion.
--[          Audit: every row deleted is archived in Transactions_<table> (MasterTriggers, AuditEnabled); the workbook is first
--[          stamped with who deleted it (an Update archived before the Delete), so the archive shows who did it. The documents
--[          and uploaded files stay in storage (the uploaded data tables are not archived, so the files are the backup).
--[          Who may: the organisation's administrators and Portal Admins (Security_Permissions OrgAdmin).
--[1.0              01/12/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Title nvarchar(200), @Source nvarchar(20), @Now datetime = getdate(), @Log nvarchar(2000),
        @Owner varchar(50), @Type varchar(70), @Name sysname, @Kind char(2), @sql nvarchar(max), @n int, @Raw nvarchar(300),
        @HasData bit = case when object_id('{[SchemaName]}.Data_Sets') is not null and object_id('{[SchemaName]}.Data_Uploads') is not null then 1 else 0 end
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('PREVIEW', 'DELETE') BEGIN raiserror('Use PREVIEW or DELETE.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @Title = coalesce(Title, ShortName), @Source = SourcePlaybooksID
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
if @Level <> 'Workbook' BEGIN raiserror('Only a workbook can be deleted here (Library playbooks are retired).', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Delete', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

-- the data sets it touches: Whole = dropped (only this workbook uploaded to it, or a file check on it), Shared = only its files go
declare @Sets table (Owner varchar(50), Type varchar(70), Label nvarchar(200), Whole bit, IsCheck bit, PRIMARY KEY (Owner, Type))
declare @Ups table (ID nvarchar(20) primary key, Owner varchar(50), Type varchar(70), FileName varchar(200), Held int, Uri nvarchar(1000))
if @HasData = 1 BEGIN
    insert @Ups select Data_UploadsID, ReportOwner, ReportType, SourceFileName, RowsHeld, StorageURI
    from   {[SchemaName]}.Data_Uploads where PlaybooksID = @inPlaybookID
    insert @Sets
    select s.ReportOwner, s.ReportType, coalesce(s.CheckName, s.FileKind, s.ReportType), 1, 1
    from   {[SchemaName]}.Data_Sets s where s.CheckPlaybookID = @inPlaybookID and s.CheckName is not null
    insert @Sets
    select s.ReportOwner, s.ReportType, coalesce(s.FileKind, s.ReportType),
           case when exists (select 1 from {[SchemaName]}.Data_Uploads o where o.ReportOwner = s.ReportOwner and o.ReportType = s.ReportType
                             and isnull(o.PlaybooksID, '') <> @inPlaybookID) then 0 else 1 end, 0
    from   {[SchemaName]}.Data_Sets s
    where  s.CheckName is null and exists (select 1 from @Ups u where u.Owner = s.ReportOwner and u.Type = s.ReportType)
    -- the uploads of its file checks go with them (their files too)
    insert @Ups select u.Data_UploadsID, u.ReportOwner, u.ReportType, u.SourceFileName, u.RowsHeld, u.StorageURI
    from   {[SchemaName]}.Data_Uploads u join @Sets s on s.Owner = u.ReportOwner and s.Type = u.ReportType and s.IsCheck = 1
    where  not exists (select 1 from @Ups x where x.ID = u.Data_UploadsID)
END
declare @Summary table (PlaybooksID nvarchar(20), Title nvarchar(200), QuestionsAnswered int, ItemsFilled int, Documents int,
                        FilesUploaded int, DataSetsDeleted nvarchar(1000), DataSetsShared nvarchar(1000), FileChecks int)
insert @Summary
select @inPlaybookID, @Title,
       (select count(*) from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and AnswersID is not null),
       (select count(*) from {[SchemaName]}.Playbooks_AnswerData where PlaybooksID = @inPlaybookID
        and (ValueText is not null or ValueNumber is not null or ValueDate is not null or UploadID is not null)),
       (select count(*) from {[SchemaName]}.Playbooks_AnswerData where PlaybooksID = @inPlaybookID and StorageURI is not null),
       (select count(*) from @Ups),
       (select string_agg(Label, ', ') from @Sets where Whole = 1 and IsCheck = 0),
       (select string_agg(Label, ', ') from @Sets where Whole = 0),
       (select count(*) from @Sets where IsCheck = 1)
if @inCmd = 'PREVIEW' BEGIN select * from @Summary; return 0; END

BEGIN TRY
BEGIN TRAN
---------------------------------------------------------------------------------------------- the data sets that go whole
declare ws cursor local fast_forward for select Owner, Type from @Sets where Whole = 1
open ws; fetch next from ws into @Owner, @Type
while @@fetch_status = 0 BEGIN
    -- its tables and views: <anything>_<owner>_<type> and <anything>_<owner>_<type>_<anything> (as Data_Check DELETE)
    declare o cursor local fast_forward for
        select o.name, o.type from sys.objects o
        where  o.schema_id = schema_id('{[SchemaName]}') and o.type in ('U', 'V')
        and   (o.name like concat('%[_]', @Owner, '[_]', replace(@Type, '_', '[_]')) or o.name like concat('%[_]', @Owner, '[_]', replace(@Type, '_', '[_]'), '[_]%'))
        order  by case o.type when 'V' then 0 else 1 end
    open o; fetch next from o into @Name, @Kind
    while @@fetch_status = 0 BEGIN
        set @sql = concat(case @Kind when 'V' then 'drop view ' else 'drop table ' end, '{[SchemaName]}.', quotename(@Name))
        exec (@sql)
        fetch next from o into @Name, @Kind
    END
    close o; deallocate o
    delete e from {[SchemaName]}.Data_Upload_Events e join {[SchemaName]}.Data_Uploads u on u.Data_UploadsID = e.Data_UploadsID where u.ReportOwner = @Owner and u.ReportType = @Type
    delete c from {[SchemaName]}.Data_Upload_Columns c join {[SchemaName]}.Data_Uploads u on u.Data_UploadsID = c.Data_UploadsID where u.ReportOwner = @Owner and u.ReportType = @Type
    delete {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.Data_Row_Overrides where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.Data_Rule_Overrides where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.DHS_ConfigDataColumnMap where ReportOwner = @Owner and ReportType = @Type
    delete {[SchemaName]}.DHS_LogValidation where ReportType = @Type
    delete {[SchemaName]}.DHS_LogDataProcessing where ReportType = @Type
    delete {[SchemaName]}.Data_Sets where ReportOwner = @Owner and ReportType = @Type
    fetch next from ws into @Owner, @Type
END
close ws; deallocate ws

---------------------------------------------------------------------------------------------- shared data sets: only its files
declare @Refill table (Owner varchar(50), Type varchar(70))
declare ss cursor local fast_forward for select Owner, Type from @Sets where Whole = 0
open ss; fetch next from ss into @Owner, @Type
while @@fetch_status = 0 BEGIN
    set @Raw = concat('{[SchemaName]}.DHS_AData_Raw_Data_', @Owner, '_', @Type)
    -- rows set aside while one of its files was replacing another
    declare @UpID nvarchar(20)
    declare h cursor local fast_forward for select ID from @Ups where Owner = @Owner and Type = @Type and Held is not null
    open h; fetch next from h into @UpID
    while @@fetch_status = 0 BEGIN
        exec {[SchemaName]}.Data_Upload_Hold @inCmd = 'DROP', @inRaw = @Raw, @inUploadID = @UpID, @outRows = @n output
        fetch next from h into @UpID
    END
    close h; deallocate h
    -- its rows (by file name), unless another workbook has a live upload of the same file
    declare @Gone table (FileName varchar(200) primary key)
    delete @Gone
    insert @Gone select distinct u.FileName from @Ups u
    where  u.Owner = @Owner and u.Type = @Type and u.FileName is not null
    and    not exists (select 1 from {[SchemaName]}.Data_Uploads x where x.ReportOwner = @Owner and x.ReportType = @Type and x.SourceFileName = u.FileName
                       and isnull(x.PlaybooksID, '') <> @inPlaybookID and x.UploadStatus not in ('Rejected', 'Superseded'))
    if object_id(@Raw) is not null and exists (select 1 from @Gone) BEGIN
        select @sql = concat('delete ', quotename(parsename(@Raw, 2)), '.', quotename(parsename(@Raw, 1)), ' where SourceFileName in (',
                             string_agg(cast(concat('''', replace(FileName, '''', ''''''), '''') as nvarchar(max)), ','), ')')
        from   @Gone
        exec (@sql)
    END
    delete o from {[SchemaName]}.Data_Row_Overrides o join @Gone g on g.FileName = o.SourceFileName where o.ReportOwner = @Owner and o.ReportType = @Type
    delete e from {[SchemaName]}.Data_Upload_Events e join @Ups u on u.ID = e.Data_UploadsID where u.Owner = @Owner and u.Type = @Type
    delete c from {[SchemaName]}.Data_Upload_Columns c join @Ups u on u.ID = c.Data_UploadsID where u.Owner = @Owner and u.Type = @Type
    -- uploads it replaced that belong to others are no longer replaced by it
    update x set SupersededByID = null from {[SchemaName]}.Data_Uploads x join @Ups u on u.ID = x.SupersededByID where u.Owner = @Owner and u.Type = @Type
    delete x from {[SchemaName]}.Data_Uploads x join @Ups u on u.ID = x.Data_UploadsID where u.Owner = @Owner and u.Type = @Type
    if object_id(concat('{[SchemaName]}.DHS_AData_Store_', @Owner, '_', @Type)) is not null
       and not exists (select 1 from {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type and UploadStatus in ('Imported', 'Checked'))
        insert @Refill values (@Owner, @Type)
    fetch next from ss into @Owner, @Type
END
close ss; deallocate ss

---------------------------------------------------------------------------------------------- the workbook
-- who deleted it, in the audit (Transactions_Playbooks: this Update, then the Delete)
update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = left(@inBy, 60), ReviewReason = N'Deleted (Workbook_Delete)' where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks_RuleLines   where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks_Rules       where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks_AnswerData  where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks_Answers     where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks_Questions   where PlaybooksID = @inPlaybookID
delete {[SchemaName]}.Playbooks             where PlaybooksID = @inPlaybookID
if @Source is not null and exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @Source) BEGIN
    select @Log = concat(N'Workbook "', @Title, N'" deleted, with ', QuestionsAnswered, N' answered question(s), ', Documents, N' document(s) and ',
                         FilesUploaded, N' uploaded file(s)', case when FileChecks > 0 then concat(N', ', FileChecks, N' file check(s)') end,
                         case when DataSetsDeleted is not null then concat(N'; data set(s) deleted: ', DataSetsDeleted) end, N'.')
    from   @Summary
    exec {[SchemaName]}.Notes_Log 'Playbooks', @Source, @Log, null, @inBy
END
COMMIT

-- after the transaction: the store refilled from what is left, and the rows view without the dropped data sets
declare rf cursor local fast_forward for select Owner, Type from @Refill
open rf; fetch next from rf into @Owner, @Type
while @@fetch_status = 0 BEGIN
    exec {[SchemaName]}.DHS_DataStoreLoad @inReportOwner = @Owner, @inReportType = @Type, @inReportScope = 'ALL'
    fetch next from rf into @Owner, @Type
END
close rf; deallocate rf
if exists (select 1 from @Sets where Whole = 1) and object_id('{[SchemaName]}.Data_Rows_View_Build') is not null
    exec {[SchemaName]}.Data_Rows_View_Build
select * from @Summary
return 0
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
