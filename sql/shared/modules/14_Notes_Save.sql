/*  14_Notes_Save.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Notes_Save v3.0: a note on ANY record, by the notes standard. Every table has Notes + Notes_History
    (Organisations: oNotes + oNotes_History). The note typed on screen is a new entry: it goes to the top of the
    record's journal, and the Notes field is cleared, e.g.
        26 Nov 2026 10:15:02 - Rab Bassi (rbassi)
        Note: spoke to the client, file to follow
        ----------------------------------------
    (the header comes from Notes_Header, so it also shows whom a person was viewing as).
        @inRecord   a record type the portal already uses (Organisation, User, Group, Workbook, Collection, Library),
                    or the table's name (e.g. Playbooks_Questions, Workbooks_Questions, Workbooks_Evidence)
        @inID       the record's ID (<Table>ID)
        @inNotes    the new entry; empty adds nothing
    The permission is per record type (Security_Permissions ProcName Notes_Save, Command = @inRecord; '*' otherwise).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Notes_Save (
        @inRecord       varchar(128),
        @inID           nvarchar(20),
        @inNotes        nvarchar(2000),     -- the new entry; empty adds nothing
        @inBy           varchar(60) = 'System'
)
as
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
--[2.0              12/11/26    Rab / Claude    any table with Notes + Notes_History (playbook engine v2)
--[3.0              26/11/26    Rab / Claude    the notes standard: each save is a new journal entry (Notes_Header) and
--[                                             the Notes field is cleared
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @NotesCol sysname, @HistCol sysname, @Org nvarchar(20),
        @Found bit = 0, @sql nvarchar(max), @Header nvarchar(400)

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

set @sql = N'select @Org = OrganisationsID, @Found = 1 from {[SchemaName]}.' + quotename(@Table) + N' where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Org nvarchar(20) output, @Found bit output', @inID, @Org output, @Found output
if @Found = 0 BEGIN raiserror('That %s was not found.', 16, 1, @inRecord); return 1; END

---- security check ({[SchemaName]}.Security_Permissions; portal connections only)
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Notes_Save', @inRecord, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

set @inNotes = nullif(trim(replace(@inNotes, nchar(13) + nchar(10), nchar(10))), N'')
if @inNotes is null BEGIN
    select Saved = cast(0 as bit)       -- nothing typed: no journal entry
    return 0
END

set @Header = {[SchemaName]}.Notes_Header(@inBy)
set @sql = N'update {[SchemaName]}.' + quotename(@Table) + N'
    set  ' + quotename(@HistCol) + N' = concat(@Header, nchar(10), N''Note: '', @Notes, nchar(10), replicate(N''-'', 40), nchar(10), ' + quotename(@HistCol) + N'),
         ' + quotename(@NotesCol) + N' = null,
         Modified = getdate(), ModifiedBy = left(@By, ' + cast(isnull(col_length('{[SchemaName]}.' + quotename(@Table), 'ModifiedBy'), 20) as nvarchar(5)) + N')
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Notes nvarchar(2000), @Header nvarchar(400), @By varchar(60)', @inID, @inNotes, @Header, @inBy
select Saved = cast(1 as bit)
return 0
GO
