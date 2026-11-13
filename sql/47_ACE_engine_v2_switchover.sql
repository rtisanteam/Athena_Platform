/*  47_ACE_engine_v2_switchover.sql  (Athena-CE 6.11.13.001 - the switch-over to playbook engine v2)

    Runs after the shared engine (sql/shared, install-shared.ps1 -Schema ACE) and its seed (46_ACE_engine_v2_seed.sql).
      1. The views the report pages, My tasks, the workbook picker and the organisation page read are rebuilt on the
         version 2 tables, keeping their columns (Workbooks_AssignmentsID now holds the Workbooks_QuestionsID):
             Workbooks_View, Workbooks_Report_Items_View, Workbooks_Report_Summary_View, Workbooks_User_Tasks_View,
             Collections_View (+ their Portal_ views, refreshed)
         Group and category progress and the organisation roll-up read the item and summary views, so they follow.
      2. Version 1 playbook data is cleared: library, collections, workbooks and their questions, store purchases and
         uses, evidence uploads, and their Transactions_ archives. (Evidence types and requirements are kept: the
         version 2 reports were made from them.) The empty version 1 tables stay until CFGC has switched over too.
      3. The one-workbook-per-risk register (script 45) is removed: Risk_Manage, Risk_Reviews and their views.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. views on version 2
CREATE OR ALTER VIEW ACE.Workbooks_View AS
--[2.0  13/11/26  Rab / Claude  playbook engine v2 (same columns as version 1)
SELECT w.OrganisationsID, Organisation = o.oName, w.WorkbooksID, w.WorkBookName,
       PlayBooks_CollectionID = w.PlaybooksID, CollectionTitle = COALESCE(NULLIF(p.Title, ''), p.Name), Playbooks_LibraryID = p.OriginPlaybooksID,
       w.StartDate, w.DueDate, w.CompletionDate, w.TotalQuestions, w.CompletedQuestions,
       ProgressPct = CAST(CASE WHEN w.TotalQuestions > 0 THEN 100.0 * w.CompletedQuestions / w.TotalQuestions ELSE 0 END AS decimal(5,1)),
       WorkbookState = CASE WHEN w.CompletionDate IS NOT NULL AND ISNULL(w.IsLive, 0) = 0 THEN 'Complete'
                            WHEN w.StartDate > GETDATE() THEN 'Scheduled'
                            WHEN w.DueDate < GETDATE() THEN 'Overdue' ELSE 'In progress' END,
       SectionFilter = CAST(NULL AS varchar(1000)), CategoryFilter = CAST(NULL AS varchar(1000)), ReferenceFilter = CAST(NULL AS varchar(4000)),
       ExcludeFilter = CAST(NULL AS varchar(4000)), ExclusionReason = CAST(NULL AS varchar(4000)),
       PlaybookName = p.Name, w.PlaybookVersion
FROM   ACE.Workbooks w
JOIN   ACE.Organisations o ON o.OrganisationsID = w.OrganisationsID
LEFT JOIN ACE.Playbooks p ON p.PlaybooksID = w.PlaybooksID
WHERE  w.PlaybooksID IS NOT NULL;
GO

CREATE OR ALTER VIEW ACE.Workbooks_Report_Items_View AS
--[2.0  13/11/26  Rab / Claude  playbook engine v2: one row per workbook question with its status and risk
SELECT q.OrganisationsID, Organisation = o.oName, q.WorkbooksID, w.WorkBookName,
       Workbooks_AssignmentsID = q.Workbooks_QuestionsID, QuestionOrder = q.SortOrder, q.Reference,
       Section = CASE WHEN q.SectionCode IS NULL THEN q.SectionName ELSE CONCAT(q.SectionCode, ' ', q.SectionName) END,
       Title = COALESCE(q.Title, LEFT(q.Question, 200)), q.QuestionPlain,
       GroupName = ISNULL(g.gName, 'Unassigned'),
       Category = ISNULL((SELECT TOP 1 c.CategoryName FROM ACE.Playbooks_Question_Categories c WHERE c.Playbooks_QuestionsID = q.Playbooks_QuestionsID ORDER BY c.ID), 'General'),
       Answer = q.AnswerText, q.Score, AnswerComment = q.Comment, q.AnsweredBy, q.AnsweredDate,
       ResponsibleUsers = (SELECT STRING_AGG(COALESCE(u.uFullName, rg.gName), ', ') FROM ACE.Workbooks_RACI r LEFT JOIN ACE.Users u ON u.UsersID = r.UsersID
                           LEFT JOIN ACE.Groups rg ON rg.GroupsID = r.GroupsID WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND r.RACIID = ACE.KW('RACI', 'R')),
       AccountableUser  = (SELECT STRING_AGG(COALESCE(u.uFullName, rg.gName), ', ') FROM ACE.Workbooks_RACI r LEFT JOIN ACE.Users u ON u.UsersID = r.UsersID
                           LEFT JOIN ACE.Groups rg ON rg.GroupsID = r.GroupsID WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND r.RACIID = ACE.KW('RACI', 'A')),
       Status = s.Status,
       StatusOrder = CASE s.Status WHEN 'Not met' THEN 1 WHEN 'Missing' THEN 2 WHEN 'Partly met' THEN 3 WHEN 'Met' THEN 4 ELSE 5 END,
       AnswerType = ACE.KWName(q.AnswerTypeID), q.Unit,
       TargetText = CASE WHEN q.PassValue IS NOT NULL THEN CONCAT(CASE ACE.KWName(q.DirectionID) WHEN 'Lower' THEN 'at most ' ELSE 'at least ' END,
                                                                  FORMAT(q.PassValue, '0.##'), CASE WHEN q.Unit IS NOT NULL THEN ' ' + q.Unit END) END,
       AnswerNumber = CAST(q.NumberValue AS decimal(18,2)),
       AnswerFileName = (SELECT TOP 1 e.FileName FROM ACE.Workbooks_Evidence e WHERE e.Workbooks_QuestionsID = q.Workbooks_QuestionsID ORDER BY e.ID DESC),
       ParentReference = (SELECT TOP 1 pq.Reference FROM ACE.Workbooks_Questions pq WHERE pq.WorkbooksID = q.WorkbooksID AND pq.QuestionKey = q.ParentQuestionKey),
       Impact = ACE.KWName(q.ImpactID),
       RiskLevel = CASE WHEN ACE.KWName(q.AnswerTypeID) = 'Risk' THEN CASE ACE.KWName(ao.RiskLevelID) WHEN 'Critical' THEN 'High' ELSE ACE.KWName(ao.RiskLevelID) END
                        ELSE CASE s.Status WHEN 'Not met' THEN ACE.KWName(q.ImpactID) WHEN 'Missing' THEN ACE.KWName(q.ImpactID)
                                           WHEN 'Partly met' THEN CASE ACE.KWName(q.ImpactID) WHEN 'High' THEN 'Medium' ELSE 'Low' END END END,
       RiskStatement = COALESCE(q.RiskStatement, CONCAT('"', COALESCE(q.Title, LEFT(q.Question, 200)), '" is not fully in place.'))
FROM   ACE.Workbooks_Questions q
JOIN   ACE.Workbooks w ON w.WorkbooksID = q.WorkbooksID
JOIN   ACE.Organisations o ON o.OrganisationsID = q.OrganisationsID
LEFT JOIN ACE.Groups g ON g.GroupsID = q.GroupsID
LEFT JOIN ACE.Workbooks_Answer_Options ao ON ao.Workbooks_Answer_OptionsID = q.Workbooks_Answer_OptionsID
CROSS APPLY (SELECT Status = CASE WHEN q.IsApplicable = 0 OR q.AnswerText = 'Not applicable' THEN 'Not applicable'
                                  WHEN q.AnsweredDate IS NULL THEN 'Missing'
                                  WHEN q.Score >= q.MaxScore THEN 'Met'
                                  WHEN q.Score > 0 THEN 'Partly met'
                                  ELSE 'Not met' END) s;
GO

CREATE OR ALTER VIEW ACE.Workbooks_Report_Summary_View AS
--[2.0  13/11/26  Rab / Claude  playbook engine v2
SELECT i.OrganisationsID, i.Organisation, i.WorkbooksID, i.WorkBookName,
       Standard = MAX(p.Name), CollectionTitle = MAX(COALESCE(NULLIF(p.Title, ''), p.Name)), DueDate = MAX(w.DueDate),
       Questions = COUNT(*),
       Answered = SUM(CASE WHEN i.Status <> 'Missing' THEN 1 ELSE 0 END),
       Missing = SUM(CASE WHEN i.Status = 'Missing' THEN 1 ELSE 0 END),
       Met = SUM(CASE WHEN i.Status = 'Met' THEN 1 ELSE 0 END),
       PartlyMet = SUM(CASE WHEN i.Status = 'Partly met' THEN 1 ELSE 0 END),
       NotMet = SUM(CASE WHEN i.Status = 'Not met' THEN 1 ELSE 0 END),
       NotApplicable = SUM(CASE WHEN i.Status = 'Not applicable' THEN 1 ELSE 0 END),
       HighRisks = SUM(CASE WHEN i.RiskLevel = 'High' THEN 1 ELSE 0 END),
       MediumRisks = SUM(CASE WHEN i.RiskLevel = 'Medium' THEN 1 ELSE 0 END),
       LowRisks = SUM(CASE WHEN i.RiskLevel = 'Low' THEN 1 ELSE 0 END),
       CompletePct = CAST(100.0 * SUM(CASE WHEN i.Status NOT IN ('Missing', 'Not applicable') THEN 1 ELSE 0 END)
                          / NULLIF(SUM(CASE WHEN i.Status <> 'Not applicable' THEN 1 ELSE 0 END), 0) AS decimal(5,1)),
       AchievedPct = CAST(ISNULL(SUM(CASE WHEN i.Status <> 'Not applicable' THEN ISNULL(i.Score, 0) ELSE 0 END)
                          / NULLIF(SUM(CASE WHEN i.Status <> 'Not applicable' THEN 1 ELSE 0 END), 0), 0) AS decimal(5,1))
FROM   ACE.Workbooks_Report_Items_View i
JOIN   ACE.Workbooks w ON w.WorkbooksID = i.WorkbooksID
LEFT JOIN ACE.Playbooks p ON p.PlaybooksID = w.PlaybooksID
GROUP  BY i.OrganisationsID, i.Organisation, i.WorkbooksID, i.WorkBookName;
GO

CREATE OR ALTER VIEW ACE.Workbooks_User_Tasks_View AS
--[2.0  13/11/26  Rab / Claude  playbook engine v2: the questions assigned to a person's groups, or to them by name
SELECT m.UsersID, m.MemberName, m.JobTitle, m.uEmailAddress, m.RACI, m.RACIRole, m.GroupName,
       w.WorkbooksID, w.WorkBookName, Organisation = m.Organisation, w.DueDate,
       Workbooks_AssignmentsID = q.Workbooks_QuestionsID, QuestionOrder = q.SortOrder, q.Reference,
       Section = CASE WHEN q.SectionCode IS NULL THEN q.SectionName ELSE CONCAT(q.SectionCode, ' ', q.SectionName) END,
       Title = COALESCE(q.Title, LEFT(q.Question, 200)), q.QuestionPlain, Answer = q.AnswerText,
       IsAnswered = CAST(CASE WHEN q.AnsweredDate IS NULL THEN 0 ELSE 1 END AS bit)
FROM   ACE.Workbooks_Questions q
JOIN   ACE.Workbooks w ON w.WorkbooksID = q.WorkbooksID
JOIN   ACE.Groups_Members_View m ON m.GroupsID = q.GroupsID
WHERE  m.UserStatus = 'Active' AND q.IsApplicable = 1 AND q.AdminOnly = 0;
GO

CREATE OR ALTER VIEW ACE.Collections_View AS
--[2.0  13/11/26  Rab / Claude  playbook engine v2: the organisation's collection playbooks (same columns as version 1)
SELECT p.OrganisationsID, p.Organisation, Playbooks_CollectionID = p.PlaybooksID, Title = CAST(p.DisplayName AS varchar(200)),
       PlaybookName = CAST(p.Name AS varchar(200)), Version = CAST(p.Version AS varchar(20)), Playbooks_LibraryID = CAST(p.OriginPlaybooksID AS varchar(20)),
       Description = CAST(LEFT(p.Description, 4000) AS varchar(4000)), Questions = p.Included, UnassignedQuestions = 0, Workbooks = p.Workbooks, p.Created,
       Retired = CASE WHEN p.State IN ('Retired', 'Superseded') THEN p.Modified END, RetiredReason = CAST(CASE WHEN p.State IN ('Retired', 'Superseded') THEN p.State END AS varchar(400)),
       ReplacedBy = p.NewerVersionID, ChargePerWorkbook = CAST(0 AS decimal(10,2)),
       NewVersionAvailable = CAST(CASE WHEN p.NewerVersionID IS NOT NULL THEN 1 ELSE 0 END AS bit)
FROM   ACE.Playbooks_View p WHERE p.Kind = 'Collection';
GO

-- Portal_ views over a view that changed (they select *): refreshed with their schema name
EXEC sp_refreshview 'ACE.Workbooks_Group_Progress_View'; EXEC sp_refreshview 'ACE.Workbooks_Category_Score_View';
EXEC sp_refreshview 'ACE.Portal_Workbooks'; EXEC sp_refreshview 'ACE.Portal_Report_Items'; EXEC sp_refreshview 'ACE.Portal_Report_Summary';
EXEC sp_refreshview 'ACE.Portal_Report_Groups'; EXEC sp_refreshview 'ACE.Portal_Report_Categories'; EXEC sp_refreshview 'ACE.Portal_Org_Rollup';
EXEC sp_refreshview 'ACE.Portal_My_Tasks'; EXEC sp_refreshview 'ACE.Portal_Collections';
GO

---------------------------------------------------------------------------------------------- 2. clear version 1 playbook data
DECLARE @t sysname, @sql nvarchar(max);
DECLARE @Tables TABLE (Ord int IDENTITY, Name sysname);
INSERT @Tables (Name) VALUES ('Evidence_Findings'), ('Evidence_Uploads'), ('Workbooks_Assignments'), ('Library_Feedback'), ('Library_Notifications'),
    ('Library_Executions'), ('Library_Purchases'), ('PlayBooks_Collection_Questions_Workflows'), ('PlayBooks_Collection_Questions_Responses'),
    ('PlayBooks_Collection_Questions_Categories'), ('PlayBooks_Collection_Questions'), ('Playbooks_Collection'), ('Playbooks_Library_Catalog'),
    ('Playbooks_Library_Question_Rules'), ('PlayBooks_Library_Questions_Workflows'), ('PlayBooks_Library_Questions_Responses'),
    ('PlayBooks_Library_Questions_Categories'), ('PlayBooks_Library_Questions'), ('Playbooks_Library');
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Name FROM @Tables ORDER BY Ord;
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF OBJECT_ID('ACE.' + QUOTENAME(@t)) IS NOT NULL BEGIN SET @sql = N'DELETE ACE.' + QUOTENAME(@t); EXEC sp_executesql @sql; END
    IF OBJECT_ID('ACE.' + QUOTENAME('Transactions_' + @t)) IS NOT NULL BEGIN SET @sql = N'DELETE ACE.' + QUOTENAME('Transactions_' + @t); EXEC sp_executesql @sql; END
    FETCH NEXT FROM c INTO @t;
END
CLOSE c; DEALLOCATE c;
DELETE ACE.Workbooks WHERE PlaybooksID IS NULL;
DELETE ACE.Transactions_Workbooks WHERE PlaybooksID IS NULL;
PRINT 'Version 1 playbook data cleared.';
GO

---------------------------------------------------------------------------------------------- 3. the one-workbook-per-risk register (script 45)
DROP VIEW IF EXISTS ACE.Portal_Risk_Register, ACE.Portal_Risk_Reviews, ACE.Risk_Register_View, ACE.Risk_Reviews_View;
DROP PROCEDURE IF EXISTS ACE.Risk_Manage;
DROP FUNCTION IF EXISTS ACE.Risk_Rating;
DROP TABLE IF EXISTS ACE.Risk_Reviews;
DELETE ACE.Security_Permissions WHERE ProcName = 'Risk_Manage';
GO

SELECT Workbook = WorkBookName, Standard, Questions, Answered, Met, PartlyMet, NotMet, NotApplicable, HighRisks, CompletePct, AchievedPct
FROM   ACE.Workbooks_Report_Summary_View ORDER BY Organisation, WorkBookName;
SELECT v1_left = (SELECT COUNT(*) FROM ACE.Workbooks WHERE PlaybooksID IS NULL) + (SELECT COUNT(*) FROM ACE.Playbooks_Library) + (SELECT COUNT(*) FROM ACE.Playbooks_Collection);
GO
