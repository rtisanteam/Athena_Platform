/*  10_Playbooks_functions_views.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Helpers and base views:
        KW(category, name) / KWName(id)     keyword ID <-> name (System keywords)
        Library_OwnerID()                   the organisation that owns the library (setting Library / Owner)
        Playbook_IsLocked(id)               1 once copied or downloaded, pushed to a workbook, superseded or retired
        Playbook_QuestionHash(id)           what a workbook remembers of a playbook question, so sync can spot changes
        Risk_Level(score)                   Low / Medium / High / Critical for likelihood x impact (1 - 25)
        Playbooks_View, Playbooks_Questions_View, Workbooks_Questions_View
*/
CREATE OR ALTER FUNCTION {[SchemaName]}.KW (@inCategory varchar(50), @inName varchar(50))
RETURNS nvarchar(20)
AS
--[1.0  12/11/26  Rab / Claude  a System keyword's ID
BEGIN
    RETURN (SELECT TOP 1 k.KeywordsID FROM {[SchemaName]}.Keywords k
            WHERE  k.OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') AND k.kCategoryName = @inCategory AND k.kName = @inName);
END
GO
CREATE OR ALTER FUNCTION {[SchemaName]}.KWName (@inKeywordsID nvarchar(20))
RETURNS varchar(50)
AS
--[1.0  12/11/26  Rab / Claude  a keyword's name
BEGIN
    RETURN (SELECT kName FROM {[SchemaName]}.Keywords WHERE KeywordsID = @inKeywordsID);
END
GO

CREATE OR ALTER FUNCTION {[SchemaName]}.Library_OwnerID ()
RETURNS nvarchar(20)
AS
--[1.0  12/11/26  Rab / Claude  the library's owner: the System setting Library / Owner holds its company code
BEGIN
    DECLARE @Code varchar(80) = (SELECT TOP 1 kDescription FROM {[SchemaName]}.Keywords
                                 WHERE OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') AND kCategoryName = 'Library' AND kName = 'Owner');
    RETURN {[SchemaName]}.GETOrganisationID('GETID', @Code);
END
GO

CREATE OR ALTER FUNCTION {[SchemaName]}.Playbook_IsLocked (@inPlaybooksID nvarchar(20))
RETURNS bit
AS
--[1.0  12/11/26  Rab / Claude  a playbook can be amended only while nothing depends on it
BEGIN
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks WHERE SourcePlaybooksID = @inPlaybooksID AND PlaybooksID <> @inPlaybooksID) RETURN 1;  -- copied / downloaded / published
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Workbooks WHERE PlaybooksID = @inPlaybooksID) RETURN 1;                                        -- pushed to a workbook
    IF EXISTS (SELECT 1 FROM {[SchemaName]}.Playbooks WHERE PlaybooksID = @inPlaybooksID
               AND StateID IN ({[SchemaName]}.KW('PlaybookState', 'Superseded'), {[SchemaName]}.KW('PlaybookState', 'Retired'))) RETURN 1;
    RETURN 0;
END
GO

CREATE OR ALTER FUNCTION {[SchemaName]}.Playbook_QuestionHash (@inQuestionsID nvarchar(20))
RETURNS varbinary(32)
AS
--[1.0  12/11/26  Rab / Claude  everything a workbook copies from a playbook question, including its answers
BEGIN
    DECLARE @Options nvarchar(max) = (
        SELECT STRING_AGG(CONVERT(nvarchar(max), CONCAT_WS(':', o.OptionKey, o.DimensionID, o.SortOrder, o.AnswerText, o.AnswerValue, o.Score,
                                                            o.RiskLevelID, o.RequiresComment, o.RequiresEvidence, o.IsFailCondition, o.IsIncluded)), '|')
               WITHIN GROUP (ORDER BY o.SortOrder, o.OptionKey)
        FROM   {[SchemaName]}.Playbooks_Answer_Options o WHERE o.Playbooks_QuestionsID = @inQuestionsID);
    RETURN (SELECT HASHBYTES('SHA2_256', CONCAT_WS('|', s.SectionKey, s.Code, s.Name, q.SortOrder, q.Reference, q.Code, q.Title, q.Question,
                                                   q.QuestionPlain, q.Guidance, q.AnswerTypeID, q.Unit, q.DirectionID, q.PassValue, q.WarnValue,
                                                   q.MinValue, q.MaxValue, q.Weighting, q.MaxScore, q.PassScore, q.AllowNA, q.CommentRequired,
                                                   q.EvidenceRequired, q.ImpactID, q.RiskStatement, @Options))
            FROM   {[SchemaName]}.Playbooks_Questions q
            LEFT JOIN {[SchemaName]}.Playbooks_Sections s ON s.Playbooks_SectionsID = q.Playbooks_SectionsID
            WHERE  q.Playbooks_QuestionsID = @inQuestionsID);
END
GO

CREATE OR ALTER FUNCTION {[SchemaName]}.Risk_Level (@inScore decimal(9,2))
RETURNS varchar(10)
AS
--[1.0  12/11/26  Rab / Claude  likelihood x impact (1 - 25), using the RiskLevel keywords' upper bounds (4, 9, 16, 25)
BEGIN
    IF @inScore IS NULL RETURN NULL;
    RETURN (SELECT TOP 1 kName FROM {[SchemaName]}.Keywords
            WHERE  OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') AND kCategoryName = 'RiskLevel' AND kSelectedValue >= @inScore
            ORDER  BY kSelectedValue);
END
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_View AS
--[1.0  12/11/26  Rab / Claude  every playbook version, library and collections
SELECT p.PlaybooksID, p.OrganisationsID, Organisation = o.oName,
       Kind = {[SchemaName]}.KWName(p.KindID), State = {[SchemaName]}.KWName(p.StateID),
       p.Name, p.Title, DisplayName = COALESCE(NULLIF(p.Title, ''), p.Name), p.Description, p.StandardName, p.StandardVersion, p.Version,
       p.PreviousVersionID, p.SourcePlaybooksID, SourceName = src.Name, p.OriginPlaybooksID, p.PublisherOrganisationsID,
       Publisher = COALESCE(p.PublisherName, po.oName), p.PublishedFromPlaybooksID,
       IsLocked = {[SchemaName]}.Playbook_IsLocked(p.PlaybooksID),
       CanPublish = CAST(CASE WHEN {[SchemaName]}.KWName(p.KindID) = 'Collection' AND p.OriginPlaybooksID IS NULL THEN 1 ELSE 0 END AS bit),
       NewerVersionID = (SELECT TOP 1 n.PlaybooksID FROM {[SchemaName]}.Playbooks n WHERE n.PreviousVersionID = p.PlaybooksID ORDER BY n.ID DESC),
       Sections   = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Sections x WHERE x.PlaybooksID = p.PlaybooksID),
       Questions  = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions x WHERE x.PlaybooksID = p.PlaybooksID),
       Included   = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions x WHERE x.PlaybooksID = p.PlaybooksID AND x.IsIncluded = 1),
       Copies     = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks x WHERE x.SourcePlaybooksID = p.PlaybooksID),
       Workbooks  = (SELECT COUNT(*) FROM {[SchemaName]}.Workbooks x WHERE x.PlaybooksID = p.PlaybooksID),
       p.ValidFrom, p.ValidTo, p.Notes, p.Notes_History, p.Created, p.CreatedBy, p.Modified, p.ModifiedBy
FROM   {[SchemaName]}.Playbooks p
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = p.OrganisationsID
LEFT JOIN {[SchemaName]}.Organisations po ON po.OrganisationsID = p.PublisherOrganisationsID
LEFT JOIN {[SchemaName]}.Playbooks src ON src.PlaybooksID = p.SourcePlaybooksID;
GO

CREATE OR ALTER VIEW {[SchemaName]}.Playbooks_Questions_View AS
--[1.0  12/11/26  Rab / Claude  a playbook's questions with their section, answer type and owners
SELECT q.Playbooks_QuestionsID, q.PlaybooksID, p.OrganisationsID, q.QuestionKey,
       q.Playbooks_SectionsID, SectionCode = s.Code, SectionName = s.Name, SectionIncluded = ISNULL(s.IsIncluded, 1),
       q.SortOrder, q.Reference, q.Code, q.Title, q.Question, q.QuestionPlain, q.Guidance,
       AnswerType = {[SchemaName]}.KWName(q.AnswerTypeID), q.Unit, Direction = {[SchemaName]}.KWName(q.DirectionID),
       q.PassValue, q.WarnValue, q.MinValue, q.MaxValue, q.Weighting, q.MaxScore, q.PassScore, q.AllowNA, q.CommentRequired, q.EvidenceRequired,
       Impact = {[SchemaName]}.KWName(q.ImpactID), q.RiskStatement, q.DefaultGroupName,
       q.IsIncluded, IsIncludedNow = CAST(CASE WHEN q.IsIncluded = 1 AND ISNULL(s.IsIncluded, 1) = 1 THEN 1 ELSE 0 END AS bit),
       ExclusionReason = COALESCE(q.ExclusionReason, CASE WHEN s.IsIncluded = 0 THEN s.ExclusionReason END),
       q.InclusionBasis, q.InclusionJustification, q.IsLocal,
       Categories  = (SELECT STRING_AGG(c.CategoryName, ', ') FROM {[SchemaName]}.Playbooks_Question_Categories c WHERE c.Playbooks_QuestionsID = q.Playbooks_QuestionsID),
       Responsible = (SELECT STRING_AGG(COALESCE(r.RoleName, r.GroupName), ', ') FROM {[SchemaName]}.Playbooks_Question_RACI r
                      WHERE r.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'R'),
       Accountable = (SELECT STRING_AGG(COALESCE(r.RoleName, r.GroupName), ', ') FROM {[SchemaName]}.Playbooks_Question_RACI r
                      WHERE r.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'A'),
       Consulted   = (SELECT STRING_AGG(COALESCE(r.RoleName, r.GroupName), ', ') FROM {[SchemaName]}.Playbooks_Question_RACI r
                      WHERE r.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'C'),
       Informed    = (SELECT STRING_AGG(COALESCE(r.RoleName, r.GroupName), ', ') FROM {[SchemaName]}.Playbooks_Question_RACI r
                      WHERE r.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND {[SchemaName]}.KWName(r.RACIID) = 'I'),
       Answers     = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Answer_Options a WHERE a.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND a.DimensionID IS NULL),
       q.Notes, q.Notes_History
FROM   {[SchemaName]}.Playbooks_Questions q
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = q.PlaybooksID
LEFT JOIN {[SchemaName]}.Playbooks_Sections s ON s.Playbooks_SectionsID = q.Playbooks_SectionsID;
GO

CREATE OR ALTER VIEW {[SchemaName]}.Workbooks_Questions_View AS
--[1.0  12/11/26  Rab / Claude  a workbook's questions with their answers
SELECT wq.Workbooks_QuestionsID, wq.WorkbooksID, w.OrganisationsID, w.WorkBookName, wq.Playbooks_QuestionsID, wq.QuestionKey,
       wq.SectionKey, wq.SectionCode, wq.SectionName, wq.SortOrder, wq.ParentQuestionKey, wq.Reference, wq.Code, wq.Title,
       wq.Question, wq.QuestionPlain, wq.Guidance, AnswerType = {[SchemaName]}.KWName(wq.AnswerTypeID), wq.Unit,
       Direction = {[SchemaName]}.KWName(wq.DirectionID), wq.PassValue, wq.WarnValue, wq.MinValue, wq.MaxValue,
       wq.Weighting, wq.MaxScore, wq.PassScore, wq.AllowNA, wq.CommentRequired, wq.EvidenceRequired,
       Impact = {[SchemaName]}.KWName(wq.ImpactID), wq.RiskStatement, wq.IsLocal, wq.IsApplicable, wq.NotApplicableReason, wq.AdminOnly,
       wq.NeedsReview, wq.GroupsID, GroupName = g.gName, wq.Workbooks_Answer_OptionsID, wq.AnswerText, wq.Score,
       Result = {[SchemaName]}.KWName(wq.ResultID), wq.TextValue, wq.NumberValue, wq.DateValue, wq.Comment,
       ResponseStatus = COALESCE({[SchemaName]}.KWName(wq.ResponseStatusID), CASE WHEN wq.IsApplicable = 0 THEN 'Not applicable' ELSE 'Not started' END),
       IsAnswered = CAST(CASE WHEN wq.AnsweredDate IS NOT NULL THEN 1 ELSE 0 END AS bit),
       RiskLevel = {[SchemaName]}.KWName(ao.RiskLevelID),
       wq.AnsweredBy, wq.AnsweredDate, wq.ReviewedBy, wq.ReviewedDate, wq.ReviewerComment,
       ValuesJson = (SELECT Field = {[SchemaName]}.KWName(v.FieldID), v.TextValue, v.NumberValue, v.DateValue,
                            [Option] = vo.AnswerText
                     FROM   {[SchemaName]}.Workbooks_Response_Values v
                     LEFT JOIN {[SchemaName]}.Workbooks_Answer_Options vo ON vo.Workbooks_Answer_OptionsID = v.Workbooks_Answer_OptionsID
                     WHERE  v.Workbooks_QuestionsID = wq.Workbooks_QuestionsID ORDER BY v.SortOrder FOR JSON PATH),
       wq.Notes, wq.Notes_History, wq.Modified, wq.ModifiedBy
FROM   {[SchemaName]}.Workbooks_Questions wq
JOIN   {[SchemaName]}.Workbooks w ON w.WorkbooksID = wq.WorkbooksID
LEFT JOIN {[SchemaName]}.Groups g ON g.GroupsID = wq.GroupsID
LEFT JOIN {[SchemaName]}.Workbooks_Answer_Options ao ON ao.Workbooks_Answer_OptionsID = wq.Workbooks_Answer_OptionsID;
GO
