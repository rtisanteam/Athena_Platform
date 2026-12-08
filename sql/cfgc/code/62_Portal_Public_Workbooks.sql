-- Code: View  Portal_Public_Workbooks  v1.2  The workbooks an organisation can offer on its public page, with their settings
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Public_Workbooks AS
-- every workbook of the signed-in organisation and those below it, offered or not (Public_Workbooks, Public_Manage OFFERSAVE)
SELECT p.PlaybooksID, p.OrganisationsID, Organisation = o.oName, Name = COALESCE(NULLIF(p.Title, ''), p.ShortName), p.Summary,
       PlaybookKind = ISNULL(p.PlaybookKind, 'Assessment'), p.RunMode,
       IsPublic = ISNULL(w.IsPublic, 0), Availability = ISNULL(w.Availability, 'Available'), IsFree = ISNULL(w.IsFree, 1), w.Price,
       Currency = ISNULL(w.Currency, 'GBP'), w.CardTitle, w.CardSummary, DisplayOrder = ISNULL(w.DisplayOrder, 0),
       w.GroupName,  -- 1.1
       p.SourcePlaybooksID, IsMine = CAST(CASE WHEN p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)) THEN 1 ELSE 0 END AS bit)   -- 1.2
FROM   {[SchemaName]}.Playbooks p
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = p.OrganisationsID
LEFT JOIN {[SchemaName]}.Public_Workbooks w ON w.PlaybooksID = p.PlaybooksID
WHERE  p.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') AND p.StatusID = {[SchemaName]}.KW('RecordState', 'Active')
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))) d
               WHERE d.OrganisationsID = p.OrganisationsID);
