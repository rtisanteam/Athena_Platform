-- Code: View  Portal_My_Actions  v1.0  The questions the signed-in person's groups are responsible or accountable for, in the organisation's live workbooks
CREATE OR ALTER VIEW {[SchemaName]}.Portal_My_Actions AS
-- Rab, 4 Dec 2026: "a 'user' who is not an admin ... see the simple, relevant and easy-to-understand actionable items
-- they need to address". Each included question of the organisation's workbooks (answered once per workbook: not the
-- QwikWins courses people take one by one; not completed) whose Responsible or Accountable group the person is a member
-- of as R or A (Groups_Members.gmRACI; someone only Consulted or Informed in a group gets no actions from it). MyPart: Responsible (it is theirs to answer) or Accountable (they see it is done). Status in plain
-- words; NeedsAction: not answered, proposed and waiting to be confirmed, or not fully in place. DueDate: the earliest
-- date the answer gives for it (a due, planned or finish date), else the workbook's due date.
WITH s AS (SELECT Me = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20)), OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))),
     mine AS (SELECT DISTINCT g.gName FROM {[SchemaName]}.Groups_Members m JOIN {[SchemaName]}.Groups g ON g.GroupsID = m.GroupsID CROSS JOIN s
              WHERE m.UsersID = s.Me AND g.OrganisationsID = s.OrgID AND ISNULL(m.gmRACI, 'R') IN ('R', 'A'))
SELECT p.PlaybooksID, Workbook = p.DisplayName, p.StandardName, WorkbookDue = p.DueDate, p.IsSample,
       q.Playbooks_QuestionsID, q.SectionName, q.DisplayOrder, q.QuestionNumber, q.Title, q.QuestionFormal, q.Question, q.WhyItMatters, q.Guidance,
       q.ResponsibleGroup, q.AccountableGroup,
       MyPart = CASE WHEN EXISTS (SELECT 1 FROM mine WHERE mine.gName = q.ResponsibleGroup) THEN 'Responsible' ELSE 'Accountable' END,
       Status = CASE WHEN q.ProposedFrom IS NOT NULL THEN 'To confirm'
                     WHEN q.AnswersID IS NULL THEN 'To do'
                     WHEN a.Score IS NULL THEN 'Not applicable'
                     WHEN a.Score >= 100 THEN 'Done'
                     WHEN a.Score > 0 THEN 'Partly in place'
                     ELSE 'Not in place' END,
       NeedsAction = CAST(CASE WHEN q.ProposedFrom IS NOT NULL OR q.AnswersID IS NULL OR (a.Score IS NOT NULL AND a.Score < 100) THEN 1 ELSE 0 END AS bit),
       Answer = a.AnswerFormal, q.AnsweredBy, q.AnsweredDate, RiskLevel = {[SchemaName]}.KWName(q.RiskLevelID),
       DueDate = COALESCE((SELECT MIN(d.ValueDate) FROM {[SchemaName]}.Playbooks_AnswerData d
                           WHERE d.Playbooks_AnswersID = q.AnswersID AND d.ValueDate IS NOT NULL
                           AND (d.DataKey LIKE 'DUE%' OR d.DataKey LIKE 'FINISH[_]%' OR d.DataKey LIKE 'DECIDED[_]%' OR d.Prompt LIKE '%due%' OR d.Prompt LIKE '%planned%')), p.DueDate)
FROM   {[SchemaName]}.Portal_Playbooks p
JOIN   {[SchemaName]}.Playbooks_Questions q ON q.PlaybooksID = p.PlaybooksID AND q.IsIncluded = 1
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = q.AnswersID
WHERE  p.Level = 'Workbook' AND p.IsMine = 1 AND ISNULL(p.RunMode, '') <> 'PerPerson' AND p.CompletedDate IS NULL
AND    EXISTS (SELECT 1 FROM mine WHERE mine.gName IN (q.ResponsibleGroup, q.AccountableGroup));

