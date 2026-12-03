-- Code: View  Portal_Journey_Summaries  v1.0  The summaries of the courses and apps the signed-in person can take (as Portal_Journeys)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Journey_Summaries AS
-- QwikWins stage 4: the layout a personal summary (or, for administrators, the group summary) is drawn with. A workbook
-- of the person's organisation or one above it; included summaries only.
SELECT s.PlaybooksID, s.SummaryKey, s.Name, s.Audience, s.DisplayOrder, s.IsDefault, s.Layout
FROM   {[SchemaName]}.Playbooks_Summaries s
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = s.PlaybooksID
WHERE  s.IsIncluded = 1 AND p.RunMode = 'PerPerson'
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(p.OrganisationsID) d WHERE d.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)));
