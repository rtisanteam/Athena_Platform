-- Code: View  Portal_Session_Answers  v1.0  Every answer in the sessions the signed-in person may see, in words, with its question (All answers, Excel download)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Session_Answers AS
-- Rab, 6 Dec 2026: "as admin how can i see all the answers to the form" - one row per answer given: the question (its
-- number, title and wording, in order), and the answer in words (a choice: its wording; a ranking: one row per option
-- with its rank; a value typed: the text, number or date). Who may see which sessions is Portal_Sessions' rule: a
-- person their own, an administrator everyone's in the organisation and below it.
SELECT r.Workbook_SessionsID, s.PlaybooksID, q.Playbooks_QuestionsID, q.QuestionKey, q.QuestionNumber, q.Title,
       Question = COALESCE(NULLIF(q.Question, ''), q.QuestionFormal), QuestionType = ISNULL(q.QuestionType, 'Choice'),
       QuestionOrder = q.DisplayOrder, q.SectionName, r.ResponseRank,
       Answer = COALESCE(NULLIF(a.Answer, ''), a.AnswerFormal), AnswerOrder = a.AnswerOrder, a.Score,
       r.ValueText, r.ValueNumber, r.ValueDate, r.AnsweredDate
FROM   {[SchemaName]}.Workbook_Responses r
JOIN   {[SchemaName]}.Portal_Sessions s ON s.Workbook_SessionsID = r.Workbook_SessionsID
JOIN   {[SchemaName]}.Playbooks_Questions q ON q.Playbooks_QuestionsID = r.Playbooks_QuestionsID
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = r.Playbooks_AnswersID;
