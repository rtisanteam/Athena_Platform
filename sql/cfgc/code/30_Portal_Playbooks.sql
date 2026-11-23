-- Code: View  Portal_Playbooks  v1.0  The playbooks the signed-in organisation may see: its Library and Workbooks, the Store, its submissions
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks AS
-- What each organisation sees:
--   its own Library playbooks and Workbooks;
--   every Store entry that is Published, On hold, Superseded or Coming soon (the Store's shop window);
--   the Store entries it submitted (any status: its submissions and their decisions);
--   the Store's own organisation (Store_OwnerID): every Store entry, to review submissions.
-- With flags for the screens: IsMine, IsPublisher, IsStoreOwner, InMyLibrary (this Store entry is already downloaded),
-- NewerVersionID (a workbook: a newer Library version it could move to while unstarted).
SELECT v.*,
       IsMine       = CAST(CASE WHEN v.OrganisationsID = s.OrgID THEN 1 ELSE 0 END AS bit),
       IsPublisher  = CAST(CASE WHEN v.PublisherOrganisationsID = s.OrgID THEN 1 ELSE 0 END AS bit),
       IsStoreOwner = CAST(CASE WHEN s.StoreOwner = s.OrgID THEN 1 ELSE 0 END AS bit),
       InMyLibrary  = CAST(CASE WHEN v.Level = 'Store' AND EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks l
                                WHERE l.OrganisationsID = s.OrgID AND l.StorePlaybooksID = v.PlaybooksID AND l.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library')
                                AND ISNULL(l.PublishStatusID, '') <> {[SchemaName]}.KW('PublishStatus', 'Retired')) THEN 1 ELSE 0 END AS bit),
       NewerVersionID = CASE WHEN v.Level = 'Workbook' AND v.StartedDate IS NULL THEN
                            (SELECT TOP 1 n.PlaybooksID FROM {[SchemaName]}.Playbooks n
                             WHERE n.OrganisationsID = v.OrganisationsID AND n.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') AND n.ShortName = v.ShortName
                             AND (n.VersionMajor > v.VersionMajor OR (n.VersionMajor = v.VersionMajor AND n.VersionMinor > v.VersionMinor))
                             AND ISNULL(n.PublishStatusID, '') NOT IN ({[SchemaName]}.KW('PublishStatus', 'Retired'), {[SchemaName]}.KW('PublishStatus', 'Draft'))
                             ORDER BY n.VersionMajor DESC, n.VersionMinor DESC) END
FROM   {[SchemaName]}.Playbooks_View v
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)), StoreOwner = {[SchemaName]}.Store_OwnerID()) s
WHERE  s.OrgID IS NOT NULL
AND   (v.OrganisationsID = s.OrgID AND v.Level IN ('Library', 'Workbook')
    OR v.Level = 'Store' AND (v.PublishStatus IN ('Published', 'OnHold', 'Superseded') OR v.PlaybookType = 'ComingSoon' AND v.PublishStatus = 'Published'
                              OR v.PublisherOrganisationsID = s.OrgID OR s.StoreOwner = s.OrgID));
