-- Code: View  Portal_Form_Questions  v1.0  The forms builder: a playbook's questions with everything the builder sets
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Form_Questions AS
-- QwikWins stage 3: the signed-in organisation's own playbooks only (the builder changes its Library). Options and
-- dimensions: Portal_Form_Options, Portal_Form_Dimensions.
SELECT q.Playbooks_QuestionsID, q.PlaybooksID, q.QuestionKey, q.SectionName, q.DisplayOrder, q.QuestionNumber, q.Title, q.QuestionFormal, q.Question,
       q.Guidance, QuestionType = ISNULL(q.QuestionType, 'Choice'), q.DimensionKey, IsRequired = CAST(ISNULL(q.IsRequired, 0) AS bit),
       PageBreak = CAST(ISNULL(q.PageBreak, 0) AS bit), q.ShowWhen, q.MaxAttempts, q.IsIncluded, q.ChangedInVersion,
       Options = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Answers a WHERE a.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND a.IsIncluded = 1)
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = q.PlaybooksID
WHERE  p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
