/*  24_CFG_app_settings.sql  (CFGC 6.11.13.001 - app configuration, managed by CFGC Administration)

    App-wide settings, grouped by area (file storage, email, payments ...), managed only by Portal Admins working in
    CFGC Administration, the app's configuration and management organisation.
        CFG.App_Settings                one row per setting; table definition kept in CodeStore (category Table), installed
                                        by CodeStore_InstallTable, with Notes + Notes_History and a Transactions_ archive
        CFG.App_Settings_Manage         SET a value (checked against its type) | SETSECRET | CLEARSECRET | ADD a setting
        CFG.Portal_App_Settings         the settings, for that organisation's Portal Admins only; secrets are never shown,
                                        only whether one is set, when and by whom
    Secrets (passwords, client secrets) arrive already encrypted by the portal (ASP.NET Data Protection, keys kept in
    %USERPROFILE%\CFGC\keys and protected with Windows DPAPI), so the database never holds them in plain text, and they
    are never written in a script. Seeds the SharePoint file storage area. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. the table (definition in CodeStore)
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Code nvarchar(max) = N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Area] varchar(100) NOT NULL,                       -- e.g. File storage (SharePoint)
    [SettingKey] varchar(100) NOT NULL,                 -- e.g. SharePoint.SiteUrl (unique)
    [Label] varchar(200) NOT NULL,
    [Description] nvarchar(1000) NULL,
    [ValueType] varchar(20) NOT NULL DEFAULT (`Text`),  -- Text | Url | Email | Number | Date | YesNo | Choice | Secret | ReadOnly
    [Choices] varchar(1000) NULL,                       -- Choice: the allowed values, separated by |
    [Value] nvarchar(2000) NULL,
    [SecretValue] varbinary(max) NULL,                  -- Secret: encrypted by the portal; never shown
    [SecretSet] datetime NULL,
    [SecretSetBy] varchar(60) NULL,
    [SortOrder] int NOT NULL DEFAULT (0),
{@AuditColumns}
);';
IF EXISTS (SELECT 1 FROM CFG.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = 'App_Settings' AND CSVersion = 1.0)
    UPDATE CFG.CodeStore SET CSCodeString = @Code, Modified = GETDATE(), ModifiedBy = 'Setup'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = 'App_Settings' AND CSVersion = 1.0 AND CSCodeString <> @Code;
ELSE
    INSERT INTO CFG.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', 'App_Settings', 1.0, 'App-wide settings by area, managed by CFGC Administration', @Code, GETDATE(), 'Setup');
EXEC CFG.CodeStore_InstallTable 'App_Settings';
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_App_Settings_Key')
    CREATE UNIQUE INDEX UX_App_Settings_Key ON CFG.App_Settings (SettingKey);
GO

---------------------------------------------------------------------------------------------- 2. the procedure
CREATE OR ALTER PROCEDURE CFG.App_Settings_Manage (
        @inCmd          varchar(20),                -- SET | SETSECRET | CLEARSECRET | ADD
        @inKey          varchar(100),
        @inValue        nvarchar(2000)  = null,     -- SET / ADD
        @inSecret       varbinary(max)  = null,     -- SETSECRET: already encrypted by the portal
        @inArea         varchar(100)    = null,     -- ADD
        @inLabel        varchar(200)    = null,     -- ADD
        @inValueType    varchar(20)     = null,     -- ADD
        @inChoices      varchar(1000)   = null,     -- ADD
        @inDescription  nvarchar(1000)  = null,     -- ADD
        @inBy           varchar(60)     = 'System'
)
as
--[Purpose : app settings, for Portal Admins working in CFGC Administration
--[1.0              13/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Admin nvarchar(20) = CFG.AdminOrgID(), @Type varchar(20), @Choices varchar(1000), @Now datetime = getdate()
declare @SecError varchar(400) = CFG.Session_Check('App_Settings_Manage', @inCmd, @Admin, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
-- Session_Check lets a Portal Admin through from any organisation: app settings are changed only from CFGC Administration
if CFG.Session_IsPortal() = 1 and isnull(cast(SESSION_CONTEXT(N'CFG.OrgID') as nvarchar(20)), '') <> isnull(@Admin, '-') BEGIN
    raiserror('App settings are managed from CFGC Administration: switch to it first.', 16, 1); return 1;
END
if CFG.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'CFG.UserID') as varchar(60)), @inBy)
if @inCmd not in ('SET', 'SETSECRET', 'CLEARSECRET', 'ADD') BEGIN raiserror('Unknown command %s - use SET, SETSECRET, CLEARSECRET or ADD.', 16, 1, @inCmd); return 1; END

if @inCmd = 'ADD' BEGIN
    if exists (select 1 from CFG.App_Settings where SettingKey = @inKey) BEGIN raiserror('Setting %s already exists.', 16, 1, @inKey); return 1; END
    if isnull(@inValueType, 'Text') not in ('Text', 'Url', 'Email', 'Number', 'Date', 'YesNo', 'Choice', 'Secret', 'ReadOnly') BEGIN raiserror('Unknown value type.', 16, 1); return 1; END
    insert into CFG.App_Settings (StatusID, OrganisationsID, Area, SettingKey, Label, Description, ValueType, Choices, Value, SortOrder, Created, CreatedBy)
    values (CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Admin, @inArea, @inKey, isnull(@inLabel, @inKey), @inDescription,
            isnull(@inValueType, 'Text'), @inChoices, case when @inValueType = 'Secret' then null else @inValue end,
            isnull((select max(SortOrder) + 10 from CFG.App_Settings where Area = @inArea), 10), @Now, @inBy)
    select * from CFG.Portal_App_Settings where SettingKey = @inKey
    return 0
END

select @Type = ValueType, @Choices = Choices from CFG.App_Settings where SettingKey = @inKey
if @Type is null BEGIN raiserror('Setting %s not found.', 16, 1, @inKey); return 1; END

if @inCmd = 'SET' BEGIN
    if @Type = 'Secret' BEGIN raiserror('%s is a secret: set it with SETSECRET.', 16, 1, @inKey); return 1; END
    set @inValue = nullif(trim(@inValue), '')
    if @inValue is not null BEGIN
        if @Type = 'Url' and @inValue not like 'https://%' BEGIN raiserror('Give a web address starting https://.', 16, 1); return 1; END
        if @Type = 'Email' and (@inValue not like '%_@_%._%' or @inValue like '% %') BEGIN raiserror('"%s" is not a valid email address.', 16, 1, @inValue); return 1; END
        if @Type = 'Number' and try_cast(@inValue as decimal(18,4)) is null BEGIN raiserror('Give a number.', 16, 1); return 1; END
        if @Type = 'Date' BEGIN
            if try_cast(@inValue as date) is null BEGIN raiserror('Give a date (yyyy-mm-dd).', 16, 1); return 1; END
            set @inValue = convert(varchar(10), try_cast(@inValue as date), 23)
        END
        if @Type = 'ReadOnly' and cast(SESSION_CONTEXT(N'CFG.Portal') as int) = 1 BEGIN raiserror('%s is filled in by the app.', 16, 1, @inKey); return 1; END
        if @Type = 'YesNo' and @inValue not in ('Yes', 'No') BEGIN raiserror('Give Yes or No.', 16, 1); return 1; END
        if @Type = 'Choice' and @inValue not in (select trim(value) from string_split(@Choices, '|')) BEGIN raiserror('Choose one of: %s.', 16, 1, @Choices); return 1; END
    END
    update CFG.App_Settings set Value = @inValue, Modified = @Now, ModifiedBy = @inBy
    where  SettingKey = @inKey and isnull(Value, '') <> isnull(@inValue, '')
END
if @inCmd = 'SETSECRET' BEGIN
    if @Type <> 'Secret' BEGIN raiserror('%s is not a secret.', 16, 1, @inKey); return 1; END
    if @inSecret is null or datalength(@inSecret) < 16 BEGIN raiserror('No (encrypted) secret was given.', 16, 1); return 1; END
    update CFG.App_Settings set SecretValue = @inSecret, SecretSet = @Now, SecretSetBy = @inBy, Modified = @Now, ModifiedBy = @inBy where SettingKey = @inKey
END
if @inCmd = 'CLEARSECRET'
    update CFG.App_Settings set SecretValue = null, SecretSet = null, SecretSetBy = null, Modified = @Now, ModifiedBy = @inBy where SettingKey = @inKey

select * from CFG.Portal_App_Settings where SettingKey = @inKey
return 0
GO

---------------------------------------------------------------------------------------------- 3. the views
CREATE OR ALTER VIEW CFG.Portal_App_Settings AS
--[1.0  13/11/26  Rab / Claude  for Portal Admins working in CFGC Administration; secrets never leave the table
SELECT s.App_SettingsID, s.Area, s.SettingKey, s.Label, s.Description, s.ValueType, s.Choices,
       Value = CASE WHEN s.ValueType = 'Secret' THEN NULL ELSE s.Value END,
       HasSecret = CAST(CASE WHEN s.SecretValue IS NOT NULL THEN 1 ELSE 0 END AS bit), s.SecretSet, s.SecretSetBy,
       s.SortOrder, s.Modified, s.ModifiedBy, s.Notes, s.Notes_History
FROM   CFG.App_Settings s
WHERE  CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20)) = CFG.AdminOrgID()
AND    CAST(SESSION_CONTEXT(N'CFG.RealRole') AS varchar(50)) = 'PortalAdmin'
AND    ISNULL(CAST(SESSION_CONTEXT(N'CFG.Persona') AS int), 0) = 0;
GO

DELETE CFG.Security_Permissions WHERE ProcName = 'App_Settings_Manage' OR (ProcName = 'Notes_Save' AND Command = 'App_Settings');
INSERT INTO CFG.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('App_Settings_Manage', '*', 'PortalAdmin', 'App settings: CFGC Administration only (the target organisation is checked)', GETDATE(), 'System'),
       ('Notes_Save', 'App_Settings', 'PortalAdmin', 'Notes on an app setting', GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- 4. the first area: SharePoint file storage
DECLARE @S TABLE (Ord int, KeyName varchar(100), Label varchar(200), VType varchar(20), Choices varchar(1000), Val nvarchar(2000), Descr nvarchar(1000));
INSERT @S VALUES
(10,  'SharePoint.Enabled',    'Use SharePoint for CFGC files', 'YesNo', NULL, 'No',
      'When Yes, uploaded files (client data, evidence, documents) are kept in the SharePoint folder below instead of on this server.'),
(20,  'SharePoint.ShareLink',  'Shared folder (as shared)', 'Url', NULL,
      'https://gortisan.sharepoint.com/sites/RtisanApplicationHub/Rtisan_App_Hub/Forms/AllItems.aspx?id=%2Fsites%2FRtisanApplicationHub%2FRtisan%5FApp%5FHub%2FCFGC%5FApp&viewid=61432760%2Dd069%2D402f%2Da7be%2Ddb30e318afa4',
      'The link to the folder, as shared from SharePoint. The three settings below are taken from it.'),
(30,  'SharePoint.SiteUrl',    'Site', 'Url', NULL, 'https://gortisan.sharepoint.com/sites/RtisanApplicationHub', 'The SharePoint site.'),
(40,  'SharePoint.Library',    'Document library', 'Text', NULL, 'Rtisan_App_Hub', 'The document library on the site.'),
(50,  'SharePoint.Folder',     'Folder', 'Text', NULL, 'CFGC_App', 'The folder in the library where CFGC keeps its files (sub-folders per client are made inside it).'),
(60,  'SharePoint.AuthMode',   'Sign in as', 'Choice', 'User account|App registration', 'User account',
      'User account: the account and password below (temporary). App registration (recommended for the service account): an Entra ID app with access to this site only, using the tenant, client ID and client secret below. Microsoft is retiring password sign-in for SharePoint apps, so plan to move to an app registration.'),
(70,  'SharePoint.Account',    'Account', 'Email', NULL, 'rab@rtisan.co.uk', 'The account CFGC signs in to SharePoint with. Replace with the service account when it is ready.'),
(80,  'SharePoint.Password',   'Password', 'Secret', NULL, NULL, 'The account''s password. Encrypted before it is saved; it cannot be read back.'),
(90,  'SharePoint.TenantId',   'Tenant ID (app registration)', 'Text', NULL, NULL, 'Entra ID tenant (directory) ID, for an app registration.'),
(100, 'SharePoint.ClientId',   'Client ID (app registration)', 'Text', NULL, NULL, 'The app registration''s application (client) ID.'),
(110, 'SharePoint.ClientSecret','Client secret (app registration)', 'Secret', NULL, NULL, 'The app registration''s client secret. Encrypted before it is saved; it cannot be read back.'),
(120, 'SharePoint.ClientSecretExpires', 'Client secret expires on', 'Date', NULL, NULL, 'When the client secret stops working (Entra ID shows it under Certificates & secrets), so it can be renewed in time.'),
(130, 'SharePoint.CertificateThumbprint', 'Certificate thumbprint (instead of a secret)', 'Text', NULL, NULL, 'For an app registration that signs in with a certificate rather than a client secret: the thumbprint of the certificate installed on this server.'),
(140, 'SharePoint.Permissions', 'Permission granted', 'Choice', 'Sites.Selected|Sites.ReadWrite.All', 'Sites.Selected', 'The Microsoft Graph permission the app registration has. Sites.Selected (recommended) limits it to the sites it is given; an admin grants it write access to this site.'),
(150, 'SharePoint.SiteId', 'Site ID (Graph)', 'ReadOnly', NULL, NULL, 'Filled in by the app the first time it connects.'),
(160, 'SharePoint.DriveId', 'Library drive ID (Graph)', 'ReadOnly', NULL, NULL, 'Filled in by the app the first time it connects.');
INSERT INTO CFG.App_Settings (StatusID, OrganisationsID, Area, SettingKey, Label, Description, ValueType, Choices, Value, SortOrder, Created, CreatedBy)
SELECT CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), CFG.AdminOrgID(), 'File storage (SharePoint)', s.KeyName, s.Label, s.Descr, s.VType, s.Choices,
       s.Val, s.Ord, GETDATE(), 'Setup'
FROM   @S s WHERE NOT EXISTS (SELECT 1 FROM CFG.App_Settings x WHERE x.SettingKey = s.KeyName);
SELECT Area, SettingKey, ValueType, Value = LEFT(Value, 60) FROM CFG.App_Settings ORDER BY Area, SortOrder;
GO
