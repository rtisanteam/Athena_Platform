/*  28_CFG_data_upload.sql  (CFGC 6.11.13.004 - uploading a client's data file in the workbook, into the Data Harvester)

    The flow, from a workbook's upload question (all through CFG.Data_Upload):
        STAGE    the portal reads the uploaded file and sends its lines, in a few large batches (a table-valued parameter,
                 streamed like a bulk copy), into the staging table <raw table>_Temp (LineNumber, LineText)
        IMPORT   runs CFG.DHS_ImportFile without BULKIMPORT, so it reads the staged lines instead of the file; an earlier
                 import of the same file is replaced; the staging table is dropped; the upload is logged (Data_Uploads)
        MAP      saves the user's changes to the column map (ForDataHub, titles, types ...) and builds again (below)
        BUILD    runs CFG.DHS_DataStoreBuild (which runs the validation), then re-applies the user's overrides
        OVERRIDE a rejected (or any) row: Accept = load it anyway, Exclude = keep it out, Clear = undo; kept until the file is
                 imported again
        LOAD     runs CFG.DHS_DataStoreLoad: the store is refilled from the raw table, so this file is merged with the others
    The procedure and its views are kept in CodeStore as {[SchemaName]} templates (sql/cfg/code), like the tables.
    Tables (definitions in CodeStore, each with Notes + Notes_History and a Transactions_ archive):
        CFG.Data_Sets           which Data Harvester data set (ReportOwner + ReportType) an organisation's uploads go into,
                                its separator, header line and code page. Seeded: Nova Forge, EXN, Seismic; an organisation
                                without one gets <name>_AR on its first upload
        CFG.Data_Uploads        every file uploaded: workbook, data set, file, period, lines, rows imported, status
        CFG.Data_Row_Overrides  rows a user accepted or excluded, with the reason and the original validation result
        CFG.Data_Upload_Events  each file's history: uploaded, mapped, imported, checked, decisions, loaded, replaced (6.11.13.016)
    Also: CFG.DHS_CFGC_Process_ImportDataFiles (the scripted import) now passes @inCommand = 'BULKIMPORT' and drops the
    raw and store tables by their current names. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. the tables (definitions in CodeStore)
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @T TABLE (Name sysname, Descr varchar(200), Code nvarchar(max));
INSERT @T VALUES
('Data_Sets', 'The Data Harvester data set an organisation''s uploads go into', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportOwner] varchar(50) NOT NULL DEFAULT (`CFGC`),
    [ReportType] varchar(70) NOT NULL,                  -- e.g. Nova_Forge_AR: the raw table is DHS_AData_Raw_Data_<owner>_<type>
    [FieldSeparator] varchar(1) NOT NULL DEFAULT (`~`),
    [HeaderLine] int NOT NULL DEFAULT (1),
    [CodePage] int NOT NULL DEFAULT (1252),             -- a text file that is not UTF-8 is read as this (Windows-1252: the euro sign is 0x80)
    [FileKind] varchar(30) NOT NULL DEFAULT (`Transactions`), -- the kind of file (keyword DataFileKind): an organisation has a data set per kind
    [CheckName] nvarchar(100) NULL,                     -- a file check (Tools > Check a file, sql/cfg/33): its name; NULL = the organisation''s own data set
    [CheckPlaybookID] nvarchar(20) NULL,                -- a file check: the workbook whose checks and calculations it uses
    [CheckSeries] bit NULL,                             -- a file check: part of a series of files (merged before the checks)
{@AuditColumns}
);'),
('Data_Uploads', 'Client data files uploaded in a workbook', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [WorkbooksID] nvarchar(20) NULL,
    [Workbooks_QuestionsID] nvarchar(20) NULL,
    [PlaybooksID] nvarchar(20) NULL,                    -- the workbook (restructured engine: Playbooks at the Workbook level)
    [Playbooks_AnswerDataID] nvarchar(20) NULL,         -- its upload item
    [FileKind] varchar(30) NULL,                        -- the kind of file (DataFileKind), so the data set it went into
    [ReportOwner] varchar(50) NOT NULL,
    [ReportType] varchar(70) NOT NULL,
    [SourceFileName] varchar(200) NOT NULL,
    [StorageURI] varchar(1000) NULL,
    [DataDate] date NULL,                               -- the date the data relates to (given at upload)
    [FileDate] datetime NULL,                           -- the date of the file itself (last modified)
    [PeriodStart] date NULL,
    [PeriodEnd] date NULL,
    [LinesStaged] int NULL,
    [FileFormat] varchar(100) NULL,                     -- how the portal read it, e.g. Excel (.xlsx) or Text (UTF-8, separated by ~)
    [RowsImported] int NULL,
    [UploadStatus] varchar(20) NOT NULL DEFAULT (`Staged`),   -- Needs mapping | Mapped | Imported | Checked | Loaded | Failed | Rejected | Superseded
    [Message] nvarchar(2000) NULL,
    [ColumnIssues] nvarchar(max) NULL,                  -- what the column check found: each mismatch or missing column, one per line
    [UploadedBy] varchar(60) NULL,
    [UploadedDate] datetime NULL,
    [SupersededByID] nvarchar(20) NULL,                 -- the later upload (same file name or data date) that replaces this one when it is loaded
    [SupersededDate] datetime NULL,                     -- when that load happened (the status is then Superseded)
    [RowsHeld] int NULL,                                -- rows set aside (out of the checks) while the replacement is checked; put back if it is rejected
    [RowsLoaded] int NULL,                              -- rows of this file in the data store after the last load
    [LoadedDate] datetime NULL,
{@AuditColumns}
);'),
('Data_Row_Overrides', 'Rows a user accepted or excluded after validation', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportOwner] varchar(50) NOT NULL,
    [ReportType] varchar(70) NOT NULL,
    [SourceFileName] varchar(200) NOT NULL,
    [RawRowID] int NOT NULL,
    [OverrideAction] varchar(10) NOT NULL,              -- Accept | Reject
    [Reason] nvarchar(500) NULL,
    [OriginalStatus] varchar(10) NULL,
    [OriginalValidation] varchar(2000) NULL,
    [OverriddenBy] varchar(60) NULL,
    [OverriddenDate] datetime NULL,
{@AuditColumns}
);'),
('Data_Rule_Overrides', 'A decision on every row one check flagged (Include all or Exclude all)', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [ReportOwner] varchar(50) NOT NULL,
    [ReportType] varchar(70) NOT NULL,
    [RuleCode] varchar(20) NOT NULL,
    [OverrideAction] varchar(10) NOT NULL,              -- Include (the rows it rejected) | Exclude (the rows it warned about)
    [Reason] nvarchar(500) NULL,
    [OverriddenBy] varchar(60) NULL,
    [OverriddenDate] datetime NULL,
{@AuditColumns}
);'),
('Data_Upload_Events', 'What was done to an uploaded file, and by whom', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Data_UploadsID] nvarchar(20) NOT NULL,
    [EventDate] datetime NOT NULL,
    [EventBy] varchar(60) NULL,
    [EventType] varchar(30) NOT NULL,                   -- Uploaded | Replacing | Being replaced | Columns mapped | Imported | Set aside | Checked
                                                        -- | Row decision | Rule decision | Rejected | Restored | Loaded | Reloaded | Superseded
    [Detail] nvarchar(2000) NULL,
    [RowCount] int NULL,
{@AuditColumns}
);'),
('Data_Upload_Columns','The columns of an uploaded file and the data set field each one feeds', N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [Data_UploadsID] nvarchar(20) NOT NULL,
    [FilePosition] int NOT NULL,                        -- where the column is in this file (1 = the first)
    [HeaderText] nvarchar(1000) NULL,                   -- the header as it is in the file, line breaks kept
    [ColumnKey] varchar(100) NOT NULL,                  -- the header as a column name (letters, digits, _), unique in the file
    [MaxLength] int NULL,                               -- the longest value in the file
    [Samples] nvarchar(1000) NULL,                      -- the first few values, one per line
    [MatchType] varchar(20) NULL,                       -- Matched | Alias | Suggested | New | Mapped (by hand) | Added (a new field)
    [DataKey] varchar(100) NULL,                        -- the data set field it feeds (DHS_ConfigDataColumnMap.DataKey)
{@AuditColumns}
);');
DECLARE @n sysname, @d varchar(200), @c nvarchar(max);
DECLARE t CURSOR LOCAL FAST_FORWARD FOR SELECT Name, Descr, Code FROM @T;
OPEN t; FETCH NEXT FROM t INTO @n, @d, @c;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF EXISTS (SELECT 1 FROM CFG.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = @n AND CSVersion = 1.0)
        UPDATE CFG.CodeStore SET CSCodeString = @c, Modified = GETDATE(), ModifiedBy = 'Setup'
        WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = @n AND CSVersion = 1.0 AND CSCodeString <> @c;
    ELSE
        INSERT INTO CFG.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
        VALUES (@Sys, @Active, 'Table', @n, 1.0, @d, @c, GETDATE(), 'Setup');
    EXEC CFG.CodeStore_InstallTable @n;
    FETCH NEXT FROM t INTO @n, @d, @c;
END
CLOSE t; DEALLOCATE t;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Uploads_Set') CREATE INDEX IX_Data_Uploads_Set ON CFG.Data_Uploads (ReportOwner, ReportType, SourceFileName);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Upload_Events_Upload') CREATE INDEX IX_Data_Upload_Events_Upload ON CFG.Data_Upload_Events (Data_UploadsID, EventDate);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Row_Overrides_Set') CREATE INDEX IX_Data_Row_Overrides_Set ON CFG.Data_Row_Overrides (ReportOwner, ReportType, SourceFileName);

-- the three data sets there are today
INSERT INTO CFG.Data_Sets (StatusID, OrganisationsID, ReportOwner, ReportType, Created, CreatedBy)
SELECT @Active, o.OrganisationsID, 'CFGC', v.ReportType, GETDATE(), 'Setup'
FROM   (VALUES ('Nova Forge', 'Nova_Forge_AR'), ('EXN', 'EXN_AR'), ('Seismic', 'Seismic_AR')) v (Org, ReportType)
JOIN   CFG.Organisations o ON o.oName = v.Org
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Data_Sets s WHERE s.OrganisationsID = o.OrganisationsID);
GO
-- a data set per organisation and kind of file (6.11.13.025: was one per organisation); a separate batch, as the column may be new
UPDATE CFG.Data_Sets SET FileKind = 'Transactions' WHERE FileKind IS NULL;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Data_Sets_Org') DROP INDEX UX_Data_Sets_Org ON CFG.Data_Sets;
-- not unique since file checks (sql/cfg/33): a check has the same kind as the organisation's own data set
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name IN ('UX_Data_Sets_OrgKind', 'IX_Data_Sets_OrgKind')) CREATE INDEX IX_Data_Sets_OrgKind ON CFG.Data_Sets (OrganisationsID, FileKind);
GO

---------------------------------------------------------------------------------------------- 2. the staged lines (table-valued parameter)
IF TYPE_ID('CFG.Data_Upload_Lines') IS NULL
    CREATE TYPE CFG.Data_Upload_Lines AS TABLE (LineNumber int NOT NULL PRIMARY KEY, LineText nvarchar(max) NULL);
GO

-- 3-5. the views and procedures (Data_Sources_View, Portal_Data_Set, Portal_Data_Uploads, Portal_Data_ColumnMap,
--      Data_Rows_View_Build, Data_Upload) are {[SchemaName]} templates in sql/cfg/code, stored in CodeStore and installed by
--      sql/shared/install-code.ps1 -Schema CFG -Folder sql/cfg/code (build_cfg.ps1 runs it after this script)

DELETE CFG.Security_Permissions WHERE ProcName = 'Data_Upload' OR (ProcName = 'Notes_Save' AND Command IN ('Data_Uploads', 'Data_Row_Overrides', 'Data_Rule_Overrides', 'Data_Sets'));
INSERT INTO CFG.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('Data_Upload', 'STAGE',    'Write', 'Send an uploaded data file''s lines', GETDATE(), 'System'),
       ('Data_Upload', 'IMPORT',   'Write', 'Import the staged file into the Data Harvester', GETDATE(), 'System'),
       ('Data_Upload', 'MAP',      'Write', 'Change the column map, then check again', GETDATE(), 'System'),
       ('Data_Upload', 'BUILD',    'Write', 'Check the data (validation)', GETDATE(), 'System'),
       ('Data_Upload', 'OVERRIDE', 'Write', 'Accept or exclude a row', GETDATE(), 'System'),
       ('Data_Upload', 'LOAD',     'Write', 'Load the checked data into the store', GETDATE(), 'System'),
       ('Data_Upload', 'OVERRIDERULE', 'Write', 'Accept or reject every row a rule flagged', GETDATE(), 'System'),
       ('Data_Upload', 'PROFILE',  'Write', 'Record an uploaded file and match its columns to the data set', GETDATE(), 'System'),
       ('Data_Upload', 'MAPCOLUMNS', 'Write', 'Map a file''s columns to the data set (new fields are added)', GETDATE(), 'System'),
       ('Data_Upload', 'REJECTFILE', 'Write', 'Reject an uploaded file', GETDATE(), 'System'),
       ('Notes_Save', 'Data_Uploads', 'Write', 'Notes on an uploaded file', GETDATE(), 'System'),
       ('Notes_Save', 'Data_Row_Overrides', 'Write', 'Notes on an override', GETDATE(), 'System'),
       ('Notes_Save', 'Data_Rule_Overrides', 'Write', 'Notes on a decision for a whole rule', GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- 6. the scripted import: BULKIMPORT, and drop the tables by their current names
DECLARE @Def nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID('CFG.DHS_CFGC_Process_ImportDataFiles'));
IF @Def IS NOT NULL AND CHARINDEX('BULKIMPORT', @Def) = 0
BEGIN
    -- SQL Server keeps CREATE OR ALTER as "create   procedure", so take everything up to "procedure"
    DECLARE @At int = PATINDEX(N'%create%procedure%', @Def);
    IF @At BETWEEN 1 AND 20
    BEGIN
        SET @Def = STUFF(@Def, @At, CHARINDEX(N'procedure', @Def, @At) + 9 - @At, N'create or alter procedure');
        SET @Def = REPLACE(@Def, N'@inFileName=''', N'@inCommand=''BULKIMPORT'', @inFileName=''');
        SET @Def = REPLACE(@Def, N'drop table CFG.DHS_Raw_Data_', N'drop table if exists CFG.DHS_AData_Raw_Data_');
        SET @Def = REPLACE(@Def, N'drop table CFG.DHS_ADataStore_', N'drop table if exists CFG.DHS_AData_Store_');
        EXEC sp_executesql @Def;
        PRINT 'DHS_CFGC_Process_ImportDataFiles: BULKIMPORT added, table names corrected.';
    END
END
GO
SELECT * FROM CFG.Data_Sources_View;
GO
