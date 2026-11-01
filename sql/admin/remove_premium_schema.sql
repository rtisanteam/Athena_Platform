/*  AthenaCE - remove a premium client's schema completely. PERMANENT: everything in the schema is deleted.

        sqlcmd -S <server> -d Rtisan_Live -U AppLogin_ACE -v Schema=ACE_RVER Confirm=ACE_RVER -i admin\remove_premium_schema.sql

    Confirm must repeat the schema name. The ACE schema can never be removed with this script.
    Drops every view, procedure, function and table (with its triggers and constraints) in the schema, then the schema,
    then the schema's directory entries in ACE.Organisations, so its company code no longer routes anywhere.
    Runs as AppLogin_ACE when it owns the schema (schemas created by rebuild.ps1 are).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @s sysname = N'$(Schema)', @confirm sysname = N'$(Confirm)', @sql nvarchar(max), @n int = 0, @dir int;
IF @s IN (N'ACE', N'dbo', N'sys', N'INFORMATION_SCHEMA', N'guest') BEGIN RAISERROR('Schema %s cannot be removed with this script.', 16, 1, @s); RETURN; END
IF @confirm <> @s BEGIN RAISERROR('Confirm must repeat the schema name (%s).', 16, 1, @s); RETURN; END

IF SCHEMA_ID(@s) IS NOT NULL BEGIN
    -- views, procedures, functions first (they may reference the tables), then tables (triggers and constraints go with them)
    DECLARE o CURSOR LOCAL FAST_FORWARD FOR
        SELECT CASE type WHEN 'V' THEN 'VIEW' WHEN 'P' THEN 'PROCEDURE' WHEN 'U' THEN 'TABLE' ELSE 'FUNCTION' END
               + ' ' + QUOTENAME(@s) + '.' + QUOTENAME(name)
        FROM   sys.objects
        WHERE  schema_id = SCHEMA_ID(@s) AND type IN ('V', 'P', 'FN', 'IF', 'TF', 'U')
        ORDER  BY CASE type WHEN 'V' THEN 1 WHEN 'P' THEN 2 WHEN 'U' THEN 4 ELSE 3 END, name;
    OPEN o; FETCH NEXT FROM o INTO @sql;
    WHILE @@FETCH_STATUS = 0 BEGIN
        SET @sql = N'DROP ' + @sql + N';';
        EXEC sp_executesql @sql;
        SET @n += 1;
        FETCH NEXT FROM o INTO @sql;
    END
    CLOSE o; DEALLOCATE o;

    IF EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(@s) AND parent_object_id = 0) BEGIN
        RAISERROR('Objects remain in schema %s - not dropping the schema.', 16, 1, @s); RETURN;
    END
    SET @sql = N'DROP SCHEMA ' + QUOTENAME(@s) + N';';
    EXEC sp_executesql @sql;
END

DELETE ACE.Organisations WHERE oSchemaName = @s;
SET @dir = @@ROWCOUNT;

PRINT CONCAT('Removed schema ', @s, ': ', @n, ' object(s) dropped; ', @dir, ' directory entr', CASE WHEN @dir = 1 THEN 'y' ELSE 'ies' END, ' removed from ACE.');
SELECT SchemaStillExists = CASE WHEN SCHEMA_ID(@s) IS NULL THEN 0 ELSE 1 END,
       DirectoryEntries  = (SELECT COUNT(*) FROM ACE.Organisations WHERE oSchemaName = @s);
