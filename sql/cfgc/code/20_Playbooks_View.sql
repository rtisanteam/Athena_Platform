-- Code: View  Playbooks_View  v2.2  Every playbook (Store, Library, Workbook) with its lists by name and its version as text
CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_View AS
SELECT p.PlaybooksID, p.OrganisationsID, Organisation = o.oName, OrganisationCode = o.oLoginCode,
       Level = {[SchemaName]}.KWName(p.LevelID), p.ShortName, DisplayName = COALESCE(NULLIF(p.Title, ''), p.ShortName), p.Title,
       p.Description, p.Summary, p.StandardName, p.StandardVersion,
       Version = CONCAT(p.VersionMajor, '.', p.VersionMinor), p.VersionMajor, p.VersionMinor,
       PlaybookType = {[SchemaName]}.KWName(p.PlaybookTypeID), PublishStatus = {[SchemaName]}.KWName(p.PublishStatusID),
       p.SourcePlaybooksID, p.StorePlaybooksID, p.PreviousVersionID,
       p.PublisherOrganisationsID, Publisher = po.oName, p.IsCustomised, p.IsReadOnly,
       p.SubmittedDate, p.SubmittedBy, p.ReviewedDate, p.ReviewedBy, p.ReviewReason, p.PublishedDate, p.Price, p.Currency,
       p.DueDate, p.IsLive, IsSample = ISNULL(p.IsSample, 0), p.StartedDate, p.CompletedDate, p.ScorePct, RiskLevel = {[SchemaName]}.KWName(p.RiskLevelID),
       Questions = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID AND q.IsIncluded = 1),
       Rules     = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Rules r WHERE r.PlaybooksID = p.PlaybooksID AND r.IsIncluded = 1),
       PlaybookKind = ISNULL(p.PlaybookKind, 'Assessment'), p.RunMode,  -- 2.2: a course or form people take one by one (RunMode PerPerson)
       p.Notes, p.Notes_History, p.Created, p.CreatedBy, p.Modified, p.ModifiedBy
FROM   {[SchemaName]}.Playbooks p
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = p.OrganisationsID
LEFT JOIN {[SchemaName]}.Organisations po ON po.OrganisationsID = p.PublisherOrganisationsID;
