-- Code: View  Portal_Workbook_Timeline  v1.0  A workbook as a timeline (the Gantt): each step's status, dates and team
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Timeline AS
-- Rab, 3 Dec 2026 ("be creative ... apps, like a Gantt chart"; the CHAS End-to-End Delivery playbook). Any workbook whose
-- answers ask for dates keyed START_..., FINISH_... (an activity: a bar) or DECIDED_... (a decision: a milestone) has a
-- timeline: one row per included question, in order, with the dates given for the answer chosen. Status from the answer:
-- Done (scores in full), In progress (part), Declined (nothing, high risk), Waiting (a decision not made yet), Not started
-- (nothing), Not needed (no score),
-- Not answered. HasMilestone: the question is a decision (its answers ask for a DECIDED_ date). The organisation's own
-- workbooks only (Portal_Playbooks).
SELECT p.PlaybooksID, q.Playbooks_QuestionsID, q.SectionName, q.DisplayOrder, q.QuestionNumber, q.Title, q.ResponsibleGroup,
       Answer = a.AnswerFormal,
       Status = CASE WHEN q.AnswersID IS NULL OR q.ProposedFrom IS NOT NULL THEN 'Not answered'
                     WHEN a.Score IS NULL THEN 'Not needed'
                     WHEN a.Score >= 100 THEN 'Done'
                     WHEN a.Score > 0 THEN 'In progress'
                     WHEN {[SchemaName]}.KWName(a.RiskLevelID) IN ('High', 'Critical') THEN 'Declined'
                     WHEN EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks_AnswerData w WHERE w.Playbooks_AnswersID = q.AnswersID AND w.DataKey LIKE 'DECIDED[_]%') THEN 'Waiting'
                     ELSE 'Not started' END,
       StartDate     = d.StartDate,
       FinishDate    = d.FinishDate,
       MilestoneDate = d.MilestoneDate,
       HasMilestone  = CAST(CASE WHEN EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks_AnswerData x JOIN {[SchemaName]}.Playbooks_Answers xa ON xa.Playbooks_AnswersID = x.Playbooks_AnswersID
                                              WHERE xa.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.DataKey LIKE 'DECIDED[_]%') THEN 1 ELSE 0 END AS bit)
FROM   {[SchemaName]}.Portal_Playbooks p
JOIN   {[SchemaName]}.Playbooks_Questions q ON q.PlaybooksID = p.PlaybooksID AND q.IsIncluded = 1
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = q.AnswersID
OUTER APPLY (SELECT StartDate     = MAX(CASE WHEN v.DataKey LIKE 'START[_]%' THEN v.ValueDate END),
                    FinishDate    = MAX(CASE WHEN v.DataKey LIKE 'FINISH[_]%' THEN v.ValueDate END),
                    MilestoneDate = MAX(CASE WHEN v.DataKey LIKE 'DECIDED[_]%' THEN v.ValueDate END)
             FROM   {[SchemaName]}.Playbooks_AnswerData v
             WHERE  v.Playbooks_AnswersID = q.AnswersID AND q.ProposedFrom IS NULL) d
WHERE  p.Level = 'Workbook'
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks_AnswerData t WHERE t.PlaybooksID = p.PlaybooksID
               AND (t.DataKey LIKE 'START[_]%' OR t.DataKey LIKE 'FINISH[_]%' OR t.DataKey LIKE 'DECIDED[_]%'));
