-- Code: View  Portal_Session_Results  v1.0  A submitted session's score per dimension, with the dimension and what the answer says
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Session_Results AS
-- QwikWins stage 2: the personal summary (a radar of the dimensions, then each one's score, band, pattern and strategy).
-- Feedback and Advice come from the answer that set the result (the one ranked first, or chosen); the dimension's own
-- Description and Guidance are its summary and helpful response. Only sessions the person may see (Portal_Sessions).
SELECT r.Workbook_SessionsID, r.DimensionKey, d.Name, ShortName = COALESCE(d.ShortName, d.Name), d.DimensionSet, d.DisplayOrder,
       d.MaxScore, d.Colour, DimensionSummary = d.Description, DimensionGuidance = d.Guidance,
       r.Score, r.Band, r.Questions, r.ScoredDate, Tendency = a.Description, a.Feedback, a.Advice
FROM   {[SchemaName]}.Workbook_Results r
JOIN   {[SchemaName]}.Portal_Sessions s ON s.Workbook_SessionsID = r.Workbook_SessionsID
JOIN   {[SchemaName]}.Playbooks_Dimensions d ON d.PlaybooksID = s.PlaybooksID AND d.DimensionKey = r.DimensionKey
LEFT JOIN {[SchemaName]}.Playbooks_Answers a ON a.Playbooks_AnswersID = r.Playbooks_AnswersID;
