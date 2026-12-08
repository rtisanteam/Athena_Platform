-- Code: View  Portal_Sessions  v1.2  The sessions the signed-in person may see: their own, or (an administrator) everyone's in the organisation and below it
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Sessions AS
-- QwikWins stage 2: one row per session (a person's run through a course or form). A person sees their own sessions;
-- an organisation's administrator sees every session in it and in the organisations below it (1.1: John Elford sees his
-- community's results). A session belongs to the person's organisation; the workbook may be one above it.
-- IsMine: the person's own, the only ones they can answer.
SELECT w.Workbook_SessionsID, w.PlaybooksID, w.OrganisationsID, Organisation = wo.oName, Workbook = COALESCE(NULLIF(p.Title, ''), p.ShortName),
       PlaybookKind = ISNULL(p.PlaybookKind, 'Form'), w.UsersID, Person = COALESCE(u.uFullName, w.GuestName, w.GuestEmail), w.GuestEmail,
       w.Attempt, w.SessionStatus, w.CurrentStepKey, w.StartedDate, w.SubmittedDate, w.CompletedDate, w.IsSample,
       IsMine = CAST(CASE WHEN w.UsersID = s.Me THEN 1 ELSE 0 END AS bit),
       Answered = (SELECT COUNT(DISTINCT r.Playbooks_QuestionsID) FROM {[SchemaName]}.Workbook_Responses r WHERE r.Workbook_SessionsID = w.Workbook_SessionsID),
       Email = COALESCE(u.uEmailAddress, w.GuestEmail)   -- 1.2: for the administrators' Excel download of everyone's answers
FROM   {[SchemaName]}.Workbook_Sessions w
JOIN   {[SchemaName]}.Playbooks p ON p.PlaybooksID = w.PlaybooksID
JOIN   {[SchemaName]}.Organisations wo ON wo.OrganisationsID = w.OrganisationsID
LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = w.UsersID
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)), Me = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20)),
                   IsAdmin = CASE WHEN CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50)) IN ('OrgAdmin', 'PortalAdmin') THEN 1 ELSE 0 END) s
WHERE  s.OrgID IS NOT NULL
AND   (w.UsersID = s.Me
    OR s.IsAdmin = 1 AND w.OrganisationsID IN (SELECT d.OrganisationsID FROM {[SchemaName]}.Org_Descendants(s.OrgID) d));
