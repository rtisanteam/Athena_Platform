-- Code: View  Portal_Session_Responses  v1.0  The answers given in the sessions the signed-in person may see (Portal_Sessions)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Session_Responses AS
-- QwikWins stage 2: what was answered, so a session can be carried on where it was left (and an administrator can see it).
SELECT r.Workbook_SessionsID, r.Playbooks_QuestionsID, r.Playbooks_AnswersID, r.ResponseRank, r.ValueText, r.ValueNumber, r.ValueDate, r.AnsweredDate
FROM   {[SchemaName]}.Workbook_Responses r
JOIN   {[SchemaName]}.Portal_Sessions s ON s.Workbook_SessionsID = r.Workbook_SessionsID;
