/*  Rtisan - a Windows sign-in on the database server that can deploy changes to Rtisan_Live (sync from the laptop).

    The laptop's Windows account is not known to the server, so builds from the laptop cannot sign in. This adds a
    Windows account ON THE SERVER (e.g. RTISAN-SRV\rab) as a login, and makes it db_owner of Rtisan_Live only: it can
    run the build scripts (tables, procedures, views, data) but cannot change the server or other databases.
    The app logins are unchanged and still have no database roles; this login is for deployment, not for the portals.

    Run as a SQL Server administrator on the server (SyncLogin = the server's Windows account, as MACHINE\user):

        sqlcmd -S "tcp:192.168.4.3,50176" -E -C -b -v SyncLogin="RTISAN-SRV\rab" -i sql\admin\setup_sync_login.sql

    Then, once, on the laptop, store that account's password in Windows Credential Manager (it prompts; the password
    is never in a script):

        cmdkey /add:192.168.4.3 /user:RTISAN-SRV\rab /pass

    After that, sqlcmd -S "tcp:192.168.4.3,50176" -E -C ... from the laptop signs in as that account.
    Safe to run again. Remove later with: DROP USER [RTISAN-SRV\rab] in Rtisan_Live, then DROP LOGIN in master.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
USE master;
GO
DECLARE @L sysname = N'$(SyncLogin)', @sql nvarchar(max);
IF SUSER_ID(@L) IS NULL
BEGIN
    SET @sql = N'CREATE LOGIN ' + QUOTENAME(@L) + N' FROM WINDOWS WITH DEFAULT_DATABASE = Rtisan_Live';
    EXEC sp_executesql @sql;
    PRINT CONCAT('Windows login ', @L, ' created.');
END
ELSE PRINT CONCAT('Login ', @L, ' already exists.');
GO
USE Rtisan_Live;
GO
DECLARE @L sysname = N'$(SyncLogin)', @sql nvarchar(max);
IF USER_ID(@L) IS NULL
BEGIN
    SET @sql = N'CREATE USER ' + QUOTENAME(@L) + N' FOR LOGIN ' + QUOTENAME(@L);
    EXEC sp_executesql @sql;
    PRINT CONCAT('User ', @L, ' created in Rtisan_Live.');
END
IF IS_ROLEMEMBER(N'db_owner', @L) = 0 OR IS_ROLEMEMBER(N'db_owner', @L) IS NULL
BEGIN
    SET @sql = N'ALTER ROLE db_owner ADD MEMBER ' + QUOTENAME(@L);
    EXEC sp_executesql @sql;
    PRINT CONCAT(@L, ' added to db_owner in Rtisan_Live.');
END
SELECT Login = @L, IsDbOwner = IS_ROLEMEMBER(N'db_owner', @L);
GO
