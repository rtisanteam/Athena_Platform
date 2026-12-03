-- Code: View  Portal_Session_Options  v1.1  The options a course or form question offers, as the person taking it sees them (no scores)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Session_Options AS
-- 1.1: also a workbook of an organisation above the person's (offered to the organisations below it, as Portal_Journeys).
-- QwikWins stage 2: each question's options in order, for the form runner. No score, band, feedback or advice: the
-- person sees those only in their summary, after submitting.
SELECT a.Playbooks_AnswersID, a.Playbooks_QuestionsID, a.PlaybooksID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer
FROM   {[SchemaName]}.Playbooks_Answers a
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = a.PlaybooksID
WHERE  a.IsIncluded = 1 AND p.RunMode = 'PerPerson'
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(p.OrganisationsID) d WHERE d.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)));
