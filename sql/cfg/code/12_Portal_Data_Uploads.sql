-- Code: View  Portal_Data_Uploads  v1.2  The files uploaded into the signed-in organisation's data set
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Uploads AS
SELECT u.Data_UploadsID, u.WorkbooksID, w.WorkBookName, u.Workbooks_QuestionsID, u.ReportOwner, u.ReportType, u.SourceFileName,
       u.StorageURI, u.FileFormat, u.DataDate, u.FileDate, u.ColumnIssues, u.PeriodStart, u.PeriodEnd, u.LinesStaged, u.RowsImported, u.UploadStatus, u.Message, u.UploadedBy, u.UploadedDate,
       Overrides = (SELECT COUNT(*) FROM {[SchemaName]}.Data_Row_Overrides o
                    WHERE o.ReportOwner = u.ReportOwner AND o.ReportType = u.ReportType AND o.SourceFileName = u.SourceFileName),
       u.Notes, u.Notes_History
FROM   {[SchemaName]}.Data_Uploads u
LEFT JOIN {[SchemaName]}.Workbooks w ON w.WorkbooksID = u.WorkbooksID
WHERE  u.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
