-- Code: View  Portal_Data_Rows  v1.0  The signed-in organisation's rows (Data_Rows_View, built by Data_Rows_View_Build)
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Rows AS
SELECT * FROM {[SchemaName]}.Data_Rows_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
