/*  AthenaCE - clone the base structure of one schema into a new (premium) schema.
    Run by rebuild.ps1 -Schema <TARGET> before scripts 01-28 (this script is not schema-rewritten; it uses variables):
        sqlcmd ... -v Schema=ACE_RVER SourceSchema=ACE -i 00_ACE_clone_base.sql
    The target schema must already exist (rebuild.ps1 creates it, owned by AppLogin_ACE).

    1. every table in SourceSchema that the target does not have: columns, types, identity, defaults, primary key,
       check constraints and other indexes (structure only - no data)
    2. seed data: the System organisation, all System keywords (settings), and the CodeStore templates
    3. base modules: GETUniqueID, GETOrganisationID, GETKeywordID, the Session_ check functions, AuditEnabled,
       CodeStore_Manage and the library catalogue refresh triggers (schema references rewritten to the target;
       session keys such as N'ACE.OrgID' are left unchanged)
    4. a MasterTrigger for every table that has a Transactions_ partner, from the latest CodeStore template
    Scripts 01-28 then add / refresh everything else exactly as they do for ACE. Safe to re-run: existing objects are skipped.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @src sysname = N'$(SourceSchema)', @dst sysname = N'$(Schema)';
IF @dst = @src BEGIN RAISERROR('The target schema must differ from the source schema.', 16, 1); RETURN; END
IF SCHEMA_ID(@src) IS NULL BEGIN RAISERROR('Source schema %s not found.', 16, 1, @src); RETURN; END
IF SCHEMA_ID(@dst) IS NULL BEGIN RAISERROR('Schema %s does not exist - rebuild.ps1 -Schema creates it.', 16, 1, @dst); RETURN; END

DECLARE @t sysname, @obj int, @sql nvarchar(max), @cols nvarchar(max), @pk nvarchar(max), @chk nvarchar(max),
        @idx sysname, @Tables int = 0, @Indexes int = 0, @Modules int = 0, @Triggers int = 0, @def nvarchar(max), @pos int;

---------------------------------------------------------------------------------------------- 1. tables
DECLARE tb CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.tables WHERE schema_id = SCHEMA_ID(@src) ORDER BY name;
OPEN tb; FETCH NEXT FROM tb INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF OBJECT_ID(QUOTENAME(@dst) + '.' + QUOTENAME(@t)) IS NULL BEGIN
        SET @obj = OBJECT_ID(QUOTENAME(@src) + '.' + QUOTENAME(@t));

        SELECT @cols = STRING_AGG(CAST(x.coldef AS nvarchar(max)), ',' + CHAR(13) + CHAR(10)) WITHIN GROUP (ORDER BY x.column_id)
        FROM ( SELECT c.column_id,
                      coldef = '    ' + QUOTENAME(c.name) + ' ' +
                        CASE WHEN ty.name IN ('varchar', 'char', 'varbinary', 'binary')
                                  THEN ty.name + '(' + CASE WHEN c.max_length = -1 THEN 'max' ELSE CAST(c.max_length AS varchar(10)) END + ')'
                             WHEN ty.name IN ('nvarchar', 'nchar')
                                  THEN ty.name + '(' + CASE WHEN c.max_length = -1 THEN 'max' ELSE CAST(c.max_length / 2 AS varchar(10)) END + ')'
                             WHEN ty.name IN ('decimal', 'numeric')
                                  THEN ty.name + '(' + CAST(c.precision AS varchar(5)) + ',' + CAST(c.scale AS varchar(5)) + ')'
                             WHEN ty.name IN ('datetime2', 'time', 'datetimeoffset')
                                  THEN ty.name + '(' + CAST(c.scale AS varchar(5)) + ')'
                             ELSE ty.name END
                      + CASE WHEN c.is_identity = 1 THEN ' IDENTITY(' + CAST(ic.seed_value AS varchar(20)) + ',' + CAST(ic.increment_value AS varchar(20)) + ')' ELSE '' END
                      + CASE WHEN c.is_nullable = 1 THEN ' NULL' ELSE ' NOT NULL' END
                      + CASE WHEN dc.name IS NOT NULL THEN ' CONSTRAINT ' + QUOTENAME(dc.name) + ' DEFAULT ' + dc.definition ELSE '' END
               FROM   sys.columns c
               JOIN   sys.types ty ON ty.user_type_id = c.user_type_id
               LEFT JOIN sys.identity_columns ic ON ic.object_id = c.object_id AND ic.column_id = c.column_id
               LEFT JOIN sys.default_constraints dc ON dc.object_id = c.default_object_id
               WHERE  c.object_id = @obj ) x;

        SET @pk = NULL;
        SELECT @pk = ',' + CHAR(13) + CHAR(10) + '    CONSTRAINT ' + QUOTENAME(kc.name) + ' PRIMARY KEY ' + i.type_desc + ' ('
                     + STRING_AGG(QUOTENAME(col.name) + CASE WHEN ixc.is_descending_key = 1 THEN ' DESC' ELSE '' END, ', ') WITHIN GROUP (ORDER BY ixc.key_ordinal) + ')'
        FROM   sys.key_constraints kc
        JOIN   sys.indexes i ON i.object_id = kc.parent_object_id AND i.index_id = kc.unique_index_id
        JOIN   sys.index_columns ixc ON ixc.object_id = i.object_id AND ixc.index_id = i.index_id AND ixc.is_included_column = 0
        JOIN   sys.columns col ON col.object_id = ixc.object_id AND col.column_id = ixc.column_id
        WHERE  kc.parent_object_id = @obj AND kc.type = 'PK'
        GROUP  BY kc.name, i.type_desc;

        SELECT @chk = STRING_AGG(CAST(',' + CHAR(13) + CHAR(10) + '    CONSTRAINT ' + QUOTENAME(name) + ' CHECK ' + definition AS nvarchar(max)), '')
        FROM   sys.check_constraints WHERE parent_object_id = @obj;

        SET @sql = N'CREATE TABLE ' + QUOTENAME(@dst) + N'.' + QUOTENAME(@t) + N' (' + CHAR(13) + CHAR(10) + @cols + ISNULL(@pk, N'') + ISNULL(@chk, N'') + CHAR(13) + CHAR(10) + N');';
        EXEC sp_executesql @sql;
        SET @Tables += 1;

        -- other indexes
        DECLARE ix CURSOR LOCAL FAST_FORWARD FOR
            SELECT i.name FROM sys.indexes i WHERE i.object_id = @obj AND i.type > 0 AND i.is_primary_key = 0 AND i.is_unique_constraint = 0;
        OPEN ix; FETCH NEXT FROM ix INTO @idx;
        WHILE @@FETCH_STATUS = 0 BEGIN
            SELECT @sql = N'CREATE ' + CASE WHEN i.is_unique = 1 THEN N'UNIQUE ' ELSE N'' END + i.type_desc + N' INDEX ' + QUOTENAME(i.name)
                        + N' ON ' + QUOTENAME(@dst) + N'.' + QUOTENAME(@t) + N' ('
                        + (SELECT STRING_AGG(QUOTENAME(c.name) + CASE WHEN x.is_descending_key = 1 THEN ' DESC' ELSE '' END, ', ') WITHIN GROUP (ORDER BY x.key_ordinal)
                           FROM sys.index_columns x JOIN sys.columns c ON c.object_id = x.object_id AND c.column_id = x.column_id
                           WHERE x.object_id = i.object_id AND x.index_id = i.index_id AND x.is_included_column = 0) + N')'
                        + ISNULL(N' INCLUDE (' + (SELECT STRING_AGG(QUOTENAME(c.name), ', ')
                           FROM sys.index_columns x JOIN sys.columns c ON c.object_id = x.object_id AND c.column_id = x.column_id
                           WHERE x.object_id = i.object_id AND x.index_id = i.index_id AND x.is_included_column = 1) + N')', N'')
                        + ISNULL(N' WHERE ' + i.filter_definition, N'') + N';'
            FROM   sys.indexes i WHERE i.object_id = @obj AND i.name = @idx;
            EXEC sp_executesql @sql;
            SET @Indexes += 1;
            FETCH NEXT FROM ix INTO @idx;
        END
        CLOSE ix; DEALLOCATE ix;
    END
    FETCH NEXT FROM tb INTO @t;
END
CLOSE tb; DEALLOCATE tb;

---------------------------------------------------------------------------------------------- 2. seed data (before any triggers, so IDs are copied as they are)
DECLARE @seed TABLE (TableName sysname, KeyColumn sysname, Filter nvarchar(400));
INSERT @seed VALUES
    ('Organisations', 'OrganisationsID', N'oName = ''System'''),
    ('Keywords',      'KeywordsID',      N'OrganisationsID = (SELECT OrganisationsID FROM ' + QUOTENAME(@src) + N'.Organisations WHERE oName = ''System'')'),
    ('CodeStore',     'CodeStoreID',     N'1 = 1');
DECLARE @key sysname, @flt nvarchar(400), @collist nvarchar(max), @n int;
DECLARE sd CURSOR LOCAL FAST_FORWARD FOR SELECT TableName, KeyColumn, Filter FROM @seed;
OPEN sd; FETCH NEXT FROM sd INTO @t, @key, @flt;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @collist = STRING_AGG(QUOTENAME(name), ', ') WITHIN GROUP (ORDER BY column_id)
    FROM   sys.columns WHERE object_id = OBJECT_ID(QUOTENAME(@src) + '.' + QUOTENAME(@t)) AND is_identity = 0 AND is_computed = 0;
    SET @sql = N'INSERT INTO ' + QUOTENAME(@dst) + N'.' + QUOTENAME(@t) + N' (' + @collist + N') SELECT ' + @collist
             + N' FROM ' + QUOTENAME(@src) + N'.' + QUOTENAME(@t) + N' s WHERE ' + @flt
             + N' AND NOT EXISTS (SELECT 1 FROM ' + QUOTENAME(@dst) + N'.' + QUOTENAME(@t) + N' d WHERE d.' + QUOTENAME(@key) + N' = s.' + QUOTENAME(@key) + N');'
             + N' SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    PRINT CONCAT('Seeded ', @t, ': ', @n, ' row(s)');
    FETCH NEXT FROM sd INTO @t, @key, @flt;
END
CLOSE sd; DEALLOCATE sd;
SET @sql = N'UPDATE ' + QUOTENAME(@dst) + N'.Organisations SET oSchemaName = @dst WHERE oName = ''System'' AND ISNULL(oSchemaName, '''') <> @dst;';
EXEC sp_executesql @sql, N'@dst sysname', @dst = @dst;

---------------------------------------------------------------------------------------------- 3. base modules
DECLARE @m sysname;
DECLARE md CURSOR LOCAL FAST_FORWARD FOR
    SELECT o.name FROM sys.objects o
    WHERE  o.schema_id = SCHEMA_ID(@src)
    AND   (o.name IN ('GETUniqueID', 'GETOrganisationID', 'GETKeywordID', 'Session_IsPortal', 'Session_UsersID', 'Session_UserID',
                       'Session_OrgOf', 'Session_Check', 'AuditEnabled', 'CodeStore_Manage') OR o.name LIKE '%[_]Tr[_]LibraryList[_]Refresh')
    ORDER  BY CASE o.name WHEN 'GETUniqueID' THEN 1 WHEN 'GETOrganisationID' THEN 2 WHEN 'GETKeywordID' THEN 3
                          WHEN 'Session_IsPortal' THEN 4 WHEN 'Session_UsersID' THEN 5 WHEN 'Session_UserID' THEN 6
                          WHEN 'Session_OrgOf' THEN 7 WHEN 'Session_Check' THEN 8
                          WHEN 'AuditEnabled' THEN 9 WHEN 'CodeStore_Manage' THEN 10 ELSE 11 END, o.name;   -- dependency order
OPEN md; FETCH NEXT FROM md INTO @m;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF OBJECT_ID(QUOTENAME(@dst) + '.' + QUOTENAME(@m)) IS NULL BEGIN
        -- rewrite schema references, keeping session keys (N'ACE.OrgID' ...) unchanged
        SET @def = OBJECT_DEFINITION(OBJECT_ID(QUOTENAME(@src) + '.' + QUOTENAME(@m)));
        SET @def = REPLACE(REPLACE(@def, N'N''''' + @src + N'.', N'~SK2~'), N'N''' + @src + N'.', N'~SK1~');
        SET @def = REPLACE(@def, @src + N'.', @dst + N'.');
        SET @def = REPLACE(REPLACE(@def, N'~SK2~', N'N''''' + @src + N'.'), N'~SK1~', N'N''' + @src + N'.');
        IF @def NOT LIKE '%create or alter%' BEGIN
            SET @pos = PATINDEX('%create%', @def);
            SET @def = STUFF(@def, @pos, 6, N'CREATE OR ALTER');
        END
        EXEC sp_executesql @def;
        SET @Modules += 1;
    END
    FETCH NEXT FROM md INTO @m;
END
CLOSE md; DEALLOCATE md;

---------------------------------------------------------------------------------------------- 4. MasterTriggers from the latest CodeStore template
DECLARE @tpl nvarchar(max);
SET @sql = N'SELECT TOP 1 @tpl = CSCodeString FROM ' + QUOTENAME(@dst) + N'.CodeStore WHERE CSCategory = ''Trigger'' AND CSName = ''Default_Transactions_MasterTrigger'' ORDER BY CSVersion DESC;';
EXEC sp_executesql @sql, N'@tpl nvarchar(max) OUTPUT', @tpl = @tpl OUTPUT;
IF @tpl IS NULL BEGIN RAISERROR('No MasterTrigger template in %s.CodeStore.', 16, 1, @dst); RETURN; END

DECLARE tg CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t
    WHERE  t.schema_id = SCHEMA_ID(@dst) AND t.name NOT LIKE 'Transactions[_]%'
    AND    OBJECT_ID(QUOTENAME(@dst) + '.' + QUOTENAME('Transactions_' + t.name)) IS NOT NULL
    AND    COL_LENGTH(QUOTENAME(@dst) + '.' + QUOTENAME(t.name), t.name + 'ID') IS NOT NULL
    AND    OBJECT_ID(QUOTENAME(@dst) + '.' + QUOTENAME(t.name + '_MasterTrigger')) IS NULL
    ORDER  BY t.name;
OPEN tg; FETCH NEXT FROM tg INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', @dst), '{@TableName}', @t);
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql;
    SET @Triggers += 1;
    FETCH NEXT FROM tg INTO @t;
END
CLOSE tg; DEALLOCATE tg;

PRINT CONCAT('Cloned into ', @dst, ' from ', @src, ': ', @Tables, ' table(s), ', @Indexes, ' index(es), ', @Modules, ' module(s), ', @Triggers, ' MasterTrigger(s).');


