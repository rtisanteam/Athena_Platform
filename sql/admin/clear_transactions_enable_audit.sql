/*  Clear every Transactions_ (audit archive) table in a schema and switch auditing on.
    Used once, when moving from development (auditing off) to production. The deleted audit rows cannot be recovered.

        sqlcmd -S <server> -d Rtisan_Live -U AppLogin_ACE -v Schema=ACE Confirm=ACE -i admin\clear_transactions_enable_audit.sql

    Confirm must repeat the schema name. Run it per schema (premium clients have their own Transactions_ tables).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Schema sysname = N'$(Schema)', @Confirm sysname = N'$(Confirm)';
IF @Confirm <> @Schema BEGIN RAISERROR('Confirm must repeat the schema name - nothing was cleared.', 16, 1); RETURN; END
IF SCHEMA_ID(@Schema) IS NULL BEGIN RAISERROR('Schema %s not found.', 16, 1, @Schema); RETURN; END

DECLARE @t sysname, @sql nvarchar(400), @Tables int = 0, @Rows bigint = 0;
BEGIN TRAN;
DECLARE tc CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.tables WHERE schema_id = SCHEMA_ID(@Schema) AND name LIKE 'Transactions[_]%' ORDER BY name;
OPEN tc; FETCH NEXT FROM tc INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @Rows += (SELECT SUM(p.rows) FROM sys.partitions p WHERE p.object_id = OBJECT_ID(QUOTENAME(@Schema) + '.' + QUOTENAME(@t)) AND p.index_id IN (0, 1));
    SET @sql = N'TRUNCATE TABLE ' + QUOTENAME(@Schema) + N'.' + QUOTENAME(@t);
    EXEC sp_executesql @sql;
    SET @Tables += 1;
    FETCH NEXT FROM tc INTO @t;
END
CLOSE tc; DEALLOCATE tc;

SET @sql = N'UPDATE ' + QUOTENAME(@Schema) + N'.Keywords SET kSelectedValue = 1
             WHERE OrganisationsID = ' + QUOTENAME(@Schema) + N'.GETOrganisationID(''GETID'', ''/System'')
             AND kCategoryName = ''Audit'' AND kName = ''All'';
             SELECT @n = @@ROWCOUNT;';
DECLARE @n int;
EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
IF @n <> 1 BEGIN ROLLBACK; RAISERROR('Keyword Audit / All not found in %s - nothing was cleared.', 16, 1, @Schema); RETURN; END
COMMIT;

PRINT CONCAT('Cleared ', @Tables, ' Transactions_ table(s) (', @Rows, ' row(s)) in ', @Schema, '. Auditing is ON (Audit / All = 1).');
