-- Code: View  Portal_Workbook_Report_Risks  v1.0  A workbook's risks in plain words (the executive summary): answers rated Critical, High or Medium
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Report_Risks AS
-- One row per confirmed answer carrying a Critical, High or Medium risk, with what is missing (the answer's first text
-- item, e.g. the gap described), in each workbook the signed-in organisation may see.
SELECT q.PlaybooksID, q.Playbooks_QuestionsID, q.QuestionNumber, Title = COALESCE(q.Title, q.Question, q.QuestionFormal), Section = q.SectionName,
       q.DisplayOrder, RiskLevel = {[SchemaName]}.KWName(q.RiskLevelID),
       RiskOrder = CASE {[SchemaName]}.KWName(q.RiskLevelID) WHEN 'Critical' THEN 1 WHEN 'High' THEN 2 ELSE 3 END,
       RiskStatement = COALESCE(q.RiskStatement, q.WhyItMatters), Answer = a.AnswerFormal, q.ResponsibleGroup,
       Gap = (SELECT TOP 1 d.ValueText FROM {[SchemaName]}.Playbooks_AnswerData d
              WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueText IS NOT NULL AND {[SchemaName]}.KWName(d.ResponseTypeID) IN ('TextLong', 'Text')
              ORDER BY d.DataOrder),
       DueDate = (SELECT TOP 1 d.ValueDate FROM {[SchemaName]}.Playbooks_AnswerData d WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueDate IS NOT NULL ORDER BY d.DataOrder)
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Portal_Playbooks p ON p.PlaybooksID = q.PlaybooksID AND p.Level = 'Workbook'
JOIN   {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = q.AnswersID
WHERE  q.IsIncluded = 1 AND q.ProposedFrom IS NULL AND {[SchemaName]}.KWName(q.RiskLevelID) IN ('Critical', 'High', 'Medium');
