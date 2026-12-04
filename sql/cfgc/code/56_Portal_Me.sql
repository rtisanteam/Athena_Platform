-- Code: View  Portal_Me  v1.0  The signed-in person: their role and the view they see (simple or detailed)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Me AS
-- Rab, 4 Dec 2026: the simple view (the actions a person needs to take) or the detailed view (the whole portal). Their
-- own choice (Users.uViewMode), else by role: administrators Detailed, everyone else Simple. The ACTIVE person (a
-- persona shows what that person would see).
SELECT u.UsersID, u.uFirstName AS FirstName, u.uFullName AS FullName, s.Role,
       IsAdmin    = CAST(CASE WHEN s.Role IN ('OrgAdmin', 'PortalAdmin') OR s.Level = 'Full' THEN 1 ELSE 0 END AS bit),
       ViewMode   = COALESCE(u.uViewMode, CASE WHEN s.Role IN ('OrgAdmin', 'PortalAdmin') OR s.Level = 'Full' THEN 'Detailed' ELSE 'Simple' END),
       ViewChosen = CAST(CASE WHEN u.uViewMode IS NOT NULL THEN 1 ELSE 0 END AS bit)
FROM   (SELECT Me = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20)), Role = CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50)),
               Level = CAST(SESSION_CONTEXT(N'{[SchemaName]}.Level') AS varchar(10))) s
JOIN   {[SchemaName]}.Users u ON u.UsersID = s.Me;
