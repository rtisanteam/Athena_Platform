-- Code: Function  DHS_SqlNumberExpr  v1.0  Data Harvester: SQL that reads a text column as a number (currency signs, thousands, brackets)
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER FUNCTION {[SchemaName]}.DHS_SqlNumberExpr (@inColumn nvarchar(300))
RETURNS nvarchar(max)
AS
--[Purpose : SQL text that reads the raw text column @inColumn (already quoted) as a number: allows thousands separators,
--[          spaces, a pound sign and (1,234.00) for negatives. Unreadable or empty = NULL.
--[Version 1.0  10/11/26  Rab / Claude  Initial release
BEGIN
    DECLARE @x nvarchar(500) = N'REPLACE(REPLACE(LTRIM(RTRIM(' + @inColumn + N')), '' '', ''''), NCHAR(163), '''')';
    RETURN N'(CASE WHEN NULLIF(LTRIM(RTRIM(' + @inColumn + N')), '''') IS NULL THEN NULL'
         + N' WHEN ' + @x + N' LIKE ''(%)'' THEN -1 * TRY_CONVERT(float, TRY_CONVERT(money, REPLACE(REPLACE(' + @x + N', ''('', ''''), '')'', '''')))'
         + N' ELSE TRY_CONVERT(float, TRY_CONVERT(money, ' + @x + N')) END)';
END
