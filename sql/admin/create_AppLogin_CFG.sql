/*  CFGC - one-off administrator step: the CFGC application login, its database user and the CFG schema.

    Same set-up as AppLogin_ACE (Athena-CE), so CFGC works the same way:
      - SQL login AppLogin_CFG (password policy on), default database Rtisan_Live
      - database user AppLogin_CFG with CONNECT and CREATE TABLE / VIEW / PROCEDURE / FUNCTION / TYPE / SCHEMA
        (no database roles - security is enforced by the application's own procedures, as in Athena-CE)
      - schema CFG owned by AppLogin_CFG, and set as its default schema
      - the two products kept apart: AppLogin_CFG is denied the ACE schema and AppLogin_ACE is denied the CFG schema
        (shared common-module schemas such as RPT will be granted to both when they are created)

    Run as a SQL Server administrator. The password is never written in this file: sqlcmd reads it from the
    environment variable CFG_SQL_PASSWORD (sqlcmd treats environment variables as scripting variables).

        $env:CFG_SQL_PASSWORD = '<a strong password from your password manager>'
        sqlcmd -S localhost\SQLEXPRESS -E -C -b -i admin\create_AppLogin_CFG.sql
        Remove-Item Env:CFG_SQL_PASSWORD

    On Azure SQL: create the login in master and run the rest in Rtisan_Live with an Entra / server admin sign-in.
    Safe to run again: anything that already exists is left alone (the password is not changed on a re-run).
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- 1. the login (server)
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.sql_logins WHERE name = 'AppLogin_CFG')
BEGIN
    CREATE LOGIN AppLogin_CFG WITH PASSWORD = N'$(CFG_SQL_PASSWORD)', DEFAULT_DATABASE = Rtisan_Live,
                                   CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;
    PRINT 'Login AppLogin_CFG created.';
END
ELSE PRINT 'Login AppLogin_CFG already exists - password not changed.';
GO

---------------------------------------------------------------------------------------------- 2. the user and its rights (database)
USE Rtisan_Live;
GO
IF USER_ID('AppLogin_CFG') IS NULL
BEGIN
    CREATE USER AppLogin_CFG FOR LOGIN AppLogin_CFG;
    PRINT 'User AppLogin_CFG created in Rtisan_Live.';
END
GO
GRANT CONNECT, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION, CREATE TYPE, CREATE SCHEMA TO AppLogin_CFG;
GO

---------------------------------------------------------------------------------------------- 3. the CFG schema
IF SCHEMA_ID('CFG') IS NULL
BEGIN
    EXEC (N'CREATE SCHEMA CFG AUTHORIZATION AppLogin_CFG');
    PRINT 'Schema CFG created, owned by AppLogin_CFG.';
END
ELSE IF (SELECT USER_NAME(principal_id) FROM sys.schemas WHERE name = 'CFG') <> 'AppLogin_CFG'
BEGIN
    ALTER AUTHORIZATION ON SCHEMA::CFG TO AppLogin_CFG;
    PRINT 'Schema CFG ownership moved to AppLogin_CFG.';
END
GO
ALTER USER AppLogin_CFG WITH DEFAULT_SCHEMA = CFG;
GO

---------------------------------------------------------------------------------------------- 4. keep the products apart
IF SCHEMA_ID('ACE') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::ACE TO AppLogin_CFG;
IF USER_ID('AppLogin_ACE') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::CFG TO AppLogin_ACE;
GO

---------------------------------------------------------------------------------------------- 5. show the result
SELECT Principal = 'AppLogin_CFG', Permission = permission_name, State = state_desc,
       OnSchema = CASE WHEN class = 3 THEN SCHEMA_NAME(major_id) ELSE '' END
FROM   sys.database_permissions
WHERE  grantee_principal_id = USER_ID('AppLogin_CFG')
ORDER  BY class, permission_name;

SELECT SchemaName = name, Owner = USER_NAME(principal_id) FROM sys.schemas WHERE name IN ('ACE', 'CFG');
GO
