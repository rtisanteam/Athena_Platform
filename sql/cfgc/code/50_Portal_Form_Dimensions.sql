-- Code: View  Portal_Form_Dimensions  v1.0  The forms builder: what a playbook measures (e.g. the blockers), with its score formula and bands
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Form_Dimensions AS
-- QwikWins stage 3: the signed-in organisation's own playbooks only. Questions = how many count towards it.
SELECT d.PlaybooksID, d.DimensionKey, d.DimensionSet, d.Name, d.ShortName, d.DisplayOrder, d.Description, d.Guidance, d.ScoreFormula, d.MaxScore, d.Bands,
       d.Colour, d.IsIncluded, d.ChangedInVersion,
       Questions = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions q WHERE q.PlaybooksID = d.PlaybooksID AND q.DimensionKey = d.DimensionKey AND q.IsIncluded = 1)
FROM   {[SchemaName]}.Playbooks_Dimensions d
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = d.PlaybooksID
WHERE  p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
