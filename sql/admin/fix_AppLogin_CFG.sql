/*  CFGC - brings an existing AppLogin_CFG in line with create_AppLogin_CFG.sql (3 Nov 2026 check).
    No password involved. Safe to run again. Run as a SQL Server administrator:

        sqlcmd -S localhost\SQLEXPRESS -E -C -b -i admin\fix_AppLogin_CFG.sql
*/
SET NOCOUNT ON;
GO
USE master;
GO
ALTER LOGIN AppLogin_CFG WITH DEFAULT_DATABASE = Rtisan_Live;
GO
USE Rtisan_Live;
GO
ALTER USER AppLogin_CFG WITH DEFAULT_SCHEMA = CFG;
GRANT CREATE SCHEMA TO AppLogin_CFG;     -- same as AppLogin_ACE; needed only if CFGC ever adds a second schema
GO
-- keep the products apart
DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::ACE TO AppLogin_CFG;
DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::CFG TO AppLogin_ACE;
GO
SELECT Principal = USER_NAME(grantee_principal_id), Permission = permission_name, State = state_desc,
       OnSchema = CASE WHEN class = 3 THEN SCHEMA_NAME(major_id) ELSE '' END
FROM   sys.database_permissions
WHERE  grantee_principal_id IN (USER_ID('AppLogin_CFG'), USER_ID('AppLogin_ACE'))
ORDER  BY 1, class, permission_name;
SELECT name, default_schema_name FROM sys.database_principals WHERE name = 'AppLogin_CFG';
GO
