/*  73_simple_view.sql  (Athena-CE, CFGC and QwikWins, 4 Dec 2026)

    The simple view (Rab, 4 Dec 2026): User_Preference, Portal_Me and Portal_My_Actions (sql/cfgc/code/55-57, installed
    with install-code.ps1 AFTER this script). This script: the view chosen is kept on the user record (Rab: "save their
    preference in one place"): uViewMode at the END of Users and of its archive Transactions_Users, so the audit trigger's
    select * still lines up; the views on Users refreshed; and the portal's permission (anyone sets their own view).
    Safe to run again.
*/
SET NOCOUNT ON;
DECLARE @s sysname, @sql nvarchar(max), @v nvarchar(400);
-- the column, on the user record and its archive
DECLARE uc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Users') IS NOT NULL;
OPEN uc; FETCH uc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF COL_LENGTH(@s + '.Users', 'uViewMode') IS NULL BEGIN SET @sql = N'ALTER TABLE ' + @s + N'.Users ADD uViewMode varchar(10) NULL'; EXEC (@sql); END
    IF OBJECT_ID(@s + '.Transactions_Users') IS NOT NULL AND COL_LENGTH(@s + '.Transactions_Users', 'uViewMode') IS NULL
    BEGIN SET @sql = N'ALTER TABLE ' + @s + N'.Transactions_Users ADD uViewMode varchar(10) NULL'; EXEC (@sql); END
    FETCH uc INTO @s;
END
CLOSE uc; DEALLOCATE uc;
-- the views built on Users (a view with u.* keeps its old column list until refreshed)
DECLARE rv CURSOR LOCAL FAST_FORWARD FOR
    SELECT DISTINCT QUOTENAME(OBJECT_SCHEMA_NAME(d.referencing_id)) + '.' + QUOTENAME(OBJECT_NAME(d.referencing_id))
    FROM sys.sql_expression_dependencies d JOIN sys.views v ON v.object_id = d.referencing_id
    WHERE d.referenced_entity_name = 'Users' AND d.referenced_schema_name IN ('ACE', 'CFG', 'QWS');
OPEN rv; FETCH rv INTO @v;
WHILE @@FETCH_STATUS = 0 BEGIN BEGIN TRY EXEC sp_refreshview @v; END TRY BEGIN CATCH PRINT CONCAT('Could not refresh ', @v, ': ', ERROR_MESSAGE()); END CATCH; FETCH rv INTO @v; END
CLOSE rv; DEALLOCATE rv;
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND OBJECT_ID(name + '.Security_Permissions') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = REPLACE(N'
MERGE #S#.Security_Permissions AS t
USING (VALUES (''User_Preference'', ''SET'', ''Any'', ''A person sets their own portal settings (the simple or detailed view)'')) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '''') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = ''System''
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), ''System'');', '#S#', @s);
    EXEC (@sql);
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
SELECT ProcName, Command, Requirement FROM ACE.Security_Permissions WHERE ProcName = 'User_Preference';
