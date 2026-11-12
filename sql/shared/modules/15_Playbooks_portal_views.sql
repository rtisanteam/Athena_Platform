/*  15_Playbooks_portal_views.sql  (shared, {[SchemaName]} template - playbook engine v2)

    What the portal reads (the session's organisation only; Org Admins also see the questions only they may see):
        Portal_Library              the store: published library playbooks, latest versions, with "in my collection"
        Portal_Playbooks            the organisation's collection
        Portal_Playbooks_Sections / _Questions / _Options / _RACI / _Reports
                                    a playbook's content: the organisation's own playbooks, and library playbooks it may see
        Portal_Workbooks_V2         the organisation's workbooks (version 2)
        Portal_Workbook_Questions   a workbook's questions with their answers (AdminOnly ones for Org Admins only)
        Portal_Workbook_Options     the answers offered
        Portal_Workbook_Risks       the risk questions as a register: before / after scores and ratings, owner, treatment, review
        Portal_Workbook_Reviews, Portal_Workbook_Evidence, Portal_Workbook_RACI
        Portal_Reports              report (evidence) definitions
*/
CREATE OR ALTER FUNCTION {[SchemaName]}.Session_IsOrgAdmin ()
RETURNS bit
AS
--[1.0  12/11/26  Rab / Claude  the session may see what is for Org Admins only (Org Admin, Portal Admin, or Full access)
BEGIN
    RETURN CASE WHEN CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50)) IN ('OrgAdmin', 'PortalAdmin')
                  OR CAST(SESSION_CONTEXT(N'{[SchemaName]}.Level') AS varchar(10)) = 'Full' THEN 1 ELSE 0 END;
END
GO
CREATE OR ALTER FUNCTION {[SchemaName]}.Playbook_CanSee (@inPlaybooksID nvarchar(20))
RETURNS bit
AS
--[1.0  12/11/26  Rab / Claude  a playbook's content: its owner, a free published library playbook, or one the organisation has a copy of
BEGIN
    DECLARE @Org nvarchar(20) = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
    IF @Org IS NULL RETURN 0;
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks WHERE PlaybooksID = @inPlaybooksID AND OrganisationsID = @Org) RETURN 1;
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks p LEFT JOIN {[SchemaName]}.Playbooks_Listing l ON l.PlaybooksID = p.PlaybooksID
               WHERE p.PlaybooksID = @inPlaybooksID AND p.KindID = {[SchemaName]}.KW('PlaybookKind', 'Library')
               AND p.StateID IN ({[SchemaName]}.KW('PlaybookState', 'Published'), {[SchemaName]}.KW('PlaybookState', 'Superseded'))
               AND ISNULL(l.DownloadPrice, 0) = 0) RETURN 1;
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks WHERE OrganisationsID = @Org AND OriginPlaybooksID = @inPlaybooksID) RETURN 1;
    RETURN 0;
END
GO

CREATE OR ALTER VIEW {[SchemaName]}.Portal_Library AS
--[1.0  12/11/26  Rab / Claude  the store
SELECT p.PlaybooksID, p.Name, p.DisplayName, p.Description, p.StandardName, p.StandardVersion, p.Version, p.State, p.Publisher, p.PublisherOrganisationsID,
       p.Sections, p.Questions, l.Summary, l.Listing, l.DownloadPrice, l.ExecutionPrice, l.UpgradePrice, l.Currency, l.Published,
       ListingStatus = {[SchemaName]}.KWName(l.ListingStatusID),
       IsMine = CAST(CASE WHEN p.PublisherOrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)) THEN 1 ELSE 0 END AS bit),
       MyCopyID = (SELECT TOP 1 c.PlaybooksID FROM {[SchemaName]}.Playbooks c
                   WHERE c.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))
                   AND c.OriginPlaybooksID IN (SELECT v.PlaybooksID FROM {[SchemaName]}.Playbook_VersionChain(p.PlaybooksID) v)
                   AND {[SchemaName]}.KWName(c.StateID) NOT IN ('Superseded', 'Retired') ORDER BY c.ID DESC),
       Downloads = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks c WHERE c.OriginPlaybooksID = p.PlaybooksID),
       p.Notes, p.Modified
FROM   {[SchemaName]}.Playbooks_View p
LEFT JOIN {[SchemaName]}.Playbooks_Listing l ON l.PlaybooksID = p.PlaybooksID
WHERE  p.Kind = 'Library' AND SESSION_CONTEXT(N'{[SchemaName]}.OrgID') IS NOT NULL
AND    (   (p.State = 'Published' AND ISNULL({[SchemaName]}.KWName(l.ListingStatusID), 'Published') = 'Published')
        OR  p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)));
GO

CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks AS
--[1.0  12/11/26  Rab / Claude  the organisation's collection (every version)
SELECT p.*,
       LatestSourceID = (SELECT TOP 1 x.PlaybooksID FROM {[SchemaName]}.Playbooks x JOIN {[SchemaName]}.Playbook_VersionChain(p.SourcePlaybooksID) v ON v.PlaybooksID = x.PlaybooksID
                         WHERE {[SchemaName]}.KWName(x.StateID) = 'Published' ORDER BY v.Steps DESC),
       Excluded = p.Questions - p.Included
FROM   {[SchemaName]}.Playbooks_View p
WHERE  p.Kind = 'Collection' AND p.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
GO

CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks_Sections AS
SELECT s.Playbooks_SectionsID, s.PlaybooksID, s.ParentSectionsID, s.SectionKey, s.Code, s.Name, s.Description, s.SortOrder, s.Weighting, s.IsIncluded,
       s.ExclusionReason, s.IsLocal, s.Notes, s.Notes_History,
       Questions = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions q WHERE q.Playbooks_SectionsID = s.Playbooks_SectionsID)
FROM   {[SchemaName]}.Playbooks_Sections s WHERE {[SchemaName]}.Playbook_CanSee(s.PlaybooksID) = 1;
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks_Questions AS
SELECT q.* FROM {[SchemaName]}.Playbooks_Questions_View q WHERE {[SchemaName]}.Playbook_CanSee(q.PlaybooksID) = 1;
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks_Options AS
SELECT o.Playbooks_Answer_OptionsID, o.Playbooks_QuestionsID, q.PlaybooksID, o.OptionKey, Dimension = {[SchemaName]}.KWName(o.DimensionID), o.SortOrder, o.AnswerText,
       o.AnswerValue, o.Score, RiskLevel = {[SchemaName]}.KWName(o.RiskLevelID), o.RequiresComment, o.RequiresEvidence, o.IsFailCondition, o.TriggersAction,
       o.IsIncluded, o.IsLocal, o.Notes, o.Notes_History
FROM   {[SchemaName]}.Playbooks_Answer_Options o JOIN {[SchemaName]}.Playbooks_Questions q ON q.Playbooks_QuestionsID = o.Playbooks_QuestionsID
WHERE  {[SchemaName]}.Playbook_CanSee(q.PlaybooksID) = 1;
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks_RACI AS
SELECT r.Playbooks_Question_RACIID, r.Playbooks_QuestionsID, q.PlaybooksID, RACI = {[SchemaName]}.KWName(r.RACIID), r.GroupName, r.GroupsID, r.RoleName, r.UsersID,
       UserName = u.uFullName, r.IsRequired
FROM   {[SchemaName]}.Playbooks_Question_RACI r JOIN {[SchemaName]}.Playbooks_Questions q ON q.Playbooks_QuestionsID = r.Playbooks_QuestionsID
LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = r.UsersID
WHERE  {[SchemaName]}.Playbook_CanSee(q.PlaybooksID) = 1;
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Playbooks_Reports AS
SELECT qr.Playbooks_Question_ReportsID, qr.Playbooks_QuestionsID, q.PlaybooksID, qr.ReportsID, r.Code, r.Name, r.Description, qr.IsRequired, qr.Purpose,
       ReportType = {[SchemaName]}.KWName(r.ReportTypeID), r.MaxAgeDays, r.AllowedExtensions
FROM   {[SchemaName]}.Playbooks_Question_Reports qr JOIN {[SchemaName]}.Playbooks_Questions q ON q.Playbooks_QuestionsID = qr.Playbooks_QuestionsID
JOIN   {[SchemaName]}.Reports r ON r.ReportsID = qr.ReportsID
WHERE  {[SchemaName]}.Playbook_CanSee(q.PlaybooksID) = 1;
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Reports AS
SELECT r.ReportsID, r.ReportKey, r.Version, State = {[SchemaName]}.KWName(r.StateID), r.Code, r.Name, r.Description, r.SourceSystem,
       ReportType = {[SchemaName]}.KWName(r.ReportTypeID), r.Instructions, r.MaxAgeDays, r.AllowedExtensions, r.ContainsPersonalData, r.ContainsSensitiveData,
       r.ValidationInstructions, r.ExampleFileName,
       Fields = (SELECT STRING_AGG(f.FieldName, ', ') WITHIN GROUP (ORDER BY f.SortOrder) FROM {[SchemaName]}.Reports_Fields f WHERE f.ReportsID = r.ReportsID)
FROM   {[SchemaName]}.Reports r WHERE SESSION_CONTEXT(N'{[SchemaName]}.OrgID') IS NOT NULL;
GO

---------------------------------------------------------------------------------------------- workbooks
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbooks_V2 AS
SELECT w.WorkbooksID, w.OrganisationsID, w.WorkBookName, w.Description, w.PlaybooksID, PlaybookName = p.DisplayName, PlaybookLibraryName = p.Name,
       w.PlaybookVersion, NewerVersion = (SELECT TOP 1 x.Version FROM {[SchemaName]}.Playbooks x JOIN {[SchemaName]}.Playbook_VersionChain(w.PlaybooksID) v ON v.PlaybooksID = x.PlaybooksID
                                         WHERE {[SchemaName]}.KWName(x.StateID) = 'Published' AND v.Steps > (SELECT Steps FROM {[SchemaName]}.Playbook_VersionChain(w.PlaybooksID) WHERE PlaybooksID = w.PlaybooksID)
                                         ORDER BY v.Steps DESC),
       State = {[SchemaName]}.KWName(w.StateID), w.StartDate, w.DueDate, w.CompletionDate, w.IsLive, w.LastSynced, w.TotalQuestions, w.CompletedQuestions,
       ProgressPct = CAST(CASE WHEN w.TotalQuestions > 0 THEN 100.0 * w.CompletedQuestions / w.TotalQuestions ELSE 0 END AS decimal(5,1)),
       ScorePct = (SELECT CAST(SUM(q.Score * q.Weighting) / NULLIF(SUM(q.MaxScore * q.Weighting), 0) * 100 AS decimal(5,1)) FROM {[SchemaName]}.Workbooks_Questions q
                   WHERE q.WorkbooksID = w.WorkbooksID AND q.IsApplicable = 1 AND q.AnsweredDate IS NOT NULL),
       HasRisks = CAST(CASE WHEN EXISTS (SELECT 1 FROM {[SchemaName]}.Workbooks_Questions q WHERE q.WorkbooksID = w.WorkbooksID AND q.AnswerTypeID = {[SchemaName]}.KW('AnswerType', 'Risk')) THEN 1 ELSE 0 END AS bit),
       NeedsReview = (SELECT COUNT(*) FROM {[SchemaName]}.Workbooks_Questions q WHERE q.WorkbooksID = w.WorkbooksID AND q.NeedsReview = 1),
       AdminOnly = (SELECT COUNT(*) FROM {[SchemaName]}.Workbooks_Questions q WHERE q.WorkbooksID = w.WorkbooksID AND q.AdminOnly = 1),
       Status = CASE WHEN w.IsLive = 1 THEN CASE WHEN w.DueDate < GETDATE() THEN 'Review overdue' ELSE 'Live' END
                     WHEN w.CompletionDate IS NOT NULL THEN 'Complete' WHEN w.DueDate < GETDATE() THEN 'Overdue' ELSE 'In progress' END,
       w.Notes, w.Notes_History, w.Created, w.CreatedBy
FROM   {[SchemaName]}.Workbooks w
LEFT JOIN {[SchemaName]}.Playbooks_View p ON p.PlaybooksID = w.PlaybooksID
WHERE  w.PlaybooksID IS NOT NULL AND w.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Questions AS
SELECT q.*, Evidence = (SELECT COUNT(*) FROM {[SchemaName]}.Workbooks_Evidence e WHERE e.Workbooks_QuestionsID = q.Workbooks_QuestionsID),
       Responsible = (SELECT STRING_AGG(COALESCE(u.uFullName, g.gName), ', ') FROM {[SchemaName]}.Workbooks_RACI r
                      LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = r.UsersID LEFT JOIN {[SchemaName]}.Groups g ON g.GroupsID = r.GroupsID
                      WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'R'),
       Accountable = (SELECT STRING_AGG(COALESCE(u.uFullName, g.gName), ', ') FROM {[SchemaName]}.Workbooks_RACI r
                      LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = r.UsersID LEFT JOIN {[SchemaName]}.Groups g ON g.GroupsID = r.GroupsID
                      WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'A')
FROM   {[SchemaName]}.Workbooks_Questions_View q
WHERE  q.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))
AND    (q.AdminOnly = 0 OR {[SchemaName]}.Session_IsOrgAdmin() = 1);
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Options AS
SELECT o.Workbooks_Answer_OptionsID, o.Workbooks_QuestionsID, q.WorkbooksID, o.OptionKey, Dimension = {[SchemaName]}.KWName(o.DimensionID), o.SortOrder, o.AnswerText,
       o.AnswerValue, o.Score, RiskLevel = {[SchemaName]}.KWName(o.RiskLevelID), o.RequiresComment, o.RequiresEvidence, o.IsLocal
FROM   {[SchemaName]}.Workbooks_Answer_Options o JOIN {[SchemaName]}.Workbooks_Questions q ON q.Workbooks_QuestionsID = o.Workbooks_QuestionsID
WHERE  q.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)) AND (q.AdminOnly = 0 OR {[SchemaName]}.Session_IsOrgAdmin() = 1);
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Risks AS
--[1.0  12/11/26  Rab / Claude  a workbook's Risk questions as a register
WITH v AS (
    SELECT rv.Workbooks_QuestionsID, Field = {[SchemaName]}.KWName(rv.FieldID), rv.TextValue, rv.NumberValue, rv.DateValue
    FROM   {[SchemaName]}.Workbooks_Response_Values rv
)
SELECT q.Workbooks_QuestionsID, q.WorkbooksID, q.Reference, q.Title, q.Question, q.SectionName, q.SortOrder, q.IsLocal, q.IsApplicable, q.AdminOnly,
       q.NotApplicableReason, q.Impact, q.RiskStatement, q.Comment, q.AnsweredBy, q.AnsweredDate, q.IsAnswered,
       InherentLikelihood = CAST((SELECT MAX(NumberValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'InherentLikelihood') AS int),
       InherentImpact     = CAST((SELECT MAX(NumberValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'InherentImpact') AS int),
       ResidualLikelihood = CAST((SELECT MAX(NumberValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'ResidualLikelihood') AS int),
       ResidualImpact     = CAST((SELECT MAX(NumberValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'ResidualImpact') AS int),
       Owner     = (SELECT MAX(TextValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'Owner'),
       Treatment = (SELECT MAX(TextValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'Treatment'),
       NextReview = (SELECT MAX(DateValue) FROM v WHERE v.Workbooks_QuestionsID = q.Workbooks_QuestionsID AND v.Field = 'NextReview'),
       Rating = q.RiskLevel, Score = q.NumberValue,
       LastReviewed = (SELECT MAX(r.ReviewDate) FROM {[SchemaName]}.Workbooks_Reviews r WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID),
       Reviews = (SELECT COUNT(*) FROM {[SchemaName]}.Workbooks_Reviews r WHERE r.Workbooks_QuestionsID = q.Workbooks_QuestionsID),
       q.Notes, q.Notes_History
FROM   {[SchemaName]}.Portal_Workbook_Questions q
WHERE  q.AnswerType = 'Risk';
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Reviews AS
SELECT r.Workbooks_ReviewsID, r.WorkbooksID, r.Workbooks_QuestionsID, q.Reference, Title = COALESCE(q.Title, q.Question), r.ReviewDate, r.ReviewedBy, r.Score, r.Rating,
       State = {[SchemaName]}.KWName(r.StateID), r.ValuesJson, r.ReviewNote, r.NextReview, r.Notes, r.Notes_History
FROM   {[SchemaName]}.Workbooks_Reviews r LEFT JOIN {[SchemaName]}.Workbooks_Questions q ON q.Workbooks_QuestionsID = r.Workbooks_QuestionsID
WHERE  r.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)) AND (ISNULL(q.AdminOnly, 0) = 0 OR {[SchemaName]}.Session_IsOrgAdmin() = 1);
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_Evidence AS
SELECT e.Workbooks_EvidenceID, e.WorkbooksID, e.Workbooks_QuestionsID, q.Reference, e.ReportsID, Report = r.Name, e.FileName, e.StorageURI, e.MimeType, e.FileSizeBytes,
       e.FileHash, e.ReportGeneratedDate, e.UploadedBy, e.UploadedDate, e.IsWithinAgeLimit, ValidationStatus = {[SchemaName]}.KWName(e.ValidationStatusID),
       e.ValidatedBy, e.ValidatedDate, e.ValidationComments, e.RowsProcessed, e.Summary, e.OverallRisk, e.Notes, e.Notes_History
FROM   {[SchemaName]}.Workbooks_Evidence e LEFT JOIN {[SchemaName]}.Workbooks_Questions q ON q.Workbooks_QuestionsID = e.Workbooks_QuestionsID
LEFT JOIN {[SchemaName]}.Reports r ON r.ReportsID = e.ReportsID
WHERE  e.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)) AND (ISNULL(q.AdminOnly, 0) = 0 OR {[SchemaName]}.Session_IsOrgAdmin() = 1);
GO
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Workbook_RACI AS
SELECT r.Workbooks_RACIID, r.Workbooks_QuestionsID, q.WorkbooksID, RACI = {[SchemaName]}.KWName(r.RACIID), r.GroupsID, GroupName = g.gName, r.UsersID,
       UserName = u.uFullName, r.DueDate, r.CompletedDate
FROM   {[SchemaName]}.Workbooks_RACI r JOIN {[SchemaName]}.Workbooks_Questions q ON q.Workbooks_QuestionsID = r.Workbooks_QuestionsID
LEFT JOIN {[SchemaName]}.Groups g ON g.GroupsID = r.GroupsID LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = r.UsersID
WHERE  r.OrganisationsID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20));
GO
