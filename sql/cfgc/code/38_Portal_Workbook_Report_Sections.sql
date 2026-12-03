-- Code: View  Portal_Workbook_Report_Sections  v1.0  A workbook's results by section (the executive summary's radar and area table)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Report_Sections AS
-- One row per section of each workbook the signed-in organisation may see, measured as Portal_Workbook_Report.
SELECT q.PlaybooksID, Section = ISNULL(q.SectionName, N''), SectionOrder = MIN(q.DisplayOrder),
       Questions     = COUNT(*),
       Answered      = SUM(CASE WHEN q.AnswersID IS NOT NULL AND q.ProposedFrom IS NULL THEN 1 ELSE 0 END),
       Met           = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.Score >= 100 THEN 1 ELSE 0 END),
       PartlyMet     = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.Score > 0 AND q.Score < 100 THEN 1 ELSE 0 END),
       NotMet        = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score = 0 THEN 1 ELSE 0 END),
       NotApplicable = SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score IS NULL THEN 1 ELSE 0 END),
       Missing       = SUM(CASE WHEN q.AnswersID IS NULL OR q.ProposedFrom IS NOT NULL THEN 1 ELSE 0 END),
       AchievedPct   = CAST(CASE WHEN SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score IS NULL THEN 0 ELSE 1 END) = 0 THEN 0
                             ELSE SUM(CASE WHEN q.ProposedFrom IS NULL THEN ISNULL(q.Score, 0) ELSE 0 END)
                                  / SUM(CASE WHEN q.ProposedFrom IS NULL AND q.AnswersID IS NOT NULL AND q.Score IS NULL THEN 0 ELSE 1 END) END AS decimal(5,1))
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Portal_Playbooks p ON p.PlaybooksID = q.PlaybooksID AND p.Level = 'Workbook'
WHERE  q.IsIncluded = 1
GROUP  BY q.PlaybooksID, ISNULL(q.SectionName, N'');
