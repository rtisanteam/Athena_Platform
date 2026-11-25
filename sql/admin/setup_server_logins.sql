/*  Rtisan - links the application logins to a restored copy of Rtisan_Live (a new server, or after a restore).

    A backup carries the database users (AppLogin_ACE, AppLogin_CFG, AppLogin_QWS) but not the server logins they
    belong to. This script makes each user usable again:
      - the login is missing          -> it is created WITH THE SAME SID as the database user, so the next restore
                                         from the laptop links up by itself
      - the login exists, IDs differ  -> the user is re-linked to the login (ALTER USER ... WITH LOGIN)
      - the user is missing           -> it is created for the login
    then puts back the agreed set-up (same as create_AppLogin_CFG / _QWS):
      - default database Rtisan_Live; CONNECT and CREATE TABLE / VIEW / PROCEDURE / FUNCTION / TYPE / SCHEMA
        (no database roles - security is in the application's own procedures)
      - each product owns its schema(s): ACE (and premium ACE_*), CFG and CFGC, QWS; default schema CFG / QWS
      - the products kept apart: each login is denied the other products' schemas
      - the database owner is set to the server's sa login when the restored owner is unknown on this server

    Run as a SQL Server administrator on the server. Passwords are never written in this file: sqlcmd reads them from
    environment variables. They are used only when a login has to be created (an existing login keeps its password).
    No apostrophes in the passwords.

        $env:ACE_SQL_PASSWORD = '<from your password manager>'
        $env:CFG_SQL_PASSWORD = '<from your password manager>'
        $env:QWS_SQL_PASSWORD = '<from your password manager>'
        sqlcmd -S "tcp:192.168.4.3,50176" -E -C -b -i sql\admin\setup_server_logins.sql
        Remove-Item Env:ACE_SQL_PASSWORD, Env:CFG_SQL_PASSWORD, Env:QWS_SQL_PASSWORD

    Safe to run again, and should be run again after every restore of Rtisan_Live onto any server.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
USE Rtisan_Live;
GO

---------------------------------------------------------------------------------------------- 1. database owner
DECLARE @owner sysname = SUSER_SNAME((SELECT owner_sid FROM sys.databases WHERE name = DB_NAME())), @sql nvarchar(max);
IF @owner IS NULL
BEGIN
    SET @sql = N'ALTER AUTHORIZATION ON DATABASE::Rtisan_Live TO ' + QUOTENAME(SUSER_SNAME(0x01));
    EXEC sp_executesql @sql;
    PRINT CONCAT('Database owner was unknown on this server - now ', SUSER_SNAME(0x01), '.');
END
ELSE PRINT CONCAT('Database owner: ', @owner, '.');
GO

---------------------------------------------------------------------------------------------- 2. logins and users
DECLARE @Apps TABLE (LoginName sysname, DefaultSchema sysname NULL, Pwd nvarchar(256));
INSERT @Apps VALUES (N'AppLogin_ACE', NULL,   N'$(ACE_SQL_PASSWORD)'),   -- ACE's default schema is left as it is (dbo)
                    (N'AppLogin_CFG', N'CFG', N'$(CFG_SQL_PASSWORD)'),
                    (N'AppLogin_QWS', N'QWS', N'$(QWS_SQL_PASSWORD)');

DECLARE @L sysname, @D sysname, @P nvarchar(256), @UserSid varbinary(85), @LoginSid varbinary(85), @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT LoginName, DefaultSchema, Pwd FROM @Apps;
OPEN c; FETCH NEXT FROM c INTO @L, @D, @P;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @UserSid  = (SELECT sid FROM sys.database_principals WHERE name = @L AND type = 'S');
    SET @LoginSid = (SELECT sid FROM sys.server_principals   WHERE name = @L AND type = 'S');

    IF @LoginSid IS NULL
    BEGIN
        SET @sql = N'CREATE LOGIN ' + QUOTENAME(@L) + N' WITH PASSWORD = N''' + REPLACE(@P, N'''', N'''''')
                 + N''', DEFAULT_DATABASE = Rtisan_Live, CHECK_POLICY = ON, CHECK_EXPIRATION = OFF'
                 + CASE WHEN @UserSid IS NOT NULL THEN N', SID = ' + CONVERT(nvarchar(200), @UserSid, 1) ELSE N'' END;
        EXEC sp_executesql @sql;
        PRINT CONCAT('Login ', @L, ' created', CASE WHEN @UserSid IS NOT NULL THEN ' (same SID as the database user - linked)' END, '.');
    END
    ELSE IF @UserSid IS NOT NULL AND @UserSid <> @LoginSid
    BEGIN
        SET @sql = N'ALTER USER ' + QUOTENAME(@L) + N' WITH LOGIN = ' + QUOTENAME(@L);
        EXEC sp_executesql @sql;
        PRINT CONCAT('User ', @L, ' re-linked to its login (the IDs differed). Password not changed.');
    END
    ELSE PRINT CONCAT('Login ', @L, ' already linked. Password not changed.');

    IF @UserSid IS NULL
    BEGIN
        SET @sql = N'CREATE USER ' + QUOTENAME(@L) + N' FOR LOGIN ' + QUOTENAME(@L);
        EXEC sp_executesql @sql;
        PRINT CONCAT('User ', @L, ' created in Rtisan_Live.');
    END

    SET @sql = N'ALTER LOGIN ' + QUOTENAME(@L) + N' WITH DEFAULT_DATABASE = Rtisan_Live;
                 GRANT CONNECT, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION, CREATE TYPE, CREATE SCHEMA TO ' + QUOTENAME(@L) + N';'
             + CASE WHEN @D IS NOT NULL THEN N' ALTER USER ' + QUOTENAME(@L) + N' WITH DEFAULT_SCHEMA = ' + QUOTENAME(@D) + N';' ELSE N'' END;
    EXEC sp_executesql @sql;

    FETCH NEXT FROM c INTO @L, @D, @P;
END
CLOSE c; DEALLOCATE c;
GO

---------------------------------------------------------------------------------------------- 3. schema owners and keeping the products apart
-- which product each schema belongs to
DECLARE @Own TABLE (SchemaName sysname, LoginName sysname);
INSERT @Own SELECT name, CASE WHEN name = N'ACE' OR name LIKE N'ACE[_]%' THEN N'AppLogin_ACE'
                              WHEN name IN (N'CFG', N'CFGC')                THEN N'AppLogin_CFG'
                              WHEN name = N'QWS'                            THEN N'AppLogin_QWS' END
            FROM sys.schemas
            WHERE name IN (N'ACE', N'CFG', N'CFGC', N'QWS') OR name LIKE N'ACE[_]%';

DECLARE @S sysname, @L sysname, @sql nvarchar(max);
DECLARE o CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.SchemaName, s.LoginName FROM @Own s
    WHERE  USER_NAME((SELECT principal_id FROM sys.schemas WHERE name = s.SchemaName)) <> s.LoginName;
OPEN o; FETCH NEXT FROM o INTO @S, @L;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'ALTER AUTHORIZATION ON SCHEMA::' + QUOTENAME(@S) + N' TO ' + QUOTENAME(@L);
    EXEC sp_executesql @sql;
    PRINT CONCAT('Schema ', @S, ' ownership moved to ', @L, '.');
    FETCH NEXT FROM o INTO @S, @L;
END
CLOSE o; DEALLOCATE o;

-- every app login is denied every schema that belongs to another product
DECLARE d CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.SchemaName, a.LoginName
    FROM   @Own s CROSS JOIN (VALUES (N'AppLogin_ACE'), (N'AppLogin_CFG'), (N'AppLogin_QWS')) a(LoginName)
    WHERE  a.LoginName <> s.LoginName AND USER_ID(a.LoginName) IS NOT NULL;
OPEN d; FETCH NEXT FROM d INTO @S, @L;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::'
             + QUOTENAME(@S) + N' TO ' + QUOTENAME(@L);
    EXEC sp_executesql @sql;
    FETCH NEXT FROM d INTO @S, @L;
END
CLOSE d; DEALLOCATE d;
GO

---------------------------------------------------------------------------------------------- 4. show the result
SELECT UserName = u.name, DefaultSchema = u.default_schema_name,
       LoginLinked = CASE WHEN l.sid IS NULL THEN 'NO' ELSE 'yes' END,
       LoginDisabled = l.is_disabled
FROM   sys.database_principals u
LEFT   JOIN sys.server_principals l ON l.sid = u.sid
WHERE  u.name LIKE N'AppLogin[_]%'
ORDER  BY u.name;

SELECT SchemaName = name, Owner = USER_NAME(principal_id)
FROM   sys.schemas WHERE name IN (N'ACE', N'CFG', N'CFGC', N'QWS') OR name LIKE N'ACE[_]%' ORDER BY name;

SELECT Login = USER_NAME(grantee_principal_id), DeniedSchemas = STRING_AGG(SCHEMA_NAME(major_id), ', ')
FROM   (SELECT DISTINCT grantee_principal_id, major_id FROM sys.database_permissions
        WHERE class = 3 AND state = 'D' AND USER_NAME(grantee_principal_id) LIKE N'AppLogin[_]%') x
GROUP  BY grantee_principal_id;
GO
