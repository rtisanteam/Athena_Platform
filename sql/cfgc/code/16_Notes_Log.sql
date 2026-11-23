-- Code: Procedure  Notes_Log  v1.0  Adds an entry to the top of a record's notes history (what changed, and the note); clears the note
CREATE OR ALTER PROCEDURE {[SchemaName]}.Notes_Log (
        @inTable    sysname,                -- the table, e.g. Playbooks, Playbooks_Rules
        @inID       nvarchar(20),           -- the record (<Table>ID)
        @inText     nvarchar(2000),         -- what was done, e.g. "Rule DC7 Payment date excluded."
        @inNote     nvarchar(2000) = null,  -- the person's note or reason, if any
        @inBy       varchar(60) = 'System'
)
as
--[Purpose : the notes standard. Every record has Notes (where a note is typed) and Notes_History (its journal, newest
--[          first). An entry is:
--[              24 Nov 2026 20:21:05 · Rab Bassi (rbassi)
--[              Rule DC7 Payment date excluded.
--[              Note: not held by this client
--[              ----------------------------------------
--[          A note typed on the record and not yet logged goes into the same entry, and the Notes field is cleared.
--[          Internal: called by procedures that have already checked who may make the change.
--[1.0              24/11/26    Rab / Claude    Initial release
set nocount on
declare @Key sysname = @inTable + 'ID', @sql nvarchar(max), @Header nvarchar(300) = {[SchemaName]}.Notes_Header(@inBy)
if object_id('{[SchemaName]}.' + quotename(@inTable)) is null or col_length('{[SchemaName]}.' + quotename(@inTable), 'Notes_History') is null
   or col_length('{[SchemaName]}.' + quotename(@inTable), @Key) is null
BEGIN raiserror('Notes cannot be kept on %s records.', 16, 1, @inTable); return 1; END
if nullif(trim(@inText), '') is null and nullif(trim(@inNote), '') is null return 0

set @sql = N'update {[SchemaName]}.' + quotename(@inTable) + N'
    set Notes_History = concat(@Header, nchar(10), nullif(trim(@Text), ''''),
                               case when nullif(trim(@Text), '''') is not null and coalesce(nullif(trim(@Note), ''''), nullif(trim(Notes), '''')) is not null then nchar(10) end,
                               case when nullif(trim(@Note), '''') is not null then concat(N''Note: '', trim(@Note)) end,
                               case when nullif(trim(@Note), '''') is not null and nullif(trim(Notes), '''') is not null then nchar(10) end,
                               case when nullif(trim(Notes), '''') is not null then concat(N''Note: '', trim(Notes)) end,
                               nchar(10), replicate(N''-'', 40), nchar(10), Notes_History),
        Notes = null
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Header nvarchar(300), @Text nvarchar(2000), @Note nvarchar(2000)', @inID, @Header, @inText, @inNote
return 0
