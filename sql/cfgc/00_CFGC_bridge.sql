/*  00_CFGC_bridge.sql  (CFGC restructure, the parallel-run bridge)

    The restructured playbook engine is built in the CFGC schema while the demo carries on, untouched, in CFG. CFGC holds
    only what is being redesigned (playbooks, workbooks, then the data import and processing); everything else - sign-in,
    sessions, organisations, users, groups, keywords, security, app settings, file storage, the task queue, the Data
    Harvester - stays in CFG and is reached through SYNONYMS, so:
        - the engine's code is written once with {[SchemaName]} and installs into CFGC now and into CFG at the switch,
          unchanged (CFGC.Organisations is CFG.Organisations, CFGC.KW is CFG.KW ...)
        - the new portal (port 5242) signs in with the same accounts and sees the same organisations
    Two things are CFGC's own:
        1. CFGC.CodeStore: the new definitions reuse names (e.g. the table Playbooks); kept here so a rebuild of CFG never
           picks them up. The MasterTrigger template is copied in from CFG.
        2. CFGC.Session_Resume: runs CFG.Session_Resume, then copies the session keys (CFG.OrgID ...) to CFGC.OrgID ...,
           which the CFGC procedures and Portal_ views read.
    A name that CFGC will build itself is never made a synonym (see @Own); an object built later replaces its synonym
    (run this again: synonyms are only added for names CFGC does not have).
    At the switch: drop the synonyms and CFGC's Session_Resume, move the new tables into CFG, install the code into CFG.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
IF SCHEMA_ID('CFGC') IS NULL BEGIN RAISERROR('Create the CFGC schema first (owner AppLogin_CFG).', 16, 1); RETURN; END
GO
---------------------------------------------------------------------------------------------- 1. CFGC's own CodeStore
IF OBJECT_ID('CFGC.CodeStore') IS NOT NULL AND OBJECTPROPERTY(OBJECT_ID('CFGC.CodeStore'), 'IsTable') = 0
    DROP SYNONYM CFGC.CodeStore;
IF OBJECT_ID('CFGC.CodeStore') IS NULL
    CREATE TABLE CFGC.CodeStore (
        ID bigint IDENTITY(1, 1) NOT NULL,
        CodeStoreID varchar(20) NULL,
        OrganisationsID nvarchar(20) NOT NULL,
        StatusID nvarchar(20) NOT NULL,
        CSCategory nvarchar(50) NOT NULL,
        CSName nvarchar(80) NOT NULL,
        CSVersion real NOT NULL,
        CSDescription nvarchar(100) NULL,
        CSCodeString nvarchar(max) NULL,
        Created datetime NULL, CreatedBy varchar(20) NULL, Modified datetime NULL, ModifiedBy varchar(20) NULL,
        CONSTRAINT PK_CFGC_CodeStore PRIMARY KEY CLUSTERED (OrganisationsID, CSCategory, CSName, CSVersion)
    );
-- the MasterTrigger template the table installer uses (every version CFG has)
INSERT INTO CFGC.CodeStore (CodeStoreID, OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
SELECT c.CodeStoreID, c.OrganisationsID, c.StatusID, c.CSCategory, c.CSName, c.CSVersion, c.CSDescription, c.CSCodeString, GETDATE(), 'CFGC bridge'
FROM   CFG.CodeStore c
WHERE  c.CSCategory = 'Trigger'
AND    NOT EXISTS (SELECT 1 FROM CFGC.CodeStore x WHERE x.OrganisationsID = c.OrganisationsID AND x.CSCategory = c.CSCategory
                   AND x.CSName = c.CSName AND x.CSVersion = c.CSVersion);
GO
---------------------------------------------------------------------------------------------- 2. synonyms for what CFGC shares
-- names CFGC builds itself (now or in a later stage): never a synonym
DECLARE @Own TABLE (Pattern sysname);
INSERT @Own VALUES ('CodeStore%'), ('Session_Resume'), ('Transactions[_]%'),
    ('Notes[_]Log'), ('Notes[_]Header'), ('Screen[_]%'), ('Playbook%'), ('Workbook%'), ('Portal[_]Playbook%'), ('Portal[_]Workbook%'), ('Portal[_]Library%'), ('Portal[_]Store%'),
    ('Library[_]%'), ('Store[_]%'), ('Reports%'), ('Portal[_]Reports%'),
    -- the old (v1) engine's leftovers: not needed by the new portal
    ('Collection%'), ('Workbooks[_]%View'), ('Risk[_]Level');
DECLARE @sql nvarchar(max);
-- an alias for a name CFGC now builds itself (or should not share) is removed
SELECT @sql = STRING_AGG(CAST(CONCAT('DROP SYNONYM CFGC.', QUOTENAME(s.name), ';') AS nvarchar(max)), CHAR(10))
FROM   sys.synonyms s WHERE s.schema_id = SCHEMA_ID('CFGC') AND EXISTS (SELECT 1 FROM @Own w WHERE s.name LIKE w.Pattern);
IF @sql IS NOT NULL EXEC sp_executesql @sql;
SELECT @sql = STRING_AGG(CAST(CONCAT('CREATE SYNONYM CFGC.', QUOTENAME(o.name), ' FOR CFG.', QUOTENAME(o.name), ';') AS nvarchar(max)), CHAR(10))
FROM   sys.objects o
WHERE  o.schema_id = SCHEMA_ID('CFG') AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF') AND o.is_ms_shipped = 0
AND    NOT EXISTS (SELECT 1 FROM @Own w WHERE o.name LIKE w.Pattern)
AND    NOT EXISTS (SELECT 1 FROM sys.objects x WHERE x.schema_id = SCHEMA_ID('CFGC') AND x.name = o.name);
IF @sql IS NOT NULL EXEC sp_executesql @sql;
GO
---------------------------------------------------------------------------------------------- 3. the session, under CFGC's keys
CREATE OR ALTER PROCEDURE CFGC.Session_Resume (@inToken varchar(64) = null, @inShowAll bit = 0)
as
--[Purpose : the parallel-run bridge: the session is resumed in CFG (its result is this procedure's result), then every
--[          session key CFG set (CFG.OrgID ...) is copied to CFGC's (CFGC.OrgID ...), which CFGC's code reads.
--[          Dropped at the switch (CFG's own Session_Resume is then used).
--[1.0              23/11/26    Rab / Claude    Initial release
set nocount on
declare @rc int
exec @rc = CFG.Session_Resume @inToken = @inToken, @inShowAll = @inShowAll
declare @k sysname, @v sql_variant
declare k cursor local fast_forward for
    select k from (values ('Portal'), ('UsersID'), ('UserID'), ('OrgID'), ('OrgName'), ('Level'), ('Role'), ('Persona'), ('ShowAll'),
                          ('RealUsersID'), ('RealUserID'), ('RealRole'), ('RealOrgID')) v (k)
open k; fetch next from k into @k
while @@fetch_status = 0 BEGIN
    set @v = SESSION_CONTEXT(concat(N'CFG.', @k))
    declare @key sysname = concat(N'CFGC.', @k)
    exec sp_set_session_context @key, @v
    fetch next from k into @k
END
close k; deallocate k
return @rc
GO
---------------------------------------------------------------------------------------------- what CFGC holds
SELECT Kind = CASE o.type WHEN 'SN' THEN 'Synonym (shared from CFG)' ELSE o.type_desc END, Objects = COUNT(*)
FROM   sys.objects o WHERE o.schema_id = SCHEMA_ID('CFGC') AND o.parent_object_id = 0
GROUP  BY CASE o.type WHEN 'SN' THEN 'Synonym (shared from CFG)' ELSE o.type_desc END;
GO
