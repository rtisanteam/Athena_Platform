-- Code: View  Portal_Data_Upload_Events  v1.0  The history of the signed-in organisation's uploaded files: what was done, when and by whom
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Upload_Events AS
SELECT e.Data_Upload_EventsID, e.Data_UploadsID, u.SourceFileName, e.EventDate, e.EventBy, e.EventType, e.Detail, e.[RowCount], e.ID
FROM   {[SchemaName]}.Data_Upload_Events e
JOIN   {[SchemaName]}.Data_Uploads u ON u.Data_UploadsID = e.Data_UploadsID
WHERE  u.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
