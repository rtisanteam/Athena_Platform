-- Code: Procedure  Data_Rows_View_Build  v1.4  Rebuilds Data_Rows_View over every data set's raw view
--[1.0  11/11/26  Rab / Claude  one view over every raw data view, with the fields the portal shows (sql/cfg/23)
--[1.1  13/11/26  Rab / Claude  adds RawRowID (when the raw table has it) so a row can be included or excluded
--[1.2  20/11/26  Rab / Claude  a data set without one of the standard field names shows it empty instead of breaking the view
--[                             (a column map built from a client file names its fields as the person chose)
--[1.3  21/11/26  Rab / Claude  a standard field is found ignoring _ and case (InvoiceDate shows as Invoice_Date)
--[1.4  21/11/26  Rab / Claude  SourceRowNumber: the row the record was on in the file
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Rows_View_Build AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sql nvarchar(max);
    -- the field names the portal shows (and the checks use), in order
    DECLARE @F TABLE (Ord int, Name sysname, Typ varchar(30));
    INSERT @F VALUES (1, 'Invoice_Number', 'varchar(100)'), (2, 'CustomerID', 'varchar(100)'), (3, 'Customer_Name', 'varchar(200)'),
                     (4, 'Country', 'varchar(100)'), (5, 'Region', 'varchar(100)'), (6, 'Invoice_Currency', 'varchar(10)'),
                     (7, 'Invoice_Value', 'varchar(50)'), (8, 'Invoice_Date', 'varchar(50)'), (9, 'Due_Date', 'varchar(50)'),
                     (10, 'Payment_Date', 'varchar(50)'), (11, 'Terms_of_Payment', 'varchar(100)'), (12, 'Payment_Method', 'varchar(100)'),
                     (13, 'Factored', 'varchar(50)');
    -- each data set's organisation is written into its branch, so a filter on one organisation reads only its own rows
    SELECT @sql = STRING_AGG(CAST(CONCAT(
        'SELECT OrganisationsID = CAST(''', s.OrganisationsID, ''' AS nvarchar(20)), ReportType, ',
        CASE WHEN COL_LENGTH('{[SchemaName]}.' + v.name, 'RawRowID') IS NOT NULL THEN 'RawRowID' ELSE 'RawRowID = CAST(NULL AS int)' END, ', ',
        'DataValidationStatus, DataValidation, SourceFileName, ',
        CASE WHEN COL_LENGTH('{[SchemaName]}.' + v.name, 'SourceRowNumber') IS NOT NULL THEN 'SourceRowNumber' ELSE 'SourceRowNumber = CAST(NULL AS int)' END, ', ',
        c.Cols,
        ' FROM {[SchemaName]}.', QUOTENAME(v.name))
        AS nvarchar(max)), CONCAT(CHAR(10), 'UNION ALL '))
    FROM   sys.views v
    JOIN   {[SchemaName]}.Data_Sources_View s ON v.name = CONCAT('DHS_AData_Raw_View_', s.ReportOwner, '_', s.ReportType)
    CROSS APPLY (SELECT Cols = STRING_AGG(x.e, ', ') WITHIN GROUP (ORDER BY x.Ord)
                 FROM (SELECT f.Ord, e = CAST(CASE WHEN a.name IS NOT NULL THEN CONCAT(QUOTENAME(f.Name), ' = ', QUOTENAME(a.name))
                                                   ELSE CONCAT(QUOTENAME(f.Name), ' = CAST(NULL AS ', f.Typ, ')') END AS nvarchar(max))
                       FROM @F f
                       -- the data set's own field, found ignoring _ and case (InvoiceDate for Invoice_Date)
                       OUTER APPLY (SELECT TOP 1 c.name FROM sys.columns c
                                    WHERE c.object_id = v.object_id AND REPLACE(c.name, '_', '') = REPLACE(f.Name, '_', '')) a) x) c
    WHERE  v.schema_id = SCHEMA_ID('{[SchemaName]}');
    SET @sql = CONCAT('CREATE OR ALTER VIEW {[SchemaName]}.Data_Rows_View AS', CHAR(10), '--[built by {[SchemaName]}.Data_Rows_View_Build]', CHAR(10), ISNULL(@sql,
                      'SELECT CAST(NULL AS nvarchar(20)) OrganisationsID, CAST(NULL AS varchar(50)) ReportType, CAST(NULL AS int) RawRowID, CAST(NULL AS varchar(20)) DataValidationStatus, CAST(NULL AS varchar(2000)) DataValidation, CAST(NULL AS varchar(260)) SourceFileName, CAST(NULL AS int) SourceRowNumber, CAST(NULL AS varchar(100)) Invoice_Number, CAST(NULL AS varchar(100)) CustomerID, CAST(NULL AS varchar(200)) Customer_Name, CAST(NULL AS varchar(100)) Country, CAST(NULL AS varchar(100)) Region, CAST(NULL AS varchar(10)) Invoice_Currency, CAST(NULL AS varchar(50)) Invoice_Value, CAST(NULL AS varchar(50)) Invoice_Date, CAST(NULL AS varchar(50)) Due_Date, CAST(NULL AS varchar(50)) Payment_Date, CAST(NULL AS varchar(100)) Terms_of_Payment, CAST(NULL AS varchar(100)) Payment_Method, CAST(NULL AS varchar(50)) Factored WHERE 1 = 0'));
    EXEC (@sql);
    IF OBJECT_ID('{[SchemaName]}.Portal_Data_Rows') IS NOT NULL EXEC sp_refreshview '{[SchemaName]}.Portal_Data_Rows';
END
