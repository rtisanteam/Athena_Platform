-- Code: View  Portal_Support_Tickets  v1.0  The support tickets the signed-in person may see, with labels, names and an unread flag
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Support_Tickets AS
-- Who sees what:
--   everyone: the tickets they raised;
--   Org Admins (and Full access): their organisation's tickets, to follow (they cannot answer);
--   support staff (Portal Admins): every ticket in the product.
-- Always the real person: a Portal Admin viewing as someone still sees as themselves.
-- Unread: something new from the other side since this person last opened it (drives the bell). Org Admins following
-- someone else's ticket are not notified.
SELECT t.Support_TicketsID, t.TicketNumber, t.Subject, t.PageUrl, t.OrganisationsID,
       Organisation  = o.oName,
       Type          = ty.kName,  TypeLabel     = COALESCE(NULLIF(ty.kDescription, ''), ty.kName),
       Category      = ca.kName,  CategoryLabel = COALESCE(NULLIF(ca.kDescription, ''), ca.kName),
       Status        = st.kName,  StatusLabel   = COALESCE(NULLIF(st.kDescription, ''), st.kName),
       t.RaisedByUsersID, RaisedBy = u.uFullName,
       t.Created, t.LastMessageDate, t.LastFromSupport, t.ClosedDate,
       IsMine        = CAST(CASE WHEN t.RaisedByUsersID = v.Me THEN 1 ELSE 0 END AS bit),
       ViewerIsSupport = v.IsSupport,
       IsUnread      = CAST(CASE WHEN t.RaisedByUsersID = v.Me
                                 THEN CASE WHEN t.LastFromSupport = 1 AND t.LastMessageDate > ISNULL(t.RaiserReadDate, '19000101') THEN 1 ELSE 0 END
                                 WHEN v.IsSupport = 1
                                 THEN CASE WHEN t.LastFromSupport = 0 AND t.LastMessageDate > ISNULL(t.SupportReadDate, '19000101') THEN 1 ELSE 0 END
                                 ELSE 0 END AS bit),
       Messages      = (SELECT COUNT(*) FROM {[SchemaName]}.Support_Messages m WHERE m.Support_TicketsID = t.Support_TicketsID AND m.Body IS NOT NULL)
FROM   {[SchemaName]}.Support_Tickets t
JOIN   {[SchemaName]}.Keywords ty ON ty.KeywordsID = t.TypeID
JOIN   {[SchemaName]}.Keywords ca ON ca.KeywordsID = t.CategoryID
JOIN   {[SchemaName]}.Keywords st ON st.KeywordsID = t.TicketStatusID
LEFT   JOIN {[SchemaName]}.Users u ON u.UsersID = t.RaisedByUsersID
LEFT   JOIN {[SchemaName]}.Organisations o ON o.OrganisationsID = t.OrganisationsID
CROSS  JOIN (SELECT Me        = COALESCE(CAST(SESSION_CONTEXT(N'{[SchemaName]}.RealUsersID') AS nvarchar(20)), CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20))),
                    MyOrg     = COALESCE(CAST(SESSION_CONTEXT(N'{[SchemaName]}.RealOrgID') AS nvarchar(20)), CAST(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') AS nvarchar(20))),
                    IsAdmin   = CASE WHEN CAST(SESSION_CONTEXT(N'{[SchemaName]}.Level') AS varchar(10)) = 'Full'
                                       OR CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50)) IN ('OrgAdmin', 'PortalAdmin') THEN 1 ELSE 0 END,
                    IsSupport = CAST(CASE WHEN COALESCE(CAST(SESSION_CONTEXT(N'{[SchemaName]}.RealRole') AS varchar(50)), CAST(SESSION_CONTEXT(N'{[SchemaName]}.Role') AS varchar(50))) = 'PortalAdmin'
                                          THEN 1 ELSE 0 END AS bit)) v
WHERE  v.Me IS NOT NULL
AND   (t.RaisedByUsersID = v.Me OR v.IsSupport = 1 OR (v.IsAdmin = 1 AND t.OrganisationsID = v.MyOrg));
