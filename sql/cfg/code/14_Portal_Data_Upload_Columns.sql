-- Code: View  Portal_Data_Upload_Columns  v1.0  The columns of the signed-in organisation's uploaded files, and the field each feeds
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Upload_Columns AS
SELECT c.Data_Upload_ColumnsID, c.Data_UploadsID, c.FilePosition, c.HeaderText, c.ColumnKey, c.MaxLength, c.Samples, c.MatchType, c.DataKey,
       FieldTitle = m.DesiredTitle, FieldNumber = m.SourceColumnNumber
FROM   {[SchemaName]}.Data_Upload_Columns c
JOIN   {[SchemaName]}.Data_Uploads u ON u.Data_UploadsID = c.Data_UploadsID
LEFT JOIN {[SchemaName]}.DHS_ConfigDataColumnMap m ON m.DataKey = c.DataKey AND m.ReportOwner = u.ReportOwner AND m.ReportType = u.ReportType
WHERE  u.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
