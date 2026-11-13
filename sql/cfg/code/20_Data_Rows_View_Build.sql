-- Code: Procedure  Data_Rows_View_Build  v1.1  Rebuilds Data_Rows_View over every data set's raw view
--[1.0  11/11/26  Rab / Claude  one view over every raw data view, with the fields the portal shows (sql/cfg/23)
--[1.1  13/11/26  Rab / Claude  adds RawRowID (when the raw table has it) so a row can be accepted or excluded
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Rows_View_Build AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sql nvarchar(max);
    -- each data set's organisation is written into its branch, so a filter on one organisation reads only its own rows
    SELECT @sql = STRING_AGG(CAST(CONCAT(
        'SELECT OrganisationsID = CAST(''', s.OrganisationsID, ''' AS nvarchar(20)), ReportType, ',
        CASE WHEN COL_LENGTH('{[SchemaName]}.' + v.name, 'RawRowID') IS NOT NULL THEN 'RawRowID' ELSE 'RawRowID = CAST(NULL AS int)' END, ', ',
        'DataValidationStatus, DataValidation, SourceFileName, ',
        'Invoice_Number, CustomerID, Customer_Name, Country, Region, Invoice_Currency, Invoice_Value, Invoice_Date, Due_Date, Payment_Date, ',
        'Terms_of_Payment, Payment_Method, Factored FROM {[SchemaName]}.', QUOTENAME(v.name))
        AS nvarchar(max)), CONCAT(CHAR(10), 'UNION ALL '))
    FROM   sys.views v
    JOIN   {[SchemaName]}.Data_Sources_View s ON v.name = CONCAT('DHS_AData_Raw_View_', s.ReportOwner, '_', s.ReportType)
    WHERE  v.schema_id = SCHEMA_ID('{[SchemaName]}');
    SET @sql = CONCAT('CREATE OR ALTER VIEW {[SchemaName]}.Data_Rows_View AS', CHAR(10), '--[built by {[SchemaName]}.Data_Rows_View_Build]', CHAR(10), ISNULL(@sql,
                      'SELECT CAST(NULL AS nvarchar(20)) OrganisationsID, CAST(NULL AS varchar(50)) ReportType, CAST(NULL AS int) RawRowID, CAST(NULL AS varchar(20)) DataValidationStatus, CAST(NULL AS varchar(2000)) DataValidation, CAST(NULL AS varchar(260)) SourceFileName, CAST(NULL AS varchar(100)) Invoice_Number, CAST(NULL AS varchar(100)) CustomerID, CAST(NULL AS varchar(200)) Customer_Name, CAST(NULL AS varchar(100)) Country, CAST(NULL AS varchar(100)) Region, CAST(NULL AS varchar(10)) Invoice_Currency, CAST(NULL AS varchar(50)) Invoice_Value, CAST(NULL AS varchar(50)) Invoice_Date, CAST(NULL AS varchar(50)) Due_Date, CAST(NULL AS varchar(50)) Payment_Date, CAST(NULL AS varchar(100)) Terms_of_Payment, CAST(NULL AS varchar(100)) Payment_Method, CAST(NULL AS varchar(50)) Factored WHERE 1 = 0'));
    EXEC (@sql);
    IF OBJECT_ID('{[SchemaName]}.Portal_Data_Rows') IS NOT NULL EXEC sp_refreshview '{[SchemaName]}.Portal_Data_Rows';
END
