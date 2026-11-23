-- Code: Function  Notes_Header  v1.0  The first line of a notes history entry: when, and who (name and user ID)
CREATE OR ALTER FUNCTION {[SchemaName]}.Notes_Header (@inBy varchar(60))
RETURNS nvarchar(300)
AS
--[Purpose : the heading of an entry in a record's Notes_History, e.g. "24 Nov 2026 20:21:05 · Rab Bassi (rbassi)".
--[          From the portal: the signed-in person; otherwise whoever ran it (@inBy).
--[1.0              24/11/26    Rab / Claude    Initial release
BEGIN
    DECLARE @Who nvarchar(200);
    SELECT @Who = u.uFullName + N' (' + u.uLoginAccount + N')'
    FROM   {[SchemaName]}.Users u
    WHERE  u.UsersID = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20)) AND {[SchemaName]}.Session_IsPortal() = 1;
    RETURN FORMAT(GETDATE(), 'dd MMM yyyy HH:mm:ss', 'en-GB') + N' ' + NCHAR(183) + N' ' + COALESCE(@Who, @inBy, N'System');
END
