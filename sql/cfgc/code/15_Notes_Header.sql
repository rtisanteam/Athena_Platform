-- Code: Function  Notes_Header  v1.1  The first line of a notes history entry: when, and who (and whom they were viewing as)
CREATE OR ALTER FUNCTION {[SchemaName]}.Notes_Header (@inBy varchar(60))
RETURNS nvarchar(400)
AS
--[Purpose : the heading of an entry in a record's Notes_History, e.g.
--[              24 Nov 2026 20:21:05 · Rab Bassi (rbassi)
--[              24 Nov 2026 20:21:05 · Rab Bassi (rbassi) viewing as Nick Wright (nwright)
--[          From the portal: the person signed in, and the person they are viewing as when that is someone else;
--[          otherwise whoever ran it (@inBy).
--[1.0              24/11/26    Rab / Claude    Initial release
--[1.1              24/11/26    Rab / Claude    the signed-in person and whom they view as
BEGIN
    DECLARE @Real nvarchar(200), @As nvarchar(200),
            @RealID nvarchar(20) = CAST(SESSION_CONTEXT(N'{[SchemaName]}.RealUsersID') AS nvarchar(20)),
            @AsID nvarchar(20) = CAST(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') AS nvarchar(20));
    IF {[SchemaName]}.Session_IsPortal() = 1 BEGIN
        SELECT @Real = u.uFullName + N' (' + u.uLoginAccount + N')' FROM {[SchemaName]}.Users u WHERE u.UsersID = COALESCE(@RealID, @AsID);
        IF @RealID IS NOT NULL AND @AsID IS NOT NULL AND @RealID <> @AsID
            SELECT @As = u.uFullName + N' (' + u.uLoginAccount + N')' FROM {[SchemaName]}.Users u WHERE u.UsersID = @AsID;
    END
    RETURN FORMAT(GETDATE(), 'dd MMM yyyy HH:mm:ss', 'en-GB') + N' ' + NCHAR(183) + N' ' + COALESCE(@Real, @inBy, N'System')
         + CASE WHEN @As IS NOT NULL THEN N' viewing as ' + @As ELSE N'' END;
END
