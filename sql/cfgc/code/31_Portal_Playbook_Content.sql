-- Code: View  Portal_Playbook_Content  v1.4  A visible playbook's questions, answers and answer data, one row per answer data item (or answer, or question)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbook_Content AS
-- for the playbook pages: each question, its answers in order, and what each answer asks for next. Only playbooks the
-- signed-in organisation may see (Portal_Playbooks).
SELECT q.PlaybooksID, q.Playbooks_QuestionsID, q.QuestionKey, q.SectionName, q.DisplayOrder, q.QuestionNumber, QuestionTitle = q.Title, q.QuestionFormal, q.Question,
       q.Guidance, RequirementBasis = rb.kDescription, q.RequirementText, q.WhyItMatters, q.Weighting, Impact = {[SchemaName]}.KWName(q.ImpactID), q.RiskStatement,
       q.ResponsibleGroup, q.AccountableGroup, q.ConsultedGroup, q.InformedGroup,
       QuestionIncluded = q.IsIncluded, q.ExclusionReason, QuestionChangedIn = q.ChangedInVersion,
       a.Playbooks_AnswersID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer, AnswerDescription = a.Description,
       AnswerScore = a.Score, AnswerRisk = {[SchemaName]}.KWName(a.RiskLevelID), AnswerIncluded = a.IsIncluded, AnswerChangedIn = a.ChangedInVersion,
       d.Playbooks_AnswerDataID, d.DataKey, d.DataOrder, d.Prompt, DataName = d.Name, ResponseType = {[SchemaName]}.KWName(d.ResponseTypeID),
       d.IsRequired, d.HelpText, d.LinkUrl, d.Options, DataIncluded = d.IsIncluded, DataChangedIn = d.ChangedInVersion,
       Rules = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Rules r WHERE r.Playbooks_AnswerDataID = d.Playbooks_AnswerDataID AND r.IsIncluded = 1),
       -- a workbook: what has been given (v1.3)
       ChosenAnswerID = q.AnswersID, q.Comment, QuestionAnsweredBy = q.AnsweredBy, QuestionAnsweredDate = q.AnsweredDate, QuestionScore = q.Score,
       ResponseStatus = {[SchemaName]}.KWName(q.ResponseStatusID),
       d.DataSetKind, d.ValueText, d.ValueNumber, d.ValueDate, d.UploadID, d.StorageURI, DataAnsweredBy = d.AnsweredBy, DataAnsweredDate = d.AnsweredDate
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Portal_Playbooks p ON p.PlaybooksID = q.PlaybooksID
LEFT JOIN {[SchemaName]}.Keywords rb ON rb.KeywordsID = q.RequirementBasisID
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_QuestionsID = q.Playbooks_QuestionsID
LEFT JOIN {[SchemaName]}.Playbooks_AnswerData d ON d.Playbooks_AnswersID = a.Playbooks_AnswersID;
