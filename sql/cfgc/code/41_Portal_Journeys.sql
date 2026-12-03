-- Code: View  Portal_Journeys  v1.2  The courses and forms the signed-in person can take, with their own latest session
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Journeys AS
-- QwikWins stage 2 (docs/qwikwins-journeys-design.md): workbooks that people take one by one (RunMode PerPerson), for
-- everyone in the organisation that made it AND in every organisation below it (1.1, Rab 3 Dec 2026: John Elford's
-- organisation makes the course; the JE-Recovery Learning System community below it takes it). The person's own latest
-- session (attempt, status, how far) comes with each, so the shop can offer Start, Carry on or My results.
-- Taken = how many people have submitted it (administrators only). OfferedBy: the organisation that offers it.
SELECT p.PlaybooksID, p.OrganisationsID, OfferedBy = o.oName, IsOwn = CAST(CASE WHEN p.OrganisationsID = s.OrgID THEN 1 ELSE 0 END AS bit),
       DesignID = p.SourcePlaybooksID,   -- 1.2: the Library playbook it was made from (the forms builder)
       Name = COALESCE(NULLIF(p.Title, ''), p.ShortName), p.ShortName, p.Description, p.Summary,
       PlaybookKind = ISNULL(p.PlaybookKind, 'Form'), p.RunMode, Version = CONCAT(p.VersionMajor, '.', p.VersionMinor), p.Price, p.Currency,
       Questions  = (SELECT COUNT(*) FROM {[SchemaName]}.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID AND q.IsIncluded = 1
                     AND ISNULL(q.QuestionType, 'Choice') NOT IN ('Info', 'Content')),
       MySessions = (SELECT COUNT(*) FROM {[SchemaName]}.Workbook_Sessions w WHERE w.PlaybooksID = p.PlaybooksID AND w.UsersID = s.Me),
       MyResults  = (SELECT COUNT(*) FROM {[SchemaName]}.Workbook_Sessions w WHERE w.PlaybooksID = p.PlaybooksID AND w.UsersID = s.Me AND w.SessionStatus IN ('Submitted', 'Complete')),
       m.Workbook_SessionsID, m.SessionStatus, m.Attempt, m.StartedDate, m.SubmittedDate,
       Answered   = (SELECT COUNT(DISTINCT r.Playbooks_QuestionsID) FROM {[SchemaName]}.Workbook_Responses r WHERE r.Workbook_SessionsID = m.Workbook_SessionsID),
       Taken      = CASE WHEN s.IsAdmin = 1 THEN (SELECT COUNT(DISTINCT COALESCE(w.UsersID, w.GuestEmail)) FROM {[SchemaName]}.Workbook_Sessions w
                                                  WHERE w.PlaybooksID = p.PlaybooksID AND w.SessionStatus IN ('Submitted', 'Complete')) END
FROM   {[SchemaName]}.Playbooks p
JOIN   {[SchemaName]}.Organisations o ON o.OrganisationsID = p.OrganisationsID
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)), Me = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20)),
                   IsAdmin = CASE WHEN CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50)) IN ('OrgAdmin', 'PortalAdmin') THEN 1 ELSE 0 END) s
OUTER APPLY (SELECT TOP 1 w.Workbook_SessionsID, w.SessionStatus, w.Attempt, w.StartedDate, w.SubmittedDate
             FROM {[SchemaName]}.Workbook_Sessions w WHERE w.PlaybooksID = p.PlaybooksID AND w.UsersID = s.Me ORDER BY w.Attempt DESC, w.ID DESC) m
WHERE  s.OrgID IS NOT NULL AND p.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') AND p.RunMode = 'PerPerson'
AND    EXISTS (SELECT 1 FROM {[SchemaName]}.Org_Descendants(p.OrganisationsID) d WHERE d.OrganisationsID = s.OrgID);
