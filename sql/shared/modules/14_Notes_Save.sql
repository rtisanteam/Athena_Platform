/*  14_Notes_Save.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Notes_Save v2.0: a note on ANY record. Every table has Notes + Notes_History (Organisations: oNotes + oNotes_History);
    a changed note goes to the top of the record's journal with when and who, and the Transactions_ archive keeps the
    record before and after.
        @inRecord   a record type the portal already uses (Organisation, User, Group, Workbook, Collection, Library),
                    or the table's name (e.g. Playbooks_Questions, Workbooks_Questions, Workbooks_Evidence)
        @inID       the record's ID (<Table>ID)
    The permission is per record type (Security_Permissions ProcName Notes_Save, Command = @inRecord; '*' otherwise).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Notes_Save (
        @inRecord       varchar(128),
        @inID           nvarchar(20),
        @inNotes        varchar(2000),      -- the note as it is now; '' clears the Notes field (the journal is kept)
        @inBy           varchar(60) = 'System'
)
as
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
--[2.0              12/11/26    Rab / Claude    any table with Notes + Notes_History (playbook engine v2)
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @NotesCol sysname, @HistCol sysname, @Org nvarchar(20), @Old varchar(2000),
        @Found bit = 0, @sql nvarchar(max), @Now datetime = getdate(), @Who nvarchar(200)

select  @Table = t.TableName
from    (values ('Organisation', 'Organisations'), ('User', 'Users'), ('Group', 'Groups'), ('Collection', 'Playbooks_Collection'),
                ('Workbook', 'Workbooks'), ('Library', 'Playbooks_Library')) t (RecordType, TableName)
where   t.RecordType = @inRecord
set @Table = coalesce(@Table, @inRecord)
set @Key = @Table + 'ID'
select  @NotesCol = case when col_length('{[SchemaName]}.' + quotename(@Table), 'Notes') is not null then 'Notes'
                         when col_length('{[SchemaName]}.' + quotename(@Table), 'oNotes') is not null then 'oNotes' end
set @HistCol = @NotesCol + '_History'
if object_id('{[SchemaName]}.' + quotename(@Table)) is null or @Table like 'Transactions[_]%' or @NotesCol is null
   or col_length('{[SchemaName]}.' + quotename(@Table), @HistCol) is null or col_length('{[SchemaName]}.' + quotename(@Table), @Key) is null BEGIN
    raiserror('Notes cannot be kept on %s records.', 16, 1, @inRecord); return 1;
END

set @sql = N'select @Org = OrganisationsID, @Old = ' + quotename(@NotesCol) + N', @Found = 1 from {[SchemaName]}.' + quotename(@Table)
         + N' where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Org nvarchar(20) output, @Old varchar(2000) output, @Found bit output',
                   @inID, @Org output, @Old output, @Found output
if @Found = 0 BEGIN raiserror('That %s was not found.', 16, 1, @inRecord); return 1; END

---- security check ({[SchemaName]}.Security_Permissions; portal connections only)
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Notes_Save', @inRecord, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

set @inNotes = nullif(trim(replace(@inNotes, char(13) + char(10), char(10))), '')
if isnull(@inNotes, '') = isnull(trim(replace(@Old, char(13) + char(10), char(10))), '') BEGIN
    select Notes = @Old, Saved = cast(0 as bit)     -- nothing changed: no journal entry
    return 0
END

-- who: the person's name and user ID when it comes from the portal, otherwise whoever ran it
select  @Who = u.uFullName + ' (' + u.uLoginAccount + ')'
from    {[SchemaName]}.Users u
where   u.UsersID = cast(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') as nvarchar(20)) and {[SchemaName]}.Session_IsPortal() = 1
set @Who = coalesce(@Who, @inBy)
declare @Header nvarchar(300) = format(@Now, 'dd MMM yyyy HH:mm', 'en-GB') + N' ' + nchar(183) + N' ' + @Who

-- a cleared note changes the Notes field only; a new or changed note goes to the top of the journal
set @sql = N'update {[SchemaName]}.' + quotename(@Table) + N'
    set  ' + quotename(@NotesCol) + N' = @Notes,
         ' + quotename(@HistCol) + N' = case when @Notes is null then ' + quotename(@HistCol) + N'
                  else concat(@Header, char(10), @Notes, char(10), replicate(''-'', 40), char(10), ' + quotename(@HistCol) + N') end,
         Modified = @Now, ModifiedBy = left(@By, ' + cast(isnull(col_length('{[SchemaName]}.' + quotename(@Table), 'ModifiedBy'), 20) as nvarchar(5)) + N')
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Notes varchar(2000), @Header nvarchar(300), @Now datetime, @By varchar(60)',
                   @inID, @inNotes, @Header, @Now, @inBy
select Notes = @inNotes, Saved = cast(1 as bit)
return 0
GO
