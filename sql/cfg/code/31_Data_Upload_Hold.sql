-- Code: Procedure  Data_Upload_Hold  v1.0  Sets an upload's raw rows aside while its replacement is checked, and puts them back
/*  Called by Data_Upload only (never from the portal). The rows go to <raw table>_Replaced with the upload's ID, so
    they are out of the checks and the rows view; the data store keeps them until the replacement is loaded.
    HOLD     moves the rows of @inFileName from the raw table to the held table (tagged with @inUploadID)
    RESTORE  moves the upload's held rows back, with their RawRowID (so row decisions on them still apply)
    DROP     deletes the upload's held rows (its replacement was loaded)
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Upload_Hold (
        @inCmd          varchar(10),        -- HOLD | RESTORE | DROP
        @inRaw          nvarchar(300),      -- the raw table, e.g. CFG.DHS_AData_Raw_Data_CFGC_EXN_AR
        @inUploadID     nvarchar(20),
        @inFileName     varchar(200) = null,
        @outRows        int = null output
)
as
--[Purpose : sets an upload's raw rows aside while its replacement is checked, and puts them back
--[1.0              21/11/26    Rab / Claude    Initial release (6.11.13.016)
set nocount on
if @@NESTLEVEL < 2 BEGIN raiserror('Data_Upload_Hold is run by Data_Upload only.', 16, 1); return 1; END
declare @Schema sysname = parsename(@inRaw, 2), @Name sysname = parsename(@inRaw, 1), @sql nvarchar(max), @cols nvarchar(max)
declare @Raw nvarchar(300) = concat(quotename(@Schema), '.', quotename(@Name)),
        @Held nvarchar(300) = concat(quotename(@Schema), '.', quotename(concat(@Name, '_Replaced'))),
        @HeldPlain nvarchar(300) = concat(@Schema, '.', @Name, '_Replaced')
set @outRows = 0
if object_id(@Raw) is null return 0

if @inCmd = 'HOLD' BEGIN
    -- the held table: the raw table's columns (no identity, so RawRowID keeps its value) and the upload it is held for
    if object_id(@HeldPlain) is null BEGIN
        set @sql = concat('select top 0 HeldForUploadID = cast(null as nvarchar(20)), * into ', @Held, ' from ', @Raw,
                          ' union all select top 0 null, * from ', @Raw, ';',
                          ' create index IX_HeldFor on ', @Held, ' (HeldForUploadID);')
        exec (@sql)
    END
    -- columns the raw table gained since (fields added to the column map)
    select @sql = string_agg(cast(concat('alter table ', @Held, ' add ', quotename(c.name), ' ',
                  case when t.name in ('varchar', 'char', 'varbinary', 'binary') then concat(t.name, '(', iif(c.max_length = -1, 'max', cast(c.max_length as varchar(5))), ')')
                       when t.name in ('nvarchar', 'nchar') then concat(t.name, '(', iif(c.max_length = -1, 'max', cast(c.max_length / 2 as varchar(5))), ')')
                       when t.name in ('decimal', 'numeric') then concat(t.name, '(', c.precision, ',', c.scale, ')')
                       when t.name in ('datetime2', 'time', 'datetimeoffset') then concat(t.name, '(', c.scale, ')')
                       else t.name end, ' null;') as nvarchar(max)), ' ')
    from   sys.columns c join sys.types t on t.user_type_id = c.user_type_id
    where  c.object_id = object_id(@Raw) and col_length(@HeldPlain, c.name) is null
    if @sql is not null exec (@sql)
    select @cols = string_agg(cast(quotename(name) as nvarchar(max)), ', ') within group (order by column_id) from sys.columns where object_id = object_id(@Raw)
    set @sql = concat('insert into ', @Held, ' (HeldForUploadID, ', @cols, ') select @id, ', @cols, ' from ', @Raw, ' where SourceFileName = @f;',
                      ' set @n = @@rowcount; delete ', @Raw, ' where SourceFileName = @f;')
    exec sp_executesql @sql, N'@id nvarchar(20), @f varchar(200), @n int output', @id = @inUploadID, @f = @inFileName, @n = @outRows output
    return 0
END

if object_id(@HeldPlain) is null return 0

if @inCmd = 'RESTORE' BEGIN
    -- the columns both have (the raw table may have gained some since: those stay empty, as for any older row)
    select @cols = string_agg(cast(quotename(name) as nvarchar(max)), ', ') within group (order by column_id)
    from   sys.columns where object_id = object_id(@Raw) and col_length(@HeldPlain, name) is not null
    declare @Ident bit = case when exists (select 1 from sys.identity_columns where object_id = object_id(@Raw)) then 1 else 0 end
    set @sql = concat(iif(@Ident = 1, concat('set identity_insert ', @Raw, ' on; '), ''),
                      'insert into ', @Raw, ' (', @cols, ') select ', @cols, ' from ', @Held, ' where HeldForUploadID = @id; set @n = @@rowcount;',
                      iif(@Ident = 1, concat(' set identity_insert ', @Raw, ' off;'), ''),
                      ' delete ', @Held, ' where HeldForUploadID = @id;')
    exec sp_executesql @sql, N'@id nvarchar(20), @n int output', @id = @inUploadID, @n = @outRows output
    return 0
END

if @inCmd = 'DROP' BEGIN
    set @sql = concat('delete ', @Held, ' where HeldForUploadID = @id; set @n = @@rowcount;')
    exec sp_executesql @sql, N'@id nvarchar(20), @n int output', @id = @inUploadID, @n = @outRows output
    return 0
END
raiserror('Use HOLD, RESTORE or DROP.', 16, 1)
return 1
