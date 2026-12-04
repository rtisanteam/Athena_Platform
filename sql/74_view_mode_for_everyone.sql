/*  74_view_mode_for_everyone.sql  (Athena-CE, CFGC and QwikWins, 4 Dec 2026)

    Rab, 4 Dec 2026: "why don't we have the uViewMode for all users" ... "actually make the default simple for all".
    Every user's view is written on their record, and everyone starts on the simple view (My actions), administrators
    included; anyone changes it for themselves under their name (User_Preference: Simple or Detailed).
      1. uViewMode gets a default of 'Simple' (DF_<schema>_Users_uViewMode), so every new user has it, however added;
      2. every user without one gets 'Simple' now.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @s sysname, @sql nvarchar(max), @n int;
BEGIN TRAN;
DECLARE sc CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.schemas WHERE name IN ('ACE', 'CFG', 'QWS') AND COL_LENGTH(name + '.Users', 'uViewMode') IS NOT NULL;
OPEN sc; FETCH sc INTO @s;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.default_constraints d JOIN sys.columns c ON c.object_id = d.parent_object_id AND c.column_id = d.parent_column_id
                   WHERE d.parent_object_id = OBJECT_ID(@s + '.Users') AND c.name = 'uViewMode')
    BEGIN
        SET @sql = N'ALTER TABLE ' + @s + N'.Users ADD CONSTRAINT ' + QUOTENAME('DF_' + @s + '_Users_uViewMode') + N' DEFAULT (''Simple'') FOR uViewMode';
        EXEC (@sql);
    END
    SET @sql = N'UPDATE ' + @s + N'.Users SET uViewMode = ''Simple'' WHERE uViewMode IS NULL; SELECT @n = @@ROWCOUNT;';
    EXEC sp_executesql @sql, N'@n int OUTPUT', @n = @n OUTPUT;
    PRINT CONCAT(@s, ': ', @n, ' user(s) set to the simple view');
    FETCH sc INTO @s;
END
CLOSE sc; DEALLOCATE sc;
COMMIT;
