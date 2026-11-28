-- Code: View  Data_Validation_View  v1.0  Each data set's check results by rule (DHS_LogValidation), with its organisation
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
---------------------------------------------------------------------------------------------- the latest validation run
CREATE OR ALTER VIEW {[SchemaName]}.Data_Validation_View AS
--[1.0  11/11/26  Rab / Claude  the latest Build run of each data set, with the latest Load]
WITH runs AS (
    SELECT ReportType, RunID, ProcessDate,
           ROW_NUMBER() OVER (PARTITION BY ReportType ORDER BY ProcessDate DESC, ID DESC) AS n
    FROM   {[SchemaName]}.DHS_LogValidation WHERE Step IN ('Rule', 'Summary')
), lastRun AS (
    SELECT ReportType, RunID, MAX(ProcessDate) AS ProcessDate FROM runs WHERE n = 1 GROUP BY ReportType, RunID
), lastLoad AS (
    SELECT ReportType, RowsCounted, ProcessDate,
           ROW_NUMBER() OVER (PARTITION BY ReportType ORDER BY ProcessDate DESC, ID DESC) AS n
    FROM   {[SchemaName]}.DHS_LogValidation WHERE Step = 'Load'
)
SELECT s.OrganisationsID, s.Organisation, s.ReportType, s.SourceTable, r.RunID, r.ProcessDate,
       l.Step, l.RuleCode, l.RuleName, l.OnDetection, l.RowsCounted, l.Comments,
       SortOrder = CASE l.Step WHEN 'Summary' THEN CASE l.RuleCode WHEN 'Checked' THEN 1 WHEN 'Rejected' THEN 2 WHEN 'Warned' THEN 3 ELSE 4 END ELSE 10 END,
       RowsLoaded = ld.RowsCounted, LoadedDate = ld.ProcessDate
FROM   {[SchemaName]}.Data_Sources_View s
JOIN   lastRun r ON r.ReportType = s.ReportType
JOIN   {[SchemaName]}.DHS_LogValidation l ON l.RunID = r.RunID AND l.ReportType = r.ReportType
LEFT JOIN lastLoad ld ON ld.ReportType = s.ReportType AND ld.n = 1;
