-- Code: View  Portal_Data_Checks  v1.0  The signed-in organisation's file checks (Tools > Check a file), each with its file
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Checks AS
SELECT d.Data_SetsID, d.CheckName, d.FileKind, d.ReportOwner, d.ReportType, d.CheckPlaybookID, WorkbookName = p.ShortName, d.CheckSeries,
       d.Created, d.CreatedBy, d.Notes_History,
       -- its file (one per check for now): the latest that is not rejected or replaced
       f.Data_UploadsID, f.SourceFileName, f.DataDate, f.UploadStatus, f.RowsImported, f.RowsLoaded, f.UploadedDate, f.UploadedBy,
       Files = (SELECT COUNT(*) FROM {[SchemaName]}.Data_Uploads u WHERE u.ReportOwner = d.ReportOwner AND u.ReportType = d.ReportType)
FROM   {[SchemaName]}.Data_Sets d
LEFT JOIN {[SchemaName]}.Playbooks p ON p.PlaybooksID = d.CheckPlaybookID
OUTER APPLY (SELECT TOP 1 u.Data_UploadsID, u.SourceFileName, u.DataDate, u.UploadStatus, u.RowsImported, u.RowsLoaded, u.UploadedDate, u.UploadedBy
             FROM {[SchemaName]}.Data_Uploads u
             WHERE u.ReportOwner = d.ReportOwner AND u.ReportType = d.ReportType AND u.UploadStatus NOT IN ('Rejected', 'Superseded')
             ORDER BY u.UploadedDate DESC) f
WHERE  d.CheckName IS NOT NULL
AND    d.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
