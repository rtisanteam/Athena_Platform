-- Code: View  Portal_Session_Questions  v1.1  The steps of a course or form as the person taking it sees them (no scores)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Session_Questions AS
-- 1.1: also a workbook of an organisation above the person's (offered to the organisations below it, as Portal_Journeys).
-- QwikWins stage 2: the form runner's questions, for the organisation's PerPerson workbooks. Nothing that gives a score
-- or band away: those stay in the playbook. PageBreak: a new page starts here.
SELECT q.Playbooks_QuestionsID, q.PlaybooksID, q.QuestionKey, q.SectionName, q.DisplayOrder, q.QuestionNumber, q.Title,
       q.QuestionFormal, q.Question, q.Guidance, QuestionType = ISNULL(q.QuestionType, 'Choice'),
       IsRequired = CAST(ISNULL(q.IsRequired, 0) AS bit), PageBreak = CAST(ISNULL(q.PageBreak, 0) AS bit), q.ShowWhen, q.DimensionKey
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = q.PlaybooksID
WHERE  q.IsIncluded = 1 AND p.RunMode = 'PerPerson'
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(p.OrganisationsID) d WHERE d.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)));
