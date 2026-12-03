-- Code: View  Portal_Workbook_Report_Questions  v1.0  A workbook's questions with their status, for the executive summary's drill-down into an area
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Report_Questions AS
-- Rab, 2 Dec 2026: "the drill down into the area show the summary of what is done, not done etc". One row per included
-- question of each workbook the signed-in organisation may see: its status (Met, Partly met, Not met, Not applicable,
-- Proposed, Not answered), the answer, its risk, what is missing (the answer's first text item), a planned date and who.
SELECT q.PlaybooksID, q.Playbooks_QuestionsID, Section = ISNULL(q.SectionName, N''), q.DisplayOrder, q.QuestionNumber,
       Title = COALESCE(q.Title, q.Question, q.QuestionFormal),
       Status = CASE WHEN q.ProposedFrom IS NOT NULL THEN 'Proposed'
                     WHEN q.AnswersID IS NULL THEN 'Not answered'
                     WHEN q.Score IS NULL THEN 'Not applicable'
                     WHEN q.Score >= 100 THEN 'Met'
                     WHEN q.Score > 0 THEN 'Partly met'
                     ELSE 'Not met' END,
       StatusOrder = CASE WHEN q.AnswersID IS NOT NULL AND q.ProposedFrom IS NULL AND q.Score = 0 THEN 1
                          WHEN q.ProposedFrom IS NULL AND q.Score > 0 AND q.Score < 100 THEN 2
                          WHEN q.AnswersID IS NULL THEN 3 WHEN q.ProposedFrom IS NOT NULL THEN 4
                          WHEN q.Score IS NULL THEN 6 ELSE 5 END,
       Answer = a.AnswerFormal, q.Score, RiskLevel = {[SchemaName]}.KWName(q.RiskLevelID),
       Detail = (SELECT TOP 1 d.ValueText FROM {[SchemaName]}.Playbooks_AnswerData d
                 WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueText IS NOT NULL AND {[SchemaName]}.KWName(d.ResponseTypeID) IN ('TextLong', 'Text')
                 ORDER BY CASE WHEN {[SchemaName]}.KWName(d.ResponseTypeID) = 'TextLong' THEN 0 ELSE 1 END, d.DataOrder),
       Figure = (SELECT TOP 1 d.ValueNumber FROM {[SchemaName]}.Playbooks_AnswerData d WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueNumber IS NOT NULL ORDER BY d.DataOrder),
       PlannedDate = (SELECT TOP 1 d.ValueDate FROM {[SchemaName]}.Playbooks_AnswerData d WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueDate IS NOT NULL ORDER BY d.DataOrder),
       Evidence = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_AnswerData d WHERE d.Playbooks_AnswersID = q.AnswersID AND (d.StorageURI IS NOT NULL OR d.UploadID IS NOT NULL)),
       q.ResponsibleGroup, q.AnsweredBy, q.AnsweredDate
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Portal_Playbooks p ON p.PlaybooksID = q.PlaybooksID AND p.Level = 'Workbook'
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = q.AnswersID
WHERE  q.IsIncluded = 1;
