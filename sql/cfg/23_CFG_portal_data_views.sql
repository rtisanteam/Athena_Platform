/*  23_CFG_portal_data_views.sql  (CFGC 6.11.11.003 - the Data Harvester in the portal, read only)

    What a client's workbook shows of its data in the Data Harvester:
        CFG.Data_Sources_View          which data set belongs to which organisation (for now by name: Nova Forge -> Nova_Forge_AR)
        CFG.Portal_Data_Validation     the latest validation run for the signed-in organisation: counts by rule, the summary, rows loaded
        CFG.Portal_Data_Columns        the columns of the client's file and the field each is mapped to
        CFG.Portal_Data_Rows           the raw rows with their validation result (all clients' raw views, filtered to the organisation)
        CFG.Data_Rows_View_Build       rebuilds Data_Rows_View from every DHS_AData_Raw_View_* (run after a new data set is added)
    The portal reads only the Portal_ views. Safe to run again.
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- which data set is whose
CREATE OR ALTER VIEW CFG.Data_Sources_View AS
--[1.0  11/11/26  Rab / Claude  CFGC demo: an organisation's data sets are those whose ReportType starts with its name]
SELECT o.OrganisationsID, o.oName AS Organisation, d.ReportOwner, d.ReportType, d.SourceTable
FROM   CFG.Organisations o
JOIN  (SELECT DISTINCT ReportOwner, ReportType, SourceTable FROM CFG.DHS_LogValidation) d
       ON d.ReportType = CONCAT(REPLACE(o.oName, ' ', '_'), '_AR');
GO

---------------------------------------------------------------------------------------------- the latest validation run
CREATE OR ALTER VIEW CFG.Data_Validation_View AS
--[1.0  11/11/26  Rab / Claude  the latest Build run of each data set, with the latest Load]
WITH runs AS (
    SELECT ReportType, RunID, ProcessDate,
           ROW_NUMBER() OVER (PARTITION BY ReportType ORDER BY ProcessDate DESC, ID DESC) AS n
    FROM   CFG.DHS_LogValidation WHERE Step IN ('Rule', 'Summary')
), lastRun AS (
    SELECT ReportType, RunID, MAX(ProcessDate) AS ProcessDate FROM runs WHERE n = 1 GROUP BY ReportType, RunID
), lastLoad AS (
    SELECT ReportType, RowsCounted, ProcessDate,
           ROW_NUMBER() OVER (PARTITION BY ReportType ORDER BY ProcessDate DESC, ID DESC) AS n
    FROM   CFG.DHS_LogValidation WHERE Step = 'Load'
)
SELECT s.OrganisationsID, s.Organisation, s.ReportType, s.SourceTable, r.RunID, r.ProcessDate,
       l.Step, l.RuleCode, l.RuleName, l.OnDetection, l.RowsCounted, l.Comments,
       SortOrder = CASE l.Step WHEN 'Summary' THEN CASE l.RuleCode WHEN 'Checked' THEN 1 WHEN 'Rejected' THEN 2 WHEN 'Warned' THEN 3 ELSE 4 END ELSE 10 END,
       RowsLoaded = ld.RowsCounted, LoadedDate = ld.ProcessDate
FROM   CFG.Data_Sources_View s
JOIN   lastRun r ON r.ReportType = s.ReportType
JOIN   CFG.DHS_LogValidation l ON l.RunID = r.RunID AND l.ReportType = r.ReportType
LEFT JOIN lastLoad ld ON ld.ReportType = s.ReportType AND ld.n = 1;
GO
CREATE OR ALTER VIEW CFG.Portal_Data_Validation AS
SELECT * FROM CFG.Data_Validation_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- the client's columns
CREATE OR ALTER VIEW CFG.Data_Columns_View AS
--[1.0  11/11/26  Rab / Claude  the column map of each data set]
SELECT s.OrganisationsID, s.ReportType, m.SourceFileName, m.SourceColumnNumber, m.SourceColumnName, m.DHRAWColumnName,
       Field = m.DesiredTitle, FieldType = m.DesiredType, m.ForDataHub
FROM   CFG.Data_Sources_View s
JOIN   CFG.DHS_ConfigDataColumnMap m ON m.ReportOwner = s.ReportOwner AND m.ReportType = s.ReportType;
GO
CREATE OR ALTER VIEW CFG.Portal_Data_Columns AS
SELECT * FROM CFG.Data_Columns_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- the rows
CREATE OR ALTER PROCEDURE CFG.Data_Rows_View_Build AS
--[1.0  11/11/26  Rab / Claude  one view over every raw data view, with the fields the portal shows]
BEGIN
    SET NOCOUNT ON;
    DECLARE @sql nvarchar(max);
    -- each data set's organisation is written into its branch, so a filter on one organisation reads only its own rows
    SELECT @sql = STRING_AGG(CAST(CONCAT(
        'SELECT OrganisationsID = CAST(''', s.OrganisationsID, ''' AS nvarchar(20)), ReportType, DataValidationStatus, DataValidation, SourceFileName, ',
        'Invoice_Number, CustomerID, Customer_Name, Country, Region, Invoice_Currency, Invoice_Value, Invoice_Date, Due_Date, Payment_Date, ',
        'Terms_of_Payment, Payment_Method, Factored FROM CFG.', QUOTENAME(v.name))
        AS nvarchar(max)), CONCAT(CHAR(10), 'UNION ALL '))
    FROM   sys.views v
    JOIN   CFG.Data_Sources_View s ON v.name = CONCAT('DHS_AData_Raw_View_', s.ReportOwner, '_', s.ReportType)
    WHERE  v.schema_id = SCHEMA_ID('CFG');
    SET @sql = CONCAT('CREATE OR ALTER VIEW CFG.Data_Rows_View AS', CHAR(10), '--[built by CFG.Data_Rows_View_Build]', CHAR(10), ISNULL(@sql,
                      'SELECT CAST(NULL AS nvarchar(20)) OrganisationsID, CAST(NULL AS varchar(50)) ReportType, CAST(NULL AS varchar(20)) DataValidationStatus, CAST(NULL AS varchar(2000)) DataValidation, CAST(NULL AS varchar(260)) SourceFileName, CAST(NULL AS varchar(100)) Invoice_Number, CAST(NULL AS varchar(100)) CustomerID, CAST(NULL AS varchar(200)) Customer_Name, CAST(NULL AS varchar(100)) Country, CAST(NULL AS varchar(100)) Region, CAST(NULL AS varchar(10)) Invoice_Currency, CAST(NULL AS varchar(50)) Invoice_Value, CAST(NULL AS varchar(50)) Invoice_Date, CAST(NULL AS varchar(50)) Due_Date, CAST(NULL AS varchar(50)) Payment_Date, CAST(NULL AS varchar(100)) Terms_of_Payment, CAST(NULL AS varchar(100)) Payment_Method, CAST(NULL AS varchar(50)) Factored WHERE 1 = 0'));
    EXEC (@sql);
END
GO
EXEC CFG.Data_Rows_View_Build;
GO
CREATE OR ALTER VIEW CFG.Portal_Data_Rows AS
SELECT * FROM CFG.Data_Rows_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- the library, with how many clients use each playbook
CREATE OR ALTER VIEW CFG.Library_List_View AS
--[1.0  11/11/26  Rab / Claude  the library page]
SELECT l.Playbooks_LibraryID, l.OrganisationsID AS PublisherOrganisationsID, Playbook = l.pbName, Version = l.pbVersion, Description = l.pbDescription,
       Questions = (SELECT COUNT(*) FROM CFG.PlayBooks_Library_Questions q WHERE q.Playbooks_LibraryID = l.Playbooks_LibraryID),
       Sections = (SELECT COUNT(DISTINCT q.pbqSection) FROM CFG.PlayBooks_Library_Questions q WHERE q.Playbooks_LibraryID = l.Playbooks_LibraryID),
       Collections = (SELECT COUNT(*) FROM CFG.Playbooks_Collection c WHERE c.Playbooks_LibraryID = l.Playbooks_LibraryID)
FROM   CFG.Playbooks_Library l;
GO
CREATE OR ALTER VIEW CFG.Portal_Library AS
SELECT * FROM CFG.Library_List_View WHERE CFG.Library_CanSeeContent(Playbooks_LibraryID) = 1;
GO

---------------------------------------------------------------------------------------------- a library playbook's question rules (the grid view)
CREATE OR ALTER VIEW CFG.Library_Rules_View AS
--[1.0  11/11/26  Rab / Claude  6.11.11.005: each library question with its kind of answer, unit, targets and impact]
SELECT q.Playbooks_LibraryID, q.PlayBooks_Library_QuestionsID, QuestionOrder = q.pbqQOrder,
       Section = q.pbqSection, SubSection = q.pbqSubSection, Reference = q.pbqQNumber,
       AnswerType = ISNULL(r.AnswerType, 'Choice'), r.ParentReference, r.Unit, r.Direction, r.PassValue, r.WarnValue, r.MinValue, r.MaxValue,
       r.EvidenceType, Impact = ISNULL(r.Impact, 'Medium'), r.RiskStatement
FROM   CFG.PlayBooks_Library_Questions q
LEFT JOIN CFG.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = q.Playbooks_LibraryID AND r.Reference = q.pbqQNumber;
GO
CREATE OR ALTER VIEW CFG.Portal_Library_Rules AS
SELECT * FROM CFG.Library_Rules_View WHERE CFG.Library_CanSeeContent(Playbooks_LibraryID) = 1;
GO

SELECT ReportType, Step, RuleCode, RowsCounted, RowsLoaded FROM CFG.Data_Validation_View WHERE Step = 'Summary' ORDER BY ReportType, SortOrder;
SELECT ReportType, Rows = COUNT(*) FROM CFG.Data_Rows_View GROUP BY ReportType;
GO
