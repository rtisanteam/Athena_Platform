-- Code: View  Portal_Data_Uploads  v1.4  The files uploaded into the signed-in organisation's data set
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Data_Uploads AS
SELECT u.Data_UploadsID, u.WorkbooksID, w.WorkBookName, u.Workbooks_QuestionsID, u.PlaybooksID, u.Playbooks_AnswerDataID, u.FileKind, u.ReportOwner, u.ReportType, u.SourceFileName,
       u.StorageURI, u.FileFormat, u.DataDate, u.FileDate, u.ColumnIssues, u.PeriodStart, u.PeriodEnd, u.LinesStaged, u.RowsImported, u.UploadStatus, u.Message, u.UploadedBy, u.UploadedDate,
       u.SupersededByID, SupersededByFile = s.SourceFileName, SupersededByDate = s.UploadedDate, u.SupersededDate, u.RowsHeld, u.RowsLoaded, u.LoadedDate,
       -- the earlier uploads this one replaces (or replaced) when it is loaded
       Replaces = (SELECT STRING_AGG(CAST(r.SourceFileName AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY r.UploadedDate)
                   FROM {[SchemaName]}.Data_Uploads r WHERE r.SupersededByID = u.Data_UploadsID),
       -- the rows of this file in the data being checked (not set aside, rejected or superseded)
       IsLive = CAST(CASE WHEN u.UploadStatus IN ('Imported', 'Checked', 'Loaded') AND u.RowsHeld IS NULL AND ISNULL(u.RowsImported, 0) > 0 THEN 1 ELSE 0 END AS bit),
       Overrides = (SELECT COUNT(*) FROM {[SchemaName]}.Data_Row_Overrides o
                    WHERE o.ReportOwner = u.ReportOwner AND o.ReportType = u.ReportType AND o.SourceFileName = u.SourceFileName),
       u.Notes, u.Notes_History
FROM   {[SchemaName]}.Data_Uploads u
LEFT JOIN {[SchemaName]}.Workbooks w ON w.WorkbooksID = u.WorkbooksID
LEFT JOIN {[SchemaName]}.Data_Uploads s ON s.Data_UploadsID = u.SupersededByID
WHERE  u.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
