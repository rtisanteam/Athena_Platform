-- Code: View  Portal_Data_Columns  v1.0  The signed-in organisation's data set fields
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Columns AS
SELECT * FROM {[SchemaName]}.Data_Columns_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
