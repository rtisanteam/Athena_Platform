-- Code: View  Data_Columns_View  v1.0  Each data set's fields (the column map), with its organisation
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
---------------------------------------------------------------------------------------------- the client's columns
CREATE OR ALTER VIEW {[SchemaName]}.Data_Columns_View AS
--[1.0  11/11/26  Rab / Claude  the column map of each data set]
--[1.1  13/11/26  Rab / Claude  the file's own columns only (not the harvester's System columns)]
SELECT s.OrganisationsID, s.ReportType, m.SourceFileName, m.SourceColumnNumber, m.SourceColumnName, m.DHRAWColumnName,
       Field = m.DesiredTitle, FieldType = m.DesiredType, m.ForDataHub
FROM   {[SchemaName]}.Data_Sources_View s
JOIN   {[SchemaName]}.DHS_ConfigDataColumnMap m ON m.ReportOwner = s.ReportOwner AND m.ReportType = s.ReportType
WHERE  ISNULL(m.ColumnType, '') <> 'System';
