-- Code: View  Portal_Support_Messages  v1.0  The conversation on each ticket the signed-in person may see (who, when, mine or not)
CREATE OR ALTER VIEW {[SchemaName]}.Portal_Support_Messages AS
-- Only messages on tickets in Portal_Support_Tickets (the same access). IsMine: written by the real signed-in person
-- (shown on the right); everyone else's on the left.
SELECT m.Support_MessagesID, m.Support_TicketsID, m.AuthorUsersID, Author = u.uFullName, m.FromSupport, m.Body, m.StatusChange, m.Created,
       IsMine = CAST(CASE WHEN m.AuthorUsersID = COALESCE(CAST(SESSION_CONTEXT(N'{[SchemaName]}.RealUsersID') AS nvarchar(20)),
                                                          CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20))) THEN 1 ELSE 0 END AS bit)
FROM   {[SchemaName]}.Support_Messages m
JOIN   {[SchemaName]}.Portal_Support_Tickets t ON t.Support_TicketsID = m.Support_TicketsID
LEFT   JOIN {[SchemaName]}.Users u ON u.UsersID = m.AuthorUsersID;
