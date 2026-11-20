/*  29_CFG_data_import_v2.sql  (CFGC 6.11.13.011 - importing a client's file by column name, not position)
    The portal now reads the uploaded file itself (CSV or Excel) and matches its columns to the data set by NAME:
        PROFILE     the file's columns are recorded (Data_Upload_Columns): header as it is, a unique key, longest value,
                    samples, and the field each one matches (by key, or an alias learned earlier)
        MAPCOLUMNS  the person maps what did not match: to an existing field, or as a new field (the column map gets a
                    row, with the defaults agreed 20 Nov). The first file of a data set builds its map this way.
        IMPORT      the portal sends the rows in the column map order, so DHS_ImportFile (which works by position) always
                    sees the map's own order, whatever order the client's file had
    This script:
        1. DHS_ConfigDataColumnMap gains SourceColumnHeader (the real header, line breaks kept) and SourceColumnAliases
           (other header keys that have been mapped to the field by hand, | separated)
        2. data sets read text files that are not UTF-8 as Windows-1252 (the euro sign is 0x80), not 850
        3. CFG.Data_Upload_Columns index (the table itself is in 28); row decisions Accept/Reject become Include/Exclude
        4. the options as keywords (DHS_Map_*): ForDataHub, data type, de-duplicate, load if not null, auto detect, match
           type, column action, row decision, upload status
        5. Choices_View reads DHS_Map_* too, so the portal lists them (Portal_Choices)
    Safe to run again.
*/
SET NOCOUNT ON;
GO
IF COL_LENGTH('CFG.DHS_ConfigDataColumnMap', 'SourceColumnHeader') IS NULL
    ALTER TABLE CFG.DHS_ConfigDataColumnMap ADD SourceColumnHeader nvarchar(1000) NULL;
IF COL_LENGTH('CFG.DHS_ConfigDataColumnMap', 'SourceColumnAliases') IS NULL
    ALTER TABLE CFG.DHS_ConfigDataColumnMap ADD SourceColumnAliases nvarchar(2000) NULL;
GO
UPDATE CFG.Data_Sets SET CodePage = 1252, Modified = GETDATE(), ModifiedBy = 'Setup' WHERE CodePage = 850;
-- row decisions were Accept / Reject; now Include / Exclude
UPDATE CFG.Data_Row_Overrides SET OverrideAction = CASE OverrideAction WHEN 'Accept' THEN 'Include' ELSE 'Exclude' END WHERE OverrideAction IN ('Accept', 'Reject', 'Exclude');
GO
---------------------------------------------------------------------------------------------- 4. the options, as keywords (DHS_Map_*)
-- the first of each list (kOrder 1) is the default for a new field
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @kw TABLE (Cat nvarchar(100), Name nvarchar(100), Descr nvarchar(100), Ord int, Field nvarchar(200));
INSERT @kw VALUES
    ('DHS_Map_ForDataHub',    'Yes',      'Loaded into the data store',                                      1, 'DHS_ConfigDataColumnMap.ForDataHub'),
    ('DHS_Map_ForDataHub',    'No',       'Kept in the raw data only',                                       2, 'DHS_ConfigDataColumnMap.ForDataHub'),
    ('DHS_Map_DataType',      'varchar',  'Text',                                                            1, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DataType',      'int',      'Whole number',                                                    2, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DataType',      'real',     'Number',                                                          3, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DataType',      'money',    'Money',                                                           4, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DataType',      'datetime', 'Date and time',                                                   5, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DataType',      'date',     'Date',                                                            6, 'DHS_ConfigDataColumnMap.DesiredType'),
    ('DHS_Map_DeDuplicate',   'NO',       'Not used to find duplicates',                                     1, 'DHS_ConfigDataColumnMap.DeDuplicateField'),
    ('DHS_Map_DeDuplicate',   'YES',      'Duplicate key: rows equal on all YES are warned', 2, 'DHS_ConfigDataColumnMap.DeDuplicateField'),
    ('DHS_Map_LoadIfNotNULL', 'YES',      'Loaded whether or not this field is filled',                      1, 'DHS_ConfigDataColumnMap.LoadIfNotNULL'),
    ('DHS_Map_LoadIfNotNULL', 'NO',       'A row with this field empty is excluded',                         2, 'DHS_ConfigDataColumnMap.LoadIfNotNULL'),
    ('DHS_Map_AutoDetect',    'YES',      'Suggest a similar name when the name changes',      1, 'DHS_ConfigDataColumnMap.ForHubAutoDetect'),
    ('DHS_Map_AutoDetect',    'NO',       'Exact name only',                                                 2, 'DHS_ConfigDataColumnMap.ForHubAutoDetect'),
    ('DHS_Map_MatchType',     'Matched',  'Same name as the field',                                          1, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_MatchType',     'Alias',    'A name mapped to this field before',                              2, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_MatchType',     'Suggested','A similar name: check it',                                        3, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_MatchType',     'New',      'Not in the data set yet',                                         4, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_MatchType',     'Mapped',   'Mapped by hand',                                                  5, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_MatchType',     'Added',    'Added as a new field',                                            6, 'Data_Upload_Columns.MatchType'),
    ('DHS_Map_ColumnAction',  'Map',      'Map to an existing field',                                        1, 'Data_Upload_Columns'),
    ('DHS_Map_ColumnAction',  'Add',      'Add as a new field',                                              2, 'Data_Upload_Columns'),
    ('DHS_Map_RowDecision',   'Include',  'Load the row although a check flagged it',                        1, 'Data_Row_Overrides.OverrideAction'),
    ('DHS_Map_RowDecision',   'Exclude',  'Keep the row out of the data store',                              2, 'Data_Row_Overrides.OverrideAction'),
    ('DHS_Map_UploadStatus',  'Profiled',      'Read; columns being matched',                                1, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Needs mapping', 'Columns need mapping before import',                2, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Mapped',        'Every column mapped; ready to import',                       3, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Staged',        'Rows sent; importing',                                       4, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Imported',      'In the raw data',                                            5, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Checked',       'Validated',                                                  6, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Loaded',        'In the data store',                                          7, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Failed',        'Not imported',                                               8, 'Data_Uploads.UploadStatus'),
    ('DHS_Map_UploadStatus',  'Rejected',      'Rejected by a user',                                         9, 'Data_Uploads.UploadStatus');
UPDATE k SET kDescription = w.Descr, kOrder = w.Ord, kFieldName = w.Field, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   CFG.Keywords k JOIN @kw w ON w.Cat = k.kCategoryName AND w.Name = k.kName
WHERE  k.OrganisationsID = @Sys AND (ISNULL(k.kDescription, '') <> w.Descr OR ISNULL(k.kOrder, 0) <> w.Ord);
INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
SELECT @Sys, @Active, w.Field, w.Cat, w.Name, w.Descr, w.Ord, GETDATE(), 'Setup'
FROM   @kw w
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = w.Cat AND x.kName = w.Name);
PRINT CONCAT('Data import option keywords added: ', @@ROWCOUNT);
GO
---------------------------------------------------------------------------------------------- 5. the portal reads them through Choices_View (same as script 21, plus DHS_Map_*)
CREATE OR ALTER VIEW CFG.Choices_View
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
from        CFG.Keywords k
left join   CFG.Keywords ks on ks.KeywordsID = k.StatusID
where       k.kCategoryName like 'ResponseSet[_]%'
or          k.kCategoryName in ('RACI', 'PartnerAccessLevel', 'EvidenceKind', 'UserRole', 'OrgType', 'InclusionBasis', 'DefaultGroup', 'RecordState')
or          k.kCategoryName like 'DHS[_]Map[_]%'                -- 20/11/26: the data import options (29)
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Upload_Columns_Upload')
    CREATE INDEX IX_Data_Upload_Columns_Upload ON CFG.Data_Upload_Columns (Data_UploadsID, FilePosition);
GO
