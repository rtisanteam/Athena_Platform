-- Code: View  Portal_Data_Set  v1.0  The signed-in organisation's data set
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Set AS
SELECT * FROM {[SchemaName]}.Data_Sources_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
