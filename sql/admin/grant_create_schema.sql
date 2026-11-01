/*  AthenaCE - one-off administrator step per database server (local SQL Server or Azure SQL).

    Lets the application login create the schemas for premium clients itself. After this, building a premium client
    (rebuild.ps1 -Schema <S>) needs no administrator: AppLogin_ACE creates the schema with itself as owner.

        sqlcmd -S <server> -d Rtisan_Live <admin sign-in> -i admin\grant_create_schema.sql

    AppLogin_ACE already has CREATE TABLE / VIEW / PROCEDURE / FUNCTION / TYPE (granted by the original "Create User"
    script); this adds CREATE SCHEMA. Schemas it creates are owned by AppLogin_ACE (not dbo).
*/
SET NOCOUNT ON;

GRANT CREATE SCHEMA TO AppLogin_ACE;

SELECT Principal = 'AppLogin_ACE', Permission = permission_name, State = state_desc
FROM   sys.database_permissions
WHERE  grantee_principal_id = USER_ID('AppLogin_ACE') AND class = 0
ORDER  BY permission_name;
