-- Code: View  Portal_Workbook_Report  v1.1  A workbook's results for the executive summary: answered, met, partly met, not met, achieved, risks
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Report AS
-- One row per workbook the signed-in organisation may see (Portal_Playbooks). Counts are of included questions; a proposed
-- answer (Workbook_Prefill) is not counted until confirmed. Achieved = the scores of the answers / 100 per question that
-- can score (not Not applicable): an unanswered question counts as not in place. Rag: Green 80%+, Amber 50%+, else Red.
-- Rab, 1 Dec 2026: "add the static reports with the exec radar diagram" (the executive summary on the restructured engine).
SELECT p.PlaybooksID, p.OrganisationsID, Organisation = p.Organisation, WorkbookName = COALESCE(p.Title, p.ShortName), p.ShortName,
       Standard = COALESCE(p.StandardName, p.ShortName), p.Version, p.DueDate, p.StartedDate, p.CompletedDate, p.IsSample,
       Questions = s.Questions, Answered = s.Answered, Proposed = s.Proposed, Met = s.Met, PartlyMet = s.PartlyMet, NotMet = s.NotMet,
       NotApplicable = s.NotApplicable, Missing = s.Questions - s.Answered,
       AchievedPct = CAST(CASE WHEN s.Scorable = 0 THEN 0 ELSE s.ScoreSum / s.Scorable END AS decimal(5,1)),
       CompletePct = CAST(CASE WHEN s.Questions = 0 THEN 0 ELSE 100.0 * s.Answered / s.Questions END AS decimal(5,1)),
       CriticalRisks = s.CriticalRisks, HighRisks = s.HighRisks, MediumRisks = s.MediumRisks,
       Rag = CASE WHEN s.Scorable = 0 THEN 'Red' WHEN s.ScoreSum / s.Scorable >= 80 THEN 'Green' WHEN s.ScoreSum / s.Scorable >= 50 THEN 'Amber' ELSE 'Red' END
FROM   {[SchemaName]}.Portal_Playbooks p
CROSS APPLY (
    SELECT Questions     = COUNT(*),
           Answered      = SUM(CASE WHEN q.AnswersID IS NOT NULL AND q.ProposedFrom IS NULL THEN 1 ELSE 0 END),
           Proposed      = SUM(CASE WHEN q.ProposedFrom IS NOT NULL THEN 1 ELSE 0 END),
           Met           = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.Score >= 100 THEN 1 ELSE 0 END),
           PartlyMet     = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.Score > 0 AND q.Score < 100 THEN 1 ELSE 0 END),
           NotMet        = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score = 0 THEN 1 ELSE 0 END),
           NotApplicable = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score IS NULL THEN 1 ELSE 0 END),
           Scorable      = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score IS NULL THEN 0 ELSE 1 END),
           ScoreSum      = CAST(SUM(CASE WHEN q.ProposedFrom IS NULL THEN ISNULL(q.Score, 0) ELSE 0 END) AS decimal(12,2)),
           CriticalRisks = SUM(CASE WHEN q.ProposedFrom IS NULL AND {[SchemaName]}.KWName(q.RiskLevelID) = 'Critical' THEN 1 ELSE 0 END),
           HighRisks     = SUM(CASE WHEN q.ProposedFrom IS NULL AND {[SchemaName]}.KWName(q.RiskLevelID) = 'High' THEN 1 ELSE 0 END),
           MediumRisks   = SUM(CASE WHEN q.ProposedFrom IS NULL AND {[SchemaName]}.KWName(q.RiskLevelID) = 'Medium' THEN 1 ELSE 0 END)
    FROM   {[SchemaName]}.Playbooks_Questions q
    WHERE  q.PlaybooksID = p.PlaybooksID AND q.IsIncluded = 1) s
WHERE  p.Level = 'Workbook';
