-- Code: View  Portal_Form_Options  v1.0  The forms builder: each question's options with their score, band and texts
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Form_Options AS
-- QwikWins stage 3: the signed-in organisation's own playbooks only. Description is the option's tendency (e.g.
-- "Emerging: ..."), Feedback what it says about the person (the pattern), Advice what to do (the strategy).
SELECT a.Playbooks_AnswersID, a.Playbooks_QuestionsID, a.PlaybooksID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer, a.Description, a.Score,
       a.Band, a.Feedback, a.Advice, a.NextStepKey, a.SelectWhen, a.IsIncluded, a.ChangedInVersion
FROM   {[SchemaName]}.Playbooks_Answers a
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = a.PlaybooksID
WHERE  p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
