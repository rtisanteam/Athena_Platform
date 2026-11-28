-- Code: Function  DHS_SqlDateExpr  v1.1  Data Harvester: SQL that reads a text column as a date (dd/mm/yyyy, yyyy-mm-dd, Excel serials ...)
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
---------------------------------------------------------------------------------------------- 5. reading dates and numbers
CREATE OR ALTER FUNCTION {[SchemaName]}.DHS_SqlDateExpr (@inColumn nvarchar(300))
RETURNS nvarchar(max)
AS
--[Purpose : SQL text that reads the raw text column @inColumn (already quoted, e.g. [C00020]) as a datetime:
--[          dd/mm/yyyy (and dd/mm/yyyy hh:mm), yyyy-mm-dd, dd Mon yyyy, or an Excel day number (20000-80000 = 1954-2119).
--[          Unreadable or empty = NULL. Used by the validation rules and the data store load, so both agree.
--[Version 1.0  10/11/26  Rab / Claude  Initial release
--[Version 1.1  28/11/26  Rab / Claude  yyyy-mm-dd read as a date first (style 23 does not convert straight to datetime: those dates were empty)
BEGIN
    DECLARE @x nvarchar(400) = N'LTRIM(RTRIM(' + @inColumn + N'))';
    RETURN N'(CASE WHEN NULLIF(' + @x + N', '''') IS NULL THEN NULL'
         + N' WHEN TRY_CONVERT(float, ' + @x + N') BETWEEN 20000 AND 80000 THEN DATEADD(day, FLOOR(TRY_CONVERT(float, ' + @x + N')), CAST(''18991230'' AS datetime))'
         + N' WHEN ' + @x + N' LIKE ''[12][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]%'' THEN TRY_CONVERT(datetime, TRY_CONVERT(date, LEFT(' + @x + N', 10), 23))'
         + N' ELSE COALESCE(TRY_CONVERT(datetime, ' + @x + N', 103), TRY_CONVERT(datetime, ' + @x + N', 106)) END)';
END
