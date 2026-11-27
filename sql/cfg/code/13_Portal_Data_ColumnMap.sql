-- Code: View  Portal_Data_ColumnMap  v1.2  The signed-in organisation's column map (System rows are the harvester's own)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_ColumnMap AS
SELECT m.ID AS MapID, m.DataKey, m.ColumnType, m.ReportOwner, m.ReportType, m.SourceFileName, m.SourceColumnNumber, m.SourceColumnName,
       m.SourceColumnHeader, m.SourceColumnAliases, m.DHRAWColumnName, m.ForDataHub, m.DesiredTitle, m.DesiredType, m.DesiredLength,
       m.DeDuplicateField, m.LoadIfNotNULL, m.ForHubAutoDetect, m.MapConfirmed, m.MapConfirmedBy,
       IsSystem = CAST(CASE WHEN m.ColumnType = 'System' THEN 1 ELSE 0 END AS bit)
FROM   {[SchemaName]}.Data_Sources_View s
JOIN   {[SchemaName]}.DHS_ConfigDataColumnMap m ON m.ReportOwner = s.ReportOwner AND m.ReportType = s.ReportType
WHERE  s.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
