/*  00_QWS_base.sql  (QwikWins foundation - the base the identity scripts build on)

    QWS is built like CFGC: its own identity (organisations, users, sign-in) in its own schema, plus the restructured
    playbook engine (sql\cfgc\build_cfgc.ps1 -Schema QWS). This script gives QWS the few things 01-03 expect to find,
    copied from CFG (the cleanest identity), with every CFG reference rewritten to QWS:
      1. tables (structure only): Organisations, Keywords, CodeStore and their Transactions_ archives
      2. seed rows: the System organisation, the System keywords the identity and engine reuse (RecordState, OrgType,
         Audit, RiskLevel, ResponseStatus, Impact), and the CodeStore templates (the MasterTrigger template)
      3. base modules: GETUniqueID, GETOrganisationID, GETKeywordID, KW, KWName, the Session_ checks, AuditEnabled,
         CodeStore_Manage
      4. a MasterTrigger for each table with a Transactions_ partner
    Run once before 01, as a Windows administrator sign-in (build_qws.ps1 does it). Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @src sysname = N'CFG', @dst sysname = N'QWS';
IF SCHEMA_ID(@dst) IS NULL BEGIN RAISERROR('Schema QWS does not exist - run admin\create_AppLogin_QWS.sql first.', 16, 1); RETURN; END

DECLARE @t sysname, @obj int, @sql nvarchar(max), @cols nvarchar(max), @pk nvarchar(max), @chk nvarchar(max),
        @Tables int = 0, @Modules int = 0, @Triggers int = 0, @def nvarchar(max), @pos int;

---------------------------------------------------------------------------------------------- 1. tables
DECLARE tb CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.tables WHERE schema_id = SCHEMA_ID(@src)
    AND name IN ('Organisations', 'Keywords', 'CodeStore', 'Transactions_Organisations', 'Transactions_Keywords', 'Transactions_CodeStore')
    ORDER BY name;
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
                      + CASE WHEN c.collation_name IS NOT NULL AND c.collation_name <> CAST(DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS sysname)
                             THEN ' COLLATE ' + c.collation_name ELSE '' END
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
                     + STRING_AGG(QUOTENAME(col.name), ', ') WITHIN GROUP (ORDER BY ixc.key_ordinal) + ')'
        FROM   sys.key_constraints kc
        JOIN   sys.indexes i ON i.object_id = kc.parent_object_id AND i.index_id = kc.unique_index_id
        JOIN   sys.index_columns ixc ON ixc.object_id = i.object_id AND ixc.index_id = i.index_id AND ixc.is_included_column = 0
        JOIN   sys.columns col ON col.object_id = ixc.object_id AND col.column_id = ixc.column_id
        WHERE  kc.parent_object_id = @obj AND kc.type = 'PK'
        GROUP  BY kc.name, i.type_desc;

        -- check constraints are left to the scripts that own them (03 adds the company-code check)
        SET @sql = N'CREATE TABLE ' + QUOTENAME(@dst) + N'.' + QUOTENAME(@t) + N' (' + CHAR(13) + CHAR(10) + @cols + ISNULL(@pk, N'') + CHAR(13) + CHAR(10) + N');';
        EXEC sp_executesql @sql;
        SET @Tables += 1;
    END
    FETCH NEXT FROM tb INTO @t;
END
CLOSE tb; DEALLOCATE tb;

---------------------------------------------------------------------------------------------- 2. seed rows
DECLARE @seed TABLE (TableName sysname, KeyColumn sysname, Filter nvarchar(600));
INSERT @seed VALUES
    ('Organisations', 'OrganisationsID', N'oName = ''System'''),
    ('Keywords',      'KeywordsID',      N'OrganisationsID = (SELECT OrganisationsID FROM CFG.Organisations WHERE oName = ''System'')
                                           AND kCategoryName IN (''RecordState'', ''OrgType'', ''Audit'', ''RiskLevel'', ''ResponseStatus'', ''Impact'')'),
    ('CodeStore',     'CodeStoreID',     N'CSCategory = ''Trigger''');
DECLARE @key sysname, @flt nvarchar(600), @collist nvarchar(max), @n int;
DECLARE sd CURSOR LOCAL FAST_FORWARD FOR SELECT TableName, KeyColumn, Filter FROM @seed;
OPEN sd; FETCH NEXT FROM sd INTO @t, @key, @flt;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @collist = STRING_AGG(QUOTENAME(name), ', ') WITHIN GROUP (ORDER BY column_id)
    FROM   sys.columns WHERE object_id = OBJECT_ID(QUOTENAME(@src) + '.' + QUOTENAME(@t)) AND is_identity = 0 AND is_computed = 0;
    SET @sql = N'INSERT INTO QWS.' + QUOTENAME(@t) + N' (' + @collist + N') SELECT ' + @collist
             + N' FROM CFG.' + QUOTENAME(@t) + N' s WHERE ' + @flt
             + N' AND NOT EXISTS (SELECT 1 FROM QWS.' + QUOTENAME(@t) + N' d WHERE d.' + QUOTENAME(@key) + N' = s.' + QUOTENAME(@key) + N');'
             + N' SET @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    PRINT CONCAT('Seeded ', @t, ': ', @n, ' row(s)');
    FETCH NEXT FROM sd INTO @t, @key, @flt;
END
CLOSE sd; DEALLOCATE sd;
UPDATE QWS.Organisations SET oSchemaName = 'QWS', oLoginCode = 'QWSSYS' WHERE oName = 'System';

---------------------------------------------------------------------------------------------- 3. base modules
DECLARE @m sysname;
DECLARE md CURSOR LOCAL FAST_FORWARD FOR
    SELECT o.name FROM sys.objects o
    WHERE  o.schema_id = SCHEMA_ID(@src)
    AND    o.name IN ('GETUniqueID', 'GETOrganisationID', 'GETKeywordID', 'KW', 'KWName', 'Session_IsPortal', 'Session_UsersID',
                      'Session_UserID', 'Session_OrgOf', 'Session_Check', 'AuditEnabled', 'CodeStore_Manage')
    ORDER  BY CASE o.name WHEN 'GETUniqueID' THEN 1 WHEN 'GETOrganisationID' THEN 2 WHEN 'GETKeywordID' THEN 3 WHEN 'KW' THEN 4
                          WHEN 'KWName' THEN 5 WHEN 'Session_IsPortal' THEN 6 WHEN 'Session_UsersID' THEN 7 WHEN 'Session_UserID' THEN 8
                          WHEN 'Session_OrgOf' THEN 9 WHEN 'Session_Check' THEN 10 WHEN 'AuditEnabled' THEN 11 ELSE 12 END;
OPEN md; FETCH NEXT FROM md INTO @m;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF OBJECT_ID('QWS.' + QUOTENAME(@m)) IS NULL BEGIN
        -- every CFG reference becomes QWS, session keys included (N'QWS.OrgID'), as the engine expects
        SET @def = REPLACE(OBJECT_DEFINITION(OBJECT_ID('CFG.' + QUOTENAME(@m))), N'CFG.', N'QWS.');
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

---------------------------------------------------------------------------------------------- 4. MasterTriggers
DECLARE @tpl nvarchar(max) = (SELECT TOP 1 CSCodeString FROM QWS.CodeStore
                              WHERE CSCategory = 'Trigger' AND CSName = 'Default_Transactions_MasterTrigger' ORDER BY CSVersion DESC);
IF @tpl IS NULL BEGIN RAISERROR('No MasterTrigger template in QWS.CodeStore.', 16, 1); RETURN; END
DECLARE tg CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name FROM sys.tables t
    WHERE  t.schema_id = SCHEMA_ID('QWS') AND t.name NOT LIKE 'Transactions[_]%'
    AND    OBJECT_ID('QWS.' + QUOTENAME('Transactions_' + t.name)) IS NOT NULL
    AND    COL_LENGTH('QWS.' + QUOTENAME(t.name), t.name + 'ID') IS NOT NULL
    AND    OBJECT_ID('QWS.' + QUOTENAME(t.name + '_MasterTrigger')) IS NULL;
OPEN tg; FETCH NEXT FROM tg INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(REPLACE(REPLACE(@tpl, '`', ''''), '{[SchemaName]}', 'QWS'), '{@TableName}', @t);
    IF @sql NOT LIKE '%CREATE OR ALTER TRIGGER%' SET @sql = REPLACE(@sql, 'CREATE TRIGGER', 'CREATE OR ALTER TRIGGER');
    EXEC sp_executesql @sql;
    SET @Triggers += 1;
    FETCH NEXT FROM tg INTO @t;
END
CLOSE tg; DEALLOCATE tg;

PRINT CONCAT('QWS base: ', @Tables, ' table(s), ', @Modules, ' module(s), ', @Triggers, ' MasterTrigger(s).');
