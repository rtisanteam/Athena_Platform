-- Code: View  Data_Sources_View  v1.2  Which Data Harvester data set belongs to which organisation (from Data_Sets)
--[1.0  11/11/26  Rab / Claude  matched organisation names against the validation log (sql/cfg/23)
--[1.1  13/11/26  Rab / Claude  from {[SchemaName]}.Data_Sets, with the file settings
--[1.2  26/11/26  Rab / Claude  the kind of file (Transactions, Supplier ...): an organisation has a data set per kind
CREATE OR ALTER VIEW {[SchemaName]}.Data_Sources_View AS
SELECT o.OrganisationsID, o.oName AS Organisation, d.ReportOwner, d.ReportType,
       SourceTable = CONCAT('{[SchemaName]}.DHS_AData_Raw_Data_', d.ReportOwner, '_', d.ReportType),
       d.FieldSeparator, d.HeaderLine, d.CodePage, d.Data_SetsID, d.FileKind
FROM   {[SchemaName]}.Data_Sets d
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = d.OrganisationsID;
