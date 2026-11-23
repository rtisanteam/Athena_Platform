-- Code: View  Playbooks_Usage  v1.0  For each Store entry: who downloaded it, and how many workbooks each organisation has run with it
CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_Usage AS
-- one row per Store entry and downloading organisation (no row = nobody yet). Read from the Library copies and workbooks
-- that carry the Store entry's ID (StorePlaybooksID, kept through every copy, Configure or Customise): no counters.
-- Shows who and how many, never answers or results.
SELECT s.PlaybooksID AS StorePlaybooksID, s.ShortName, Version = CONCAT(s.VersionMajor, '.', s.VersionMinor),
       s.PublisherOrganisationsID, Publisher = po.oName,
       l.OrganisationsID, Organisation = o.oName,
       Downloads      = COUNT(DISTINCT l.PlaybooksID),
       FirstDownload  = MIN(l.Created),
       LastDownload   = MAX(l.Created),
       Customised     = MAX(CAST(l.IsCustomised AS int)),
       InUse          = MAX(CASE WHEN ISNULL({[SchemaName]}.KWName(l.PublishStatusID), '') <> 'Retired' THEN 1 ELSE 0 END),
       Workbooks      = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks w
                         WHERE w.StorePlaybooksID = s.PlaybooksID AND w.OrganisationsID = l.OrganisationsID AND w.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook'))
FROM   {[SchemaName]}.Playbooks s
JOIN   {[SchemaName]}.Playbooks l ON l.StorePlaybooksID = s.PlaybooksID AND l.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library')
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = l.OrganisationsID
LEFT JOIN {[SchemaName]}.Organisations po ON po.OrganisationsID = s.PublisherOrganisationsID
WHERE  s.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Store')
GROUP  BY s.PlaybooksID, s.ShortName, s.VersionMajor, s.VersionMinor, s.PublisherOrganisationsID, po.oName, l.OrganisationsID, o.oName;
