-- Code: View  Portal_Form_Summaries  v1.0  The chart designer: a playbook's summaries and their layouts (the organisation's own playbooks)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Form_Summaries AS
-- QwikWins stage 4: what the designer edits (Form_Design SUMMARYSAVE). Layout is the items as JSON.
SELECT s.PlaybooksID, s.SummaryKey, s.Name, s.Audience, s.DisplayOrder, s.IsDefault, s.Layout, s.IsIncluded, s.ChangedInVersion, s.Modified, s.ModifiedBy
FROM   {[SchemaName]}.Playbooks_Summaries s
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = s.PlaybooksID
WHERE  p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
