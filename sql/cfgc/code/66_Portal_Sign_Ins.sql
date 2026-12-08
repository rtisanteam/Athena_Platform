-- Code: View  Portal_Sign_Ins  v1.0  The sign-in audit trail (Logins_AuditTrail) with the person, organisation, role and email, as the signed-in person may see it
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Sign_Ins AS
-- Rab, 7 Dec 2026: "who logs in to each portal, time, date and any useful info about the user". Every entry of the
-- sign-in audit trail: signed in, failed, locked, refused, codes sent and checked, passwords changed, organisation
-- switches, viewing as someone, timed out, registered on a public page. Detail holds what was recorded with it (the IP
-- address and browser for a sign-in); the portal splits it out. The Activity log's rule: organisation administrators
-- (and Full access) see their own organisation's entries, Portal Admins every organisation's (IsOtherOrg marks the others).
SELECT t.ID, EventDate = t.[DateTime], t.Action, t.Script, Account = t.UserName, t.KeyValue, Detail = t.NewValue,
       l.LoginsID, u.UsersID, Person = u.uFullName, Email = u.uEmailAddress, Role = {[SchemaName]}.KWName(u.uRoleID), JobTitle = u.uJobTitle,
       o.OrganisationsID, Organisation = o.oName, CompanyCode = o.oLoginCode, LastLogin = l.LastLogin,
       IsOtherOrg = CAST(CASE WHEN o.OrganisationsID = s.OrgID THEN 0 ELSE 1 END AS bit)
FROM   {[SchemaName]}.Logins_AuditTrail t
-- the login: named directly, or through the session (timed out, signed out, switched organisation); for a persona
-- entry KeyValue is the person viewed, so the login is found by the account that did it
LEFT JOIN {[SchemaName]}.Sessions ss ON t.TableName = 'Sessions' AND ss.SessionsID = t.KeyValue
OUTER APPLY (SELECT TOP 1 x.LoginsID, x.UsersID, x.OrganisationsID, x.LastLogin FROM {[SchemaName]}.Logins x
             WHERE x.LoginsID = CASE WHEN t.TableName = 'Logins' THEN t.KeyValue END OR x.LoginsID = ss.LoginsID
                OR (t.TableName NOT IN ('Logins', 'Sessions') AND x.LoginAccount = t.UserName)
             ORDER BY CASE WHEN x.LoginsID = CASE WHEN t.TableName = 'Logins' THEN t.KeyValue END OR x.LoginsID = ss.LoginsID THEN 0 ELSE 1 END) l
LEFT JOIN {[SchemaName]}.Users u ON u.UsersID = l.UsersID
LEFT JOIN {[SchemaName]}.Organisations o ON o.OrganisationsID = COALESCE(l.OrganisationsID, u.OrganisationsID)
CROSS JOIN (SELECT OrgID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20)),
                   Role  = CAST(COALESCE(SESSION_CONTEXT(N'{[SchemaName]}.RealRole'), SESSION_CONTEXT(N'{[SchemaName]}.Role')) AS varchar(50)),
                   Lvl   = CAST(SESSION_CONTEXT(N'{[SchemaName]}.Level') AS varchar(10))) s
WHERE  s.OrgID IS NOT NULL AND t.Action <> 'SessionPurge'   -- the system's own housekeeping
AND   (s.Role = 'PortalAdmin'
    OR (o.OrganisationsID = s.OrgID AND (s.Role = 'OrgAdmin' OR s.Lvl = 'Full')));
