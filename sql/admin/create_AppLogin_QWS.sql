/*  QwikWins - one-off administrator step: the QwikWins application login, its database user and the QWS schema.

    Same set-up as AppLogin_ACE (Athena-CE) and AppLogin_CFG (CFGC):
      - SQL login AppLogin_QWS (password policy on), default database Rtisan_Live
      - database user AppLogin_QWS with CONNECT and CREATE TABLE / VIEW / PROCEDURE / FUNCTION / TYPE / SCHEMA
        (no database roles - security is enforced by the application's own procedures, as in Athena-CE)
      - schema QWS owned by AppLogin_QWS, and set as its default schema
      - the products kept apart: AppLogin_QWS is denied ACE, CFG and CFGC; AppLogin_ACE and AppLogin_CFG are denied QWS
        (shared common-module schemas such as RPT will be granted when they are created)

    Run as a SQL Server administrator. The password is never written in this file: sqlcmd reads it from the
    environment variable QWS_SQL_PASSWORD (sqlcmd treats environment variables as scripting variables).

        $env:QWS_SQL_PASSWORD = '<a strong password from your password manager>'
        sqlcmd -S localhost\SQLEXPRESS -E -C -b -i admin\create_AppLogin_QWS.sql
        Remove-Item Env:QWS_SQL_PASSWORD

    On Azure SQL: create the login in master and run the rest in Rtisan_Live with an Entra / server admin sign-in.
    Safe to run again: anything that already exists is left alone (the password is not changed on a re-run).
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- 1. the login (server)
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.sql_logins WHERE name = 'AppLogin_QWS')
BEGIN
    CREATE LOGIN AppLogin_QWS WITH PASSWORD = N'$(QWS_SQL_PASSWORD)', DEFAULT_DATABASE = Rtisan_Live,
                                   CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;
    PRINT 'Login AppLogin_QWS created.';
END
ELSE PRINT 'Login AppLogin_QWS already exists - password not changed.';
GO

---------------------------------------------------------------------------------------------- 2. the user and its rights (database)
USE Rtisan_Live;
GO
IF USER_ID('AppLogin_QWS') IS NULL
BEGIN
    CREATE USER AppLogin_QWS FOR LOGIN AppLogin_QWS;
    PRINT 'User AppLogin_QWS created in Rtisan_Live.';
END
GO
GRANT CONNECT, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION, CREATE TYPE, CREATE SCHEMA TO AppLogin_QWS;
GO

---------------------------------------------------------------------------------------------- 3. the QWS schema
IF SCHEMA_ID('QWS') IS NULL
BEGIN
    EXEC (N'CREATE SCHEMA QWS AUTHORIZATION AppLogin_QWS');
    PRINT 'Schema QWS created, owned by AppLogin_QWS.';
END
ELSE IF (SELECT USER_NAME(principal_id) FROM sys.schemas WHERE name = 'QWS') <> 'AppLogin_QWS'
BEGIN
    ALTER AUTHORIZATION ON SCHEMA::QWS TO AppLogin_QWS;
    PRINT 'Schema QWS ownership moved to AppLogin_QWS.';
END
GO
ALTER USER AppLogin_QWS WITH DEFAULT_SCHEMA = QWS;
GO

---------------------------------------------------------------------------------------------- 4. keep the products apart
IF SCHEMA_ID('ACE') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::ACE TO AppLogin_QWS;
IF SCHEMA_ID('CFG') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::CFG TO AppLogin_QWS;
IF SCHEMA_ID('CFGC') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::CFGC TO AppLogin_QWS;
IF USER_ID('AppLogin_ACE') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::QWS TO AppLogin_ACE;
IF USER_ID('AppLogin_CFG') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::QWS TO AppLogin_CFG;
GO

---------------------------------------------------------------------------------------------- 5. show the result
SELECT Principal = 'AppLogin_QWS', Permission = permission_name, State = state_desc,
       OnSchema = CASE WHEN class = 3 THEN SCHEMA_NAME(major_id) ELSE '' END
FROM   sys.database_permissions
WHERE  grantee_principal_id = USER_ID('AppLogin_QWS')
ORDER  BY class, permission_name;

SELECT SchemaName = name, Owner = USER_NAME(principal_id) FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'CFGC', 'QWS');
GO
