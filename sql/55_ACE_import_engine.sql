/*  55_ACE_import_engine.sql  (Athena-CE, 28 Nov 2026: the data import, the same engine as CFGC)

    A system report uploaded on a workbook question (the directory accounts, device inventory ...) goes through the same
    steps as a CFGC client file: column map, checks, load, processed data (the playbook's fields, calculations, checks
    and risk). One engine, installed in each schema:
        1. the Data Harvester's tables (definitions as in CFG)
        2. the data import's tables (Data_Sets, Data_Uploads ...; their definitions in CodeStore, as sql/cfg/28 and 33)
        3. the staged lines type
        4. keywords: the column map's options (DHS_*) and the kinds of file - one per evidence report
        5. Choices_View lists the column map's options (as CFG's)
        6. permissions (as CFG's)
        7. the playbooks' report items get their kind of file (a document, like a policy, has none: it is stored as it is)
    Then the code, in this order (each through sql/shared/install-code.ps1 -Schema ACE):
        sql/shared/dhs/1_code, sql/cfg/code, EXEC ACE.Data_Rows_View_Build, sql/shared/dhs/2_views
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
---------------------------------------------------------------------------------------------- 1. the Data Harvester's tables
IF OBJECT_ID('ACE.DHS_ConfigCustomFields') IS NULL
CREATE TABLE ACE.[DHS_ConfigCustomFields] (
    [FieldOrder] int NULL,
    [ReportOwner] nvarchar(50) NULL,
    [ReportType] nvarchar(50) NULL,
    [ReportScope] nvarchar(50) NULL,
    [FieldName] nvarchar(50) NULL,
    [FieldType] nvarchar(20) NULL,
    [FieldLength] int NULL
);
IF OBJECT_ID('ACE.DHS_ConfigDataColumnMap') IS NULL
CREATE TABLE ACE.[DHS_ConfigDataColumnMap] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [ColumnType] varchar(10) NULL,
    [ReportOwner] varchar(50) NULL,
    [ReportType] varchar(50) NULL,
    [ReportScope] varchar(50) NULL,
    [SourceFileName] varchar(250) NULL,
    [SourcePeriodStart] datetime NOT NULL,
    [SourcePeriodEnd] datetime NOT NULL,
    [SourceTable] varchar(100) NOT NULL,
    [SourceView] varchar(100) NOT NULL,
    [DataKey] varchar(100) NOT NULL,
    [SourceColumnNumber] int NOT NULL,
    [SourceColumnName] varchar(500) NOT NULL,
    [SourceColumnType] varchar(10) NOT NULL,
    [SourceColumnLength] int NOT NULL,
    [DHRAWColumnName] varchar(100) NOT NULL,
    [DHColumnName] varchar(100) NULL,
    [ForDataHub] bit NULL,
    [DesiredTitle] varchar(100) NULL,
    [DeDuplicateField] varchar(50) NULL,
    [DesiredType] varchar(10) NULL,
    [DesiredLength] int NULL,
    [LoadIfNotNULL] varchar(10) NULL,
    [ForHubAutoDetect] varchar(50) NULL,
    [SourceColumnHeader] nvarchar(1000) NULL,
    [SourceColumnAliases] nvarchar(2000) NULL,
    [MapConfirmed] datetime NULL,
    [MapConfirmedBy] varchar(60) NULL
);
IF OBJECT_ID('ACE.DHS_ConfigDataTransformationMatchList') IS NULL
CREATE TABLE ACE.[DHS_ConfigDataTransformationMatchList] (
    [ListID] bigint IDENTITY(1,1) NOT NULL,
    [ItemStatus] varchar(10) NULL,
    [Title] varchar(50) NULL,
    [EffectiveFromInvoiceDate] datetime NULL,
    [SourceField] varchar(50) NULL,
    [SourceText] varchar(200) NULL,
    [TargetField] varchar(50) NULL,
    [TargetText] varchar(200) NULL,
    [WhereField] varchar(50) NULL,
    [WhereClause] varchar(50) NULL,
    [WhereText] varchar(250) NULL
);
IF OBJECT_ID('ACE.DHS_ConfigDataTransformationRules') IS NULL
CREATE TABLE ACE.[DHS_ConfigDataTransformationRules] (
    [RuleStatus] varchar(100) NULL,
    [RuleOrder] real NULL,
    [RuleName] varchar(50) NOT NULL,
    [ReportOwner] varchar(50) NULL,
    [ReportType] varchar(50) NULL,
    [SourceColumn] varchar(100) NULL,
    [MatchCondition] varchar(10) NULL,
    [MatchText] varchar(150) NULL,
    [TargetColumn1] varchar(50) NULL,
    [Transformation1] varchar(8000) NULL,
    [TargetColumn2] varchar(50) NULL,
    [Transformation2] varchar(8000) NULL,
    [TargetColumn3] varchar(50) NULL,
    [Transformation3] varchar(8000) NULL,
    [TargetColumn4] varchar(50) NULL,
    [Transformation4] varchar(8000) NULL,
    [TargetColumn5] varchar(50) NULL,
    [Transformation5] varchar(8000) NULL,
    [TargetColumn6] varchar(50) NULL,
    [Transformation6] varchar(50) NULL
);
IF OBJECT_ID('ACE.DHS_ConfigValidationRules') IS NULL
CREATE TABLE ACE.[DHS_ConfigValidationRules] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [DHS_ConfigValidationRulesID] nvarchar(20) NULL,
    [StatusID] nvarchar(20) NOT NULL,
    [OrganisationsID] nvarchar(20) NOT NULL,
    [ReportOwner] varchar(50) NULL,
    [ReportType] varchar(50) NULL,
    [RuleCode] varchar(10) NOT NULL,
    [RuleOrder] int NOT NULL DEFAULT ((0)),
    [RuleName] varchar(100) NOT NULL,
    [Description] varchar(500) NULL,
    [CheckTypeID] nvarchar(20) NOT NULL,
    [OnDetectionID] nvarchar(20) NOT NULL,
    [Field1] varchar(100) NOT NULL,
    [Field2] varchar(100) NULL,
    [Threshold] decimal(18,4) NULL,
    [BlankFails] bit NOT NULL DEFAULT ((0)),
    [Notes] varchar(2000) NULL,
    [Notes_History] nvarchar(max) NULL,
    [Created] datetime NULL,
    [CreatedBy] varchar(20) NULL,
    [Modified] datetime NULL,
    [ModifiedBy] varchar(20) NULL,
    [UnlessCheckTypeID] nvarchar(20) NULL,
    [UnlessField1] varchar(100) NULL,
    CONSTRAINT [PK_ACE_DHS_ConfigValidationRules] PRIMARY KEY ([ID])
);
IF OBJECT_ID('ACE.DHS_LogDataProcessing') IS NULL
CREATE TABLE ACE.[DHS_LogDataProcessing] (
    [ProcessDate] datetime NULL,
    [ReportOwner] varchar(50) NULL,
    [ReportType] varchar(50) NULL,
    [ReportScope] varchar(50) NULL,
    [SourceFileName] varchar(250) NULL,
    [SourcePeriodStart] datetime NULL,
    [SourcePeriodEnd] datetime NULL,
    [DataPoint1] varchar(max) NULL,
    [DataPoint2] varchar(max) NULL,
    [ProcessStatus] varchar(10) NULL,
    [FileRecords] bigint NULL,
    [FileRawRecords] bigint NULL,
    [Comments] varchar(max) NULL
);
IF OBJECT_ID('ACE.DHS_LogEvents') IS NULL
CREATE TABLE ACE.[DHS_LogEvents] (
    [MsgDate] datetime NULL,
    [MsgSource] varchar(50) NULL,
    [MSGLevel] int NULL,
    [MsgRC] int NULL,
    [MsgResult] real NULL,
    [MsgText] varchar(max) NULL
);
IF OBJECT_ID('ACE.DHS_LogValidation') IS NULL
CREATE TABLE ACE.[DHS_LogValidation] (
    [ID] bigint IDENTITY(1,1) NOT NULL,
    [RunID] uniqueidentifier NOT NULL,
    [ProcessDate] datetime NOT NULL,
    [ReportOwner] varchar(50) NULL,
    [ReportType] varchar(50) NULL,
    [SourceTable] varchar(150) NULL,
    [Step] varchar(20) NOT NULL,
    [RuleCode] varchar(20) NULL,
    [RuleName] varchar(100) NULL,
    [OnDetection] varchar(10) NULL,
    [RowsCounted] int NULL,
    [Comments] varchar(500) NULL,
    CONSTRAINT [PK_ACE_DHS_LogValidation] PRIMARY KEY ([ID])
);
GO
---------------------------------------------------------------------------------------------- 2. the data import's tables (CodeStore definitions)
DECLARE @Sys nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'), @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @CfgSys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'), @n sysname;
INSERT INTO ACE.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
SELECT @Sys, @Active, c.CSCategory, c.CSName, c.CSVersion, c.CSDescription, c.CSCodeString, GETDATE(), 'Setup'
FROM   CFG.CodeStore c
WHERE  c.OrganisationsID = @CfgSys AND c.CSCategory = 'Table'
AND    c.CSName IN ('Data_Sets', 'Data_Uploads', 'Data_Row_Overrides', 'Data_Rule_Overrides', 'Data_Upload_Events', 'Data_Upload_Columns')
AND    NOT EXISTS (SELECT 1 FROM ACE.CodeStore x WHERE x.OrganisationsID = @Sys AND x.CSCategory = 'Table' AND x.CSName = c.CSName AND x.CSVersion = c.CSVersion);
UPDATE a SET CSCodeString = c.CSCodeString, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   ACE.CodeStore a JOIN CFG.CodeStore c ON c.CSCategory = a.CSCategory AND c.CSName = a.CSName AND c.CSVersion = a.CSVersion AND c.OrganisationsID = @CfgSys
WHERE  a.OrganisationsID = @Sys AND a.CSCategory = 'Table' AND a.CSCodeString <> c.CSCodeString
AND    a.CSName IN ('Data_Sets', 'Data_Uploads', 'Data_Row_Overrides', 'Data_Rule_Overrides', 'Data_Upload_Events', 'Data_Upload_Columns');
DECLARE t CURSOR LOCAL FAST_FORWARD FOR SELECT v FROM (VALUES ('Data_Sets'), ('Data_Uploads'), ('Data_Row_Overrides'), ('Data_Rule_Overrides'), ('Data_Upload_Events'), ('Data_Upload_Columns')) x (v);
OPEN t; FETCH t INTO @n;
WHILE @@FETCH_STATUS = 0 BEGIN EXEC ACE.CodeStore_InstallTable @n; FETCH t INTO @n; END
CLOSE t; DEALLOCATE t;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Uploads_Set' AND object_id = OBJECT_ID('ACE.Data_Uploads')) CREATE INDEX IX_Data_Uploads_Set ON ACE.Data_Uploads (ReportOwner, ReportType, SourceFileName);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Upload_Events_Upload' AND object_id = OBJECT_ID('ACE.Data_Upload_Events')) CREATE INDEX IX_Data_Upload_Events_Upload ON ACE.Data_Upload_Events (Data_UploadsID, EventDate);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Row_Overrides_Set' AND object_id = OBJECT_ID('ACE.Data_Row_Overrides')) CREATE INDEX IX_Data_Row_Overrides_Set ON ACE.Data_Row_Overrides (ReportOwner, ReportType, SourceFileName);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Sets_OrgKind' AND object_id = OBJECT_ID('ACE.Data_Sets')) CREATE INDEX IX_Data_Sets_OrgKind ON ACE.Data_Sets (OrganisationsID, FileKind);
GO
---------------------------------------------------------------------------------------------- 3. the staged lines
IF TYPE_ID('ACE.Data_Upload_Lines') IS NULL
    CREATE TYPE ACE.Data_Upload_Lines AS TABLE (LineNumber int NOT NULL PRIMARY KEY, LineText nvarchar(max) NULL);
GO
---------------------------------------------------------------------------------------------- 4. keywords
DECLARE @Sys nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'), @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @CfgSys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System');
-- the column map's options and the harvester's own lists, as CFG's
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, k.kFieldName, k.kCategoryName, k.kName, k.kDescription, k.kOrder, GETDATE(), 'Setup'
FROM   CFG.Keywords k
WHERE  k.OrganisationsID = @CfgSys AND k.kCategoryName LIKE 'DHS[_]%'
AND    NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = k.kCategoryName AND x.kName = k.kName);
-- the kinds of file: one per evidence report (each organisation gets a data set per kind, <organisation>_<kind>)
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, 'Playbooks_AnswerData.DataSetKind', 'DataFileKind', k.Name, k.Descr, k.Ord, GETDATE(), 'Setup'
FROM  (VALUES ('DirectoryAccounts', 'Directory accounts (one row per account)', 10),
              ('AdminAccounts',     'Admin accounts (one row per admin account)', 20),
              ('MFARegistration',   'MFA registration (one row per account)', 30),
              ('DeviceInventory',   'Device inventory (one row per device)', 40),
              ('DeviceConfig',      'Device configuration (one row per device)', 50),
              ('InstalledSoftware', 'Installed software (one row per program)', 60),
              ('UpdateCompliance',  'Update compliance (one row per update)', 70),
              ('AntiMalware',       'Anti-malware status (one row per device)', 80),
              ('FirewallRules',     'Firewall rules (one row per rule)', 90)) k (Name, Descr, Ord)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = 'DataFileKind' AND x.kName = k.Name);
GO
---------------------------------------------------------------------------------------------- 5. Choices_View lists the column map's options
CREATE OR ALTER VIEW ACE.Choices_View
as
select      k.KeywordsID,
            k.OrganisationsID,
            Category        =   k.kCategoryName,
            Value           =   k.kName,
            Label           =   coalesce(nullif(k.kDescription, ''), k.kName),
            SortOrder       =   k.kOrder,
            Score           =   k.kSelectedValue,
            RequiresDetail  =   k.kRequiresDetail,
            AppliesTo       =   k.kFieldName,
            Status          =   ks.kName
from        ACE.Keywords k
left join   ACE.Keywords ks on ks.KeywordsID = k.StatusID
where       k.kCategoryName like 'ResponseSet[_]%'
or          k.kCategoryName in ('RACI', 'PartnerAccessLevel', 'EvidenceKind', 'UserRole', 'OrgType', 'InclusionBasis', 'DefaultGroup', 'RecordState')
or          k.kCategoryName like 'DHS[_]Map[_]%';               -- 28/11/26: the data import options (55)
GO
---------------------------------------------------------------------------------------------- 6. permissions (as CFG's)
MERGE ACE.Security_Permissions AS t
USING (SELECT ProcName, Command, Requirement, Notes FROM CFG.Security_Permissions
       WHERE ProcName IN ('Data_Upload', 'Data_Process', 'Data_Check') OR (ProcName = 'Notes_Save' AND Command IN ('Data_Uploads', 'Data_Row_Overrides', 'Data_Rule_Overrides'))) AS s
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND t.Requirement <> s.Requirement THEN UPDATE SET Requirement = s.Requirement, Modified = GETDATE(), ModifiedBy = 'Setup'
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO
---------------------------------------------------------------------------------------------- 7. the report items get their kind of file
UPDATE d SET DataSetKind = k.Kind, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   ACE.Playbooks_AnswerData d
JOIN  (VALUES ('UP_DIR', 'DirectoryAccounts'), ('UP_ADM', 'AdminAccounts'), ('UP_MFA', 'MFARegistration'), ('UP_DEV', 'DeviceInventory'),
              ('UP_CFG', 'DeviceConfig'), ('UP_SW', 'InstalledSoftware'), ('UP_UPD', 'UpdateCompliance'), ('UP_AV', 'AntiMalware'), ('UP_FW', 'FirewallRules')) k (DataKey, Kind)
       ON k.DataKey = d.DataKey
WHERE  ACE.KWName(d.ResponseTypeID) = 'Upload' AND ISNULL(d.DataSetKind, '') <> k.Kind;
PRINT CONCAT('Report items given their kind of file: ', @@ROWCOUNT);
SELECT Tables = (SELECT COUNT(*) FROM sys.tables WHERE schema_id = SCHEMA_ID('ACE') AND (name LIKE 'DHS[_]%' OR name LIKE 'Data[_]%')),
       Keywords = (SELECT COUNT(*) FROM ACE.Keywords WHERE kCategoryName LIKE 'DHS[_]%' OR kCategoryName = 'DataFileKind'),
       Permissions = (SELECT COUNT(*) FROM ACE.Security_Permissions WHERE ProcName IN ('Data_Upload', 'Data_Process', 'Data_Check'));
GO
---------------------------------------------------------------------------------------------- 8. personal data: user names and owners (shown to administrators, anonymised for everyone else)
UPDATE ACE.Playbooks_Rules SET IsPersonalData = 1, Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  ACE.KWName(RuleKindID) = 'Field' AND Name IN (N'User name', N'Owner') AND ISNULL(IsPersonalData, 0) = 0;
UPDATE ACE.Playbooks_Rules SET IsPersonalData = 0 WHERE IsPersonalData IS NULL;
