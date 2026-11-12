/*  00_CodeStore_InstallTable.sql  (shared, {[SchemaName]} template - Rtisan platform 6.11.12)

    Installs a table whose definition is kept in {[SchemaName]}.CodeStore (category `Table`, name = the table name).
    The definition is a CREATE TABLE {[SchemaName]}.{@TableName} ( ... ) with backticks for quotes, and two tokens that
    give every table the same standard columns:
        {@KeyColumns}     ID (identity), <Table>ID, StatusID, OrganisationsID
        {@AuditColumns}   Notes, Notes_History, Created, CreatedBy, Modified, ModifiedBy
    The installer adds the primary key on ID and an index on <Table>ID, then:
        - new table:      creates it, its Transactions_ archive (the same columns in the same order, after ActionType,
                          ActionDate and ArchiveFromTable) and its MasterTrigger (CodeStore Trigger template)
        - existing table: adds any column the definition has gained, to the table and to its archive (at the end, so
                          the archive keeps the same order); columns are never dropped or changed
    EXEC {[SchemaName]}.CodeStore_InstallTable 'Playbooks'            -- latest version in CodeStore
    EXEC {[SchemaName]}.CodeStore_InstallTable 'Playbooks', 1.0       -- a given version
    Not available from the portal (Security_Permissions has no row, so it is denied).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.CodeStore_InstallTable (
        @inTableName    sysname,
        @inVersion      real    = null
)
as
--[ChangeLog
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('CodeStore_InstallTable', 'INSTALL', null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

declare @Schema sysname = N'{[SchemaName]}', @T sysname = @inTableName, @Tmp sysname = @inTableName + N'__new',
        @Code nvarchar(max), @Ver real, @Sql nvarchar(max), @Key nvarchar(max), @Audit nvarchar(max), @Added int = 0,
        @Col sysname, @ColDef nvarchar(max), @Tpl nvarchar(max), @Sys nvarchar(20) = {[SchemaName]}.GETOrganisationID('GETID', '/System')

select  top 1 @Code = CSCodeString, @Ver = CSVersion
from    {[SchemaName]}.CodeStore
where   OrganisationsID = @Sys and CSCategory = 'Table' and CSName = @T and (@inVersion is null or CSVersion = @inVersion)
order   by CSVersion desc
if @Code is null BEGIN raiserror('No Table definition for %s in CodeStore.', 16, 1, @T); return 1; END

set @Key   = N'    [ID] bigint IDENTITY(1,1) NOT NULL,' + char(10)
           + N'    [' + @T + N'ID] nvarchar(20) NULL,' + char(10)
           + N'    [StatusID] nvarchar(20) NULL,' + char(10)
           + N'    [OrganisationsID] nvarchar(20) NOT NULL,'
set @Audit = N'    [Notes] varchar(2000) NULL,' + char(10)
           + N'    [Notes_History] nvarchar(max) NULL,' + char(10)
           + N'    [Created] datetime NULL DEFAULT (getdate()),' + char(10)
           + N'    [CreatedBy] varchar(60) NULL,' + char(10)
           + N'    [Modified] datetime NULL,' + char(10)
           + N'    [ModifiedBy] varchar(60) NULL'
-- the placeholder is built in two parts so that installing this procedure does not replace it
declare @Placeholder nvarchar(20) = N'{[Schema' + N'Name]}'
set @Code = replace(replace(replace(replace(@Code, '`', ''''), @Placeholder, @Schema), '{@KeyColumns}', @Key), '{@AuditColumns}', @Audit)

---------------------------------------------------------------------------------------------- 1. new table
if object_id(quotename(@Schema) + '.' + quotename(@T)) is null BEGIN
    set @Sql = replace(@Code, '{@TableName}', @T)
    exec sp_executesql @Sql
    set @Sql = N'ALTER TABLE ' + quotename(@Schema) + '.' + quotename(@T) + N' ADD CONSTRAINT ' + quotename('PK_' + @T) + N' PRIMARY KEY CLUSTERED ([ID]);'
             + N'CREATE INDEX ' + quotename('IX_' + @T + '_Key') + N' ON ' + quotename(@Schema) + '.' + quotename(@T) + N' (' + quotename(@T + 'ID') + N');'
    exec sp_executesql @Sql
    print concat('Created ', @Schema, '.', @T, ' (definition v', @Ver, ').')
END
ELSE BEGIN
---------------------------------------------------------------------------------------------- 2. existing table: add new columns
    if object_id(quotename(@Schema) + '.' + quotename(@Tmp)) is not null BEGIN
        set @Sql = N'DROP TABLE ' + quotename(@Schema) + '.' + quotename(@Tmp); exec sp_executesql @Sql
    END
    set @Sql = replace(@Code, '{@TableName}', @Tmp)
    exec sp_executesql @Sql
    declare nc cursor local fast_forward for
        select  c.name,
                quotename(c.name) + ' ' +
                case when ty.name in ('varchar','char','varbinary','binary') then ty.name + '(' + case when c.max_length = -1 then 'max' else cast(c.max_length as varchar(10)) end + ')'
                     when ty.name in ('nvarchar','nchar') then ty.name + '(' + case when c.max_length = -1 then 'max' else cast(c.max_length / 2 as varchar(10)) end + ')'
                     when ty.name in ('decimal','numeric') then ty.name + '(' + cast(c.precision as varchar(5)) + ',' + cast(c.scale as varchar(5)) + ')'
                     else ty.name end + ' NULL'
                + case when dc.definition is not null then ' DEFAULT ' + dc.definition else '' end
        from    sys.columns c
        join    sys.types ty on ty.user_type_id = c.user_type_id
        left join sys.default_constraints dc on dc.object_id = c.default_object_id
        where   c.object_id = object_id(quotename(@Schema) + '.' + quotename(@Tmp))
        and     col_length(quotename(@Schema) + '.' + quotename(@T), c.name) is null
        order   by c.column_id
    open nc; fetch next from nc into @Col, @ColDef
    while @@fetch_status = 0 BEGIN
        -- new columns are added as NULL (with their default), so existing rows stay valid
        set @Sql = N'ALTER TABLE ' + quotename(@Schema) + '.' + quotename(@T) + N' ADD ' + @ColDef
        exec sp_executesql @Sql
        if object_id(quotename(@Schema) + '.' + quotename('Transactions_' + @T)) is not null
           and col_length(quotename(@Schema) + '.' + quotename('Transactions_' + @T), @Col) is null BEGIN
            set @ColDef = left(@ColDef, charindex(' NULL', @ColDef) + 4)
            set @Sql = N'ALTER TABLE ' + quotename(@Schema) + '.' + quotename('Transactions_' + @T) + N' ADD ' + @ColDef
            exec sp_executesql @Sql
        END
        set @Added += 1
        fetch next from nc into @Col, @ColDef
    END
    close nc; deallocate nc
    set @Sql = N'DROP TABLE ' + quotename(@Schema) + '.' + quotename(@Tmp); exec sp_executesql @Sql
    print concat(@Schema, '.', @T, ' exists: ', @Added, ' column(s) added (definition v', @Ver, ').')
END

---------------------------------------------------------------------------------------------- 3. the Transactions_ archive
if object_id(quotename(@Schema) + '.' + quotename('Transactions_' + @T)) is null BEGIN
    select  @Sql = N'CREATE TABLE ' + quotename(@Schema) + '.' + quotename('Transactions_' + @T) + N' (' + char(10)
                 + N'    [ActionType] varchar(10) NULL,' + char(10) + N'    [ActionDate] datetime NULL,' + char(10) + N'    [ArchiveFromTable] varchar(20) NULL,' + char(10)
                 + string_agg(cast('    ' + quotename(c.name) + ' ' +
                     case when ty.name in ('varchar','char','varbinary','binary') then ty.name + '(' + case when c.max_length = -1 then 'max' else cast(c.max_length as varchar(10)) end + ')'
                          when ty.name in ('nvarchar','nchar') then ty.name + '(' + case when c.max_length = -1 then 'max' else cast(c.max_length / 2 as varchar(10)) end + ')'
                          when ty.name in ('decimal','numeric') then ty.name + '(' + cast(c.precision as varchar(5)) + ',' + cast(c.scale as varchar(5)) + ')'
                          else ty.name end + ' NULL' as nvarchar(max)), ',' + char(10)) within group (order by c.column_id)
                 + char(10) + N');'
    from    sys.columns c join sys.types ty on ty.user_type_id = c.user_type_id
    where   c.object_id = object_id(quotename(@Schema) + '.' + quotename(@T))
    exec sp_executesql @Sql
END

---------------------------------------------------------------------------------------------- 4. the MasterTrigger
if object_id(quotename(@Schema) + '.' + quotename(@T + '_MasterTrigger')) is null BEGIN
    select  top 1 @Tpl = CSCodeString from {[SchemaName]}.CodeStore
    where   OrganisationsID = @Sys and CSCategory = 'Trigger' and CSName = 'Default_Transactions_MasterTrigger' order by CSVersion desc
    if @Tpl is null BEGIN raiserror('No MasterTrigger template in CodeStore.', 16, 1); return 1; END
    set @Sql = replace(replace(replace(@Tpl, '`', ''''), @Placeholder, @Schema), '{@TableName}', @T)
    if @Sql not like '%CREATE OR ALTER TRIGGER%' set @Sql = replace(@Sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER')
    exec sp_executesql @Sql
END
return 0
GO
