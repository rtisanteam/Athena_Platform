-- Code: View  Portal_Activity_Log  v1.0  The activity log as the signed-in person may see it: their organisation's (organisation administrators), or every organisation's (Portal Admins)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Activity_Log AS
-- Activity_Log rows (sql/58_activity_log.sql, written by Activity_Record) for the Admin > Activity log screen.
--   organisation administrators (and Full access): their own organisation's rows
--   Portal Admins: every organisation's rows (IsOtherOrg marks the ones that are not the organisation they are in)
--   anyone else: nothing
SELECT a.ID, a.ActivityDate, a.OrganisationsID, a.OrgName, a.UsersID, a.UserID, a.UserName, a.Role, a.ViewingAs,
       a.ProcName, a.Command, a.Description, a.TargetID, a.TargetName, a.Outcome, a.Message, a.Details, a.Portal,
       IsOtherOrg = CAST(CASE WHEN a.OrganisationsID = s.OrgID THEN 0 ELSE 1 END AS bit)
FROM   {[SchemaName]}.Activity_Log a
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)),
                   Role  = CAST(COALESCE(SESSION_CONTEXT(N'{[SchemaName]}.RealRole'), SESSION_CONTEXT(N'{[SchemaName]}.Role')) AS varchar(50)),
                   Lvl   = CAST(SESSION_CONTEXT(N'{[SchemaName]}.Level') AS varchar(10))) s
WHERE  s.OrgID IS NOT NULL
AND   (s.Role = 'PortalAdmin'
    OR (a.OrganisationsID = s.OrgID AND (s.Role = 'OrgAdmin' OR s.Lvl = 'Full')));
