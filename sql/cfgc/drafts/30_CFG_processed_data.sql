/*  30_CFG_processed_data.sql  (CFGC 6.11.13.025 - the processed base data: the AR calculations on the cleansed data)

    The data store holds the cleansed data as the client sent it (text). CFG.Data_Process_BaseData (a CodeStore template,
    sql/cfg/code/40) turns it into CFG.Data_Processed_BaseData: typed fields under normalised names plus every calculation
    of "Accounts Receivable Transactional Model - Scope Requirement" (Data calculations 4.00-4.23) and the extra columns
    of the AR Model workbook's Base Data sheet (invoice size, invoice or credit, billing delay). Data_Upload LOAD runs it.
    This script:
        1. CFG.Data_Process_Buckets (CodeStore): the bands the calculations put a number into - term range, aged debt,
           delinquent days age, invoice size, billing delay. The System organisation's rows are the defaults; an
           organisation with its own rows for a band set uses those instead (playbook 5.1-5.3 "Changed (see note)").
           A value falls in a band when FromValue <= value < ToValue (an empty end is open).
        2. the defaults, from the scope document (invoice size from the AR Model workbook; billing delay proposed)
        3. Data_Upload PROCESS (run the calculations again, e.g. after a band change)
    Data_Processed_BaseData itself is a plain table made by the procedure (it is rebuilt from the store on every run,
    some 100,000s of rows: a CodeStore table's row-by-row trigger would make that far too slow, and it needs no history).
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
---------------------------------------------------------------------------------------------- 1. the bands table
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @n sysname = 'Data_Process_Buckets',
        @c nvarchar(max) = N'CREATE TABLE {[SchemaName]}.{@TableName} (
{@KeyColumns}
    [BucketSet] varchar(30) NOT NULL,                   -- TermRange | AgedDebt | DelinquentDays | InvoiceSize | BillingDelay
    [SortOrder] int NOT NULL,
    [Label] varchar(40) NOT NULL,                       -- what the processed data shows, e.g. 16-30 days
    [FromValue] decimal(19,4) NULL,                     -- the band holds FromValue <= value < ToValue; empty = open
    [ToValue] decimal(19,4) NULL,
{@AuditColumns}
);';
IF EXISTS (SELECT 1 FROM CFG.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = @n AND CSVersion = 1.0)
    UPDATE CFG.CodeStore SET CSCodeString = @c, Modified = GETDATE(), ModifiedBy = 'Setup'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = @n AND CSVersion = 1.0 AND CSCodeString <> @c;
ELSE
    INSERT INTO CFG.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', @n, 1.0, 'The bands the AR calculations put a number into (term range, aged debt ...)', @c, GETDATE(), 'Setup');
EXEC CFG.CodeStore_InstallTable @n;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Data_Process_Buckets_Set')
    CREATE INDEX IX_Data_Process_Buckets_Set ON CFG.Data_Process_Buckets (OrganisationsID, BucketSet, SortOrder);
GO
---------------------------------------------------------------------------------------------- 2. the defaults (the System organisation)
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @B TABLE (BucketSet varchar(30), SortOrder int, Label varchar(40), FromValue decimal(19,4), ToValue decimal(19,4));
INSERT @B VALUES
    -- 4.06 term range (Due date - Invoice date): 0-15, 16-30, 31-45, 46-60, 61-90, >90 days
    ('TermRange', 1, '0-15 days', 0, 16), ('TermRange', 2, '16-30 days', 16, 31), ('TermRange', 3, '31-45 days', 31, 46),
    ('TermRange', 4, '46-60 days', 46, 61), ('TermRange', 5, '61-90 days', 61, 91), ('TermRange', 6, '> 90 days', 91, NULL),
    -- 4.20 aged debt (overdue days): 0-7, 8-30, 31-60, 61-90, >90 days
    ('AgedDebt', 1, '0-7 days', 0, 8), ('AgedDebt', 2, '8-30 days', 8, 31), ('AgedDebt', 3, '31-60 days', 31, 61),
    ('AgedDebt', 4, '61-90 days', 61, 91), ('AgedDebt', 5, '> 90 days', 91, NULL),
    -- 4.23 delinquent days age (days paid early or late): <-31, -30 to -16, -15 to -8, -7 to -1, 0, 1-7, 8-30, 31-60, 61-90, >90
    ('DelinquentDays', 1, '-31 days or more', NULL, -30), ('DelinquentDays', 2, '-30 to -16 days', -30, -15),
    ('DelinquentDays', 3, '-15 to -8 days', -15, -7), ('DelinquentDays', 4, '-7 to -1 days', -7, 0), ('DelinquentDays', 5, '0 days', 0, 1),
    ('DelinquentDays', 6, '1-7 days', 1, 8), ('DelinquentDays', 7, '8-30 days', 8, 31), ('DelinquentDays', 8, '31-60 days', 31, 61),
    ('DelinquentDays', 9, '61-90 days', 61, 91), ('DelinquentDays', 10, '> 90 days', 91, NULL),
    -- invoice size (the invoice value, credits by their size), as the AR Model workbook
    ('InvoiceSize', 1, '< 5,000', NULL, 5000), ('InvoiceSize', 2, '5,000 - 25,000', 5000, 25000),
    ('InvoiceSize', 3, '25,000 - 100,000', 25000, 100000), ('InvoiceSize', 4, '100,000 - 500,000', 100000, 500000),
    ('InvoiceSize', 5, '500,000 - 1,000,000', 500000, 1000000), ('InvoiceSize', 6, '> 1,000,000', 1000000, NULL),
    -- billing delay (Invoice date - Dispatch date): proposed, to confirm
    ('BillingDelay', 1, 'Invoiced before dispatch', NULL, 0), ('BillingDelay', 2, '0 days', 0, 1), ('BillingDelay', 3, '1-7 days', 1, 8),
    ('BillingDelay', 4, '8-30 days', 8, 31), ('BillingDelay', 5, '31-60 days', 31, 61), ('BillingDelay', 6, '> 60 days', 61, NULL);
-- a band set already there is left as it is (it may have been changed)
INSERT INTO CFG.Data_Process_Buckets (StatusID, OrganisationsID, BucketSet, SortOrder, Label, FromValue, ToValue, Created, CreatedBy)
SELECT @Active, @Sys, b.BucketSet, b.SortOrder, b.Label, b.FromValue, b.ToValue, GETDATE(), 'Setup'
FROM   @B b
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Data_Process_Buckets x WHERE x.OrganisationsID = @Sys AND x.BucketSet = b.BucketSet)
ORDER  BY b.BucketSet, b.SortOrder;
GO
---------------------------------------------------------------------------------------------- 3. permissions
DELETE CFG.Security_Permissions WHERE (ProcName = 'Data_Upload' AND Command = 'PROCESS') OR (ProcName = 'Notes_Save' AND Command = 'Data_Process_Buckets');
INSERT INTO CFG.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('Data_Upload', 'PROCESS', 'Write', 'Work out the AR calculations on the loaded data (base data)', GETDATE(), 'System'),
       ('Notes_Save', 'Data_Process_Buckets', 'Write', 'Notes on a band of the AR calculations', GETDATE(), 'System');
GO
SELECT BucketSet, Bands = COUNT(*) FROM CFG.Data_Process_Buckets GROUP BY BucketSet ORDER BY BucketSet;
GO
