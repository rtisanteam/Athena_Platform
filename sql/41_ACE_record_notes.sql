/*  41_ACE_record_notes.sql  (release 6.11.2.002 - notes and a notes journal on every record)

    Each record keeps a Notes field and a Notes_History journal:
        Organisations           oNotes (existing) + oNotes_History
        Users, Groups, Playbooks_Collection, Workbooks, Playbooks_Library
                                Notes + Notes_History
    ACE.Notes_Save @inRecord, @inID, @inNotes   saves the note; when it has changed, it is copied to the top of the
                                                journal with a line saying who added it and when, and a separator after it:

        02 Nov 2026 21:45 · Tony Org-Admin (torgadmin)
        <the note>
        ----------------------------------------
        <older entries>

    ACE.Portal_Record_Notes   the notes and journal of the session organisation's records, for the screens.
    The columns are added to the Transactions_ partners in the same order (the MasterTriggers archive with SELECT *).
    Safe to run again.
*/
SET NOCOUNT ON;
GO

DECLARE @cols TABLE (TableName sysname, ColumnName sysname, DataType nvarchar(50), Ord int);
INSERT @cols VALUES
    ('Organisations',        'oNotes_History', 'nvarchar(max) NULL', 2),
    ('Users',                'Notes',          'varchar(2000) NULL', 1), ('Users',                'Notes_History', 'nvarchar(max) NULL', 2),
    ('Groups',               'Notes',          'varchar(2000) NULL', 1), ('Groups',               'Notes_History', 'nvarchar(max) NULL', 2),
    ('Playbooks_Collection', 'Notes',          'varchar(2000) NULL', 1), ('Playbooks_Collection', 'Notes_History', 'nvarchar(max) NULL', 2),
    ('Workbooks',            'Notes',          'varchar(2000) NULL', 1), ('Workbooks',            'Notes_History', 'nvarchar(max) NULL', 2),
    ('Playbooks_Library',    'Notes',          'varchar(2000) NULL', 1), ('Playbooks_Library',    'Notes_History', 'nvarchar(max) NULL', 2);

DECLARE @t sysname, @c sysname, @d nvarchar(50), @sql nvarchar(max);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT TableName, ColumnName, DataType FROM @cols ORDER BY TableName, Ord;
OPEN cc; FETCH NEXT FROM cc INTO @t, @c, @d;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF COL_LENGTH('ACE.' + @t, @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.' + QUOTENAME(@t) + N' ADD ' + QUOTENAME(@c) + N' ' + @d; EXEC (@sql);
    END
    IF OBJECT_ID('ACE.Transactions_' + @t) IS NOT NULL AND COL_LENGTH('ACE.Transactions_' + @t, @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.' + QUOTENAME('Transactions_' + @t) + N' ADD ' + QUOTENAME(@c) + N' ' + @d; EXEC (@sql);
    END
    FETCH NEXT FROM cc INTO @t, @c, @d;
END
CLOSE cc; DEALLOCATE cc;

-- the archive copies with SELECT *, so every Transactions_ partner must still line up (3 audit columns first)
SELECT @t = NULL;
SELECT TOP 1 @t = x.TableName
FROM   (SELECT DISTINCT TableName FROM @cols) x
WHERE  OBJECT_ID('ACE.Transactions_' + x.TableName) IS NOT NULL
AND    EXISTS (SELECT 1 FROM sys.columns b WHERE b.object_id = OBJECT_ID('ACE.' + x.TableName)
               AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('ACE.Transactions_' + x.TableName)
                               AND a.name = b.name AND a.column_id = b.column_id + 3));
IF @t IS NOT NULL RAISERROR('Transactions_%s no longer lines up with %s.', 16, 1, @t, @t);
GO

CREATE OR ALTER PROCEDURE ACE.Notes_Save (
        @inRecord       varchar(30),        -- Organisation | User | Group | Collection | Workbook | Library
        @inID           nvarchar(20),       -- the record's ID (e.g. UsersID)
        @inNotes        varchar(2000),      -- the note as it is now; '' clears the Notes field (the journal is kept)
        @inBy           varchar(60) = 'System'
)
as
--[Purpose : save a record's note and, when it has changed, add it to the top of the record's notes journal
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @NotesCol sysname, @HistCol sysname, @Org nvarchar(20), @Old varchar(2000),
        @Found bit = 0, @sql nvarchar(max), @Now datetime = getdate(), @Who nvarchar(200)

select  @Table = t.TableName, @Key = t.KeyName, @NotesCol = t.NotesCol, @HistCol = t.HistCol
from    (values ('Organisation', 'Organisations',        'OrganisationsID',        'oNotes', 'oNotes_History'),
                ('User',         'Users',                'UsersID',                'Notes',  'Notes_History'),
                ('Group',        'Groups',               'GroupsID',               'Notes',  'Notes_History'),
                ('Collection',   'Playbooks_Collection', 'Playbooks_CollectionID', 'Notes',  'Notes_History'),
                ('Workbook',     'Workbooks',            'WorkbooksID',            'Notes',  'Notes_History'),
                ('Library',      'Playbooks_Library',    'Playbooks_LibraryID',    'Notes',  'Notes_History')
        ) t (RecordType, TableName, KeyName, NotesCol, HistCol)
where   t.RecordType = @inRecord
if @Table is null BEGIN raiserror('Notes cannot be kept on %s records.', 16, 1, @inRecord); return 1; END

set @sql = N'select @Org = OrganisationsID, @Old = ' + quotename(@NotesCol) + N', @Found = 1 from ACE.' + quotename(@Table)
         + N' where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Org nvarchar(20) output, @Old varchar(2000) output, @Found bit output',
                   @inID, @Org output, @Old output, @Found output
if @Found = 0 BEGIN raiserror('That %s was not found.', 16, 1, @inRecord); return 1; END

---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Notes_Save', @inRecord, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set @inNotes = nullif(trim(replace(@inNotes, char(13) + char(10), char(10))), '')
if isnull(@inNotes, '') = isnull(trim(replace(@Old, char(13) + char(10), char(10))), '') BEGIN
    select Notes = @Old, Saved = cast(0 as bit)     -- nothing changed: no journal entry
    return 0
END

-- who: the person's name and user ID when it comes from the portal, otherwise whoever ran it
select  @Who = u.uFullName + ' (' + u.uLoginAccount + ')'
from    ACE.Users u
where   u.UsersID = cast(SESSION_CONTEXT(N'ACE.UsersID') as nvarchar(20)) and ACE.Session_IsPortal() = 1
set @Who = coalesce(@Who, @inBy)
declare @Header nvarchar(300) = format(@Now, 'dd MMM yyyy HH:mm', 'en-GB') + N' ' + nchar(183) + N' ' + @Who

-- a cleared note changes the Notes field only; a new or changed note goes to the top of the journal
set @sql = N'update ACE.' + quotename(@Table) + N'
    set  ' + quotename(@NotesCol) + N' = @Notes,
         ' + quotename(@HistCol) + N' = case when @Notes is null then ' + quotename(@HistCol) + N'
                  else concat(@Header, char(10), @Notes, char(10), replicate(''-'', 40), char(10), ' + quotename(@HistCol) + N') end,
         Modified = @Now, ModifiedBy = left(@By, 20)
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Notes varchar(2000), @Header nvarchar(300), @Now datetime, @By varchar(60)',
                   @inID, @inNotes, @Header, @Now, @inBy
select Notes = @inNotes, Saved = cast(1 as bit)
return 0
GO

-- notes follow the record's own rules: anyone who can work in the organisation keeps notes on its collections and
-- workbooks; the organisation, its people, groups and library listings are for Org Admins
MERGE ACE.Security_Permissions AS t
USING (VALUES ('Notes_Save', '*',          'OrgAdmin', 'notes on an organisation, person, group or library listing'),
              ('Notes_Save', 'Collection', 'Write',    'notes on a collection'),
              ('Notes_Save', 'Workbook',   'Write',    'notes on a workbook')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

-- the session organisation's record notes (the journal is newest first)
CREATE OR ALTER VIEW ACE.Portal_Record_Notes
as
select  n.* from (
select  RecordType = 'Organisation', RecordID = OrganisationsID, OrganisationsID, Notes = oNotes, Notes_History = oNotes_History from ACE.Organisations
union all select 'User',       UsersID,                OrganisationsID, Notes, Notes_History from ACE.Users
union all select 'Group',      GroupsID,               OrganisationsID, Notes, Notes_History from ACE.Groups
union all select 'Collection', Playbooks_CollectionID, OrganisationsID, Notes, Notes_History from ACE.Playbooks_Collection
union all select 'Workbook',   WorkbooksID,            OrganisationsID, Notes, Notes_History from ACE.Workbooks
union all select 'Library',    Playbooks_LibraryID,    OrganisationsID, Notes, Notes_History from ACE.Playbooks_Library
) n
where   n.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))
GO
