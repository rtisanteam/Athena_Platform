-- Code: Procedure  Data_Process_BaseData  v1.0  The AR calculations on a data set's cleansed data, into Data_Processed_BaseData
/*  Reads the data set's data store (DHS_AData_Store_<owner>_<type>: the rows that passed the checks or were included,
    held as text under the client's own field names) and writes {[SchemaName]}.Data_Processed_BaseData: one row per
    invoice with typed fields under normalised names and the calculations of "Accounts Receivable Transactional Model -
    Scope Requirement" (Data calculations), plus the extra columns of the AR Model workbook's Base Data sheet.

    Fields are found by name, ignoring _ and capitals (e.g. Invoice_Date, InvoiceDate, INVOICE DATE); see @F for the names
    each one accepts. Text is read as dates and numbers the way the checks read it (DHS_SqlDateExpr, DHS_SqlNumberExpr).
    The client's other fields are kept, as JSON, in Attributes.

    The end date of the data (overdue, aged debt) is the data date given when each file was uploaded.
    Bands come from Data_Process_Buckets: the organisation's own rows for a band set, otherwise the System defaults.
    Term taken of an unpaid invoice: Data_Sets.UnpaidTermTaken - Blank (default) or ToDataDate (playbook 5.4).

    Calculations (normalised names; the scope document's names in brackets):
        IsPaid (PAID?)                    a payment date = paid
        IsCredit (INVOICE OR CREDIT)      invoice value below zero
        Term (TERM)                       Due date - Invoice date
        TermTaken (TERM TAKEN)            Payment date - Invoice date; unpaid: blank, or Data date - Invoice date
        DelinquentDays (DD)               Term taken - Term
        AmountTerm (AMOUNT*TERM), AmountTermTaken (AMOUNT*TERM TAKEN)   Invoice value x Term / Term taken
        TermRange (TERM RANGE)            Term in the TermRange bands
        InvoiceYear / Month / Week (ISO) / DayOfMonth / Weekday (+ WeekdayNo, 1 = Monday): the invoice date
        PaymentYear / Month / Week / DayOfMonth / Weekday (+ WeekdayNo): the payment date
        WhenPaid (WHEN PAID?)             Paid late | Paid on time | Paid early | Unpaid
        DueStatus (NOT DUE OR OVERDUE)    Overdue (unpaid, due before the data date) | Not due | Paid
        OverdueDays (OVERDUE DAYS)        Overdue: Data date - Due date, otherwise 0
        AgedDebt (AGED DEBT)              Overdue days in the AgedDebt bands, otherwise Paid or not due
        DaysPaidEarly, DaysPaidLate       Term taken - Term when paid early / late, otherwise 0
        DelinquentDaysAge                 a paid invoice's delinquent days in the DelinquentDays bands, otherwise Unpaid
        InvoiceSizeBand (INVOICE SIZE)    the invoice value (credits by their size) in the InvoiceSize bands
        BillingDelay, AmountBillingDelay, BillingDelayRange   Invoice date - Dispatch date (when there is one)

    The table is made here (not a CodeStore table: it is rebuilt from the store on every run, too many rows for a row-by-row
    trigger, and it needs no history). A data set's rows are replaced in one transaction.
    EXEC {[SchemaName]}.Data_Process_BaseData @inWorkbookID = '...'      (or @inOrganisationID)
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Process_BaseData (
        @inWorkbookID       nvarchar(20) = null,            -- the workbook (its organisation's data set)
        @inOrganisationID   nvarchar(20) = null,            -- or the organisation
        @inBy               varchar(60)  = 'System'
)
as
--[Purpose : the AR calculations on a data set's cleansed data, into Data_Processed_BaseData
--[1.0              21/11/26    Rab / Claude    Initial release (CFGC 6.11.13.025)
set nocount on
set xact_abort on
declare @Org nvarchar(20) = @inOrganisationID, @Owner varchar(50), @Type varchar(70), @Unpaid varchar(20), @Store nvarchar(300),
        @StorePlain nvarchar(300), @sql nvarchar(max), @Sel nvarchar(max), @Attr nvarchar(max), @n int, @Now datetime = getdate(),
        @Sys nvarchar(20) = {[SchemaName]}.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
if @Org is null select @Org = OrganisationsID from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID
select @Owner = ReportOwner, @Type = ReportType, @Unpaid = isnull(UnpaidTermTaken, 'Blank') from {[SchemaName]}.Data_Sets where OrganisationsID = @Org
if @Type is null BEGIN raiserror('No data set for this organisation.', 16, 1); return 1; END
select @StorePlain = concat('{[SchemaName]}.DHS_AData_Store_', @Owner, '_', @Type),
       @Store = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Store_', @Owner, '_', @Type)))
if object_id(@StorePlain) is null BEGIN raiserror('Load the data first: the data store is empty.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- the table
-- rebuilt when an older layout is found (its rows are all worked out again on the next run anyway)
if object_id('{[SchemaName]}.Data_Processed_BaseData') is not null and col_length('{[SchemaName]}.Data_Processed_BaseData', 'BillingDelayRange') is null
    drop table {[SchemaName]}.Data_Processed_BaseData
if object_id('{[SchemaName]}.Data_Processed_BaseData') is null BEGIN
    create table {[SchemaName]}.Data_Processed_BaseData (
        ID bigint identity(1, 1) not null constraint PK_Data_Processed_BaseData primary key,
        -- where it came from
        OrganisationsID nvarchar(20) not null, ReportOwner varchar(50) not null, ReportType varchar(70) not null,
        SourceFileName varchar(200) null, SourceRowNumber int null, DataDate date null,     -- the end date of the data (the file's data date)
        DataValidationStatus varchar(10) null, DataValidation varchar(2000) null,
        -- the invoice (must have, then nice to have)
        InvoiceNumber varchar(100) null, CustomerID varchar(100) null, CustomerName nvarchar(200) null,
        InvoiceValue decimal(19,4) null, InvoiceDate date null, DueDate date null, PaymentDate date null, PaidValue decimal(19,4) null,
        InvoiceCurrency varchar(10) null, Country varchar(100) null, Region varchar(100) null, BusinessUnit varchar(100) null,
        AccountManager varchar(100) null, PaymentTerms varchar(100) null, ProductDescription varchar(200) null,
        PaymentMethod varchar(50) null, IsFactored bit null, DispatchDate date null,
        Attributes nvarchar(max) null,                                                      -- the client's other fields, as JSON
        -- the calculations
        IsPaid bit not null, IsCredit bit not null, InvoiceSizeBand varchar(40) null,
        Term int null, TermTaken int null, DelinquentDays int null,
        AmountTerm decimal(19,4) null, AmountTermTaken decimal(19,4) null, TermRange varchar(40) null,
        InvoiceYear int null, InvoiceMonth int null, InvoiceWeek int null, InvoiceDayOfMonth int null, InvoiceWeekday varchar(10) null, InvoiceWeekdayNo int null,
        PaymentYear int null, PaymentMonth int null, PaymentWeek int null, PaymentDayOfMonth int null, PaymentWeekday varchar(10) null, PaymentWeekdayNo int null,
        WhenPaid varchar(20) not null, DueStatus varchar(10) not null, OverdueDays int not null, AgedDebt varchar(40) null,
        DaysPaidEarly int not null, DaysPaidLate int not null, DelinquentDaysAge varchar(40) null,
        BillingDelay int null, AmountBillingDelay decimal(19,4) null, BillingDelayRange varchar(40) null,
        ProcessedDate datetime not null, ProcessedBy varchar(60) null
    )
    create index IX_Data_Processed_BaseData_Set on {[SchemaName]}.Data_Processed_BaseData (OrganisationsID, ReportType)
END

---------------------------------------------------------------------------------------------- the fields, found by name
-- Field, how to read it, the names it accepts (lower case, without _ or spaces), first found wins
declare @F table (Ord int, Field sysname, Kind char(1), Names varchar(400), Col sysname null)
insert @F (Ord, Field, Kind, Names) values
    (1, 'InvoiceNumber', 'T', 'invoicenumber|invoiceno|invoicenum|invoiceid|documentnumber|docnumber|invoice'),
    (2, 'CustomerID', 'T', 'customerid|customerno|customernumber|customercode|accountnumber|accountno'),
    (3, 'CustomerName', 'T', 'customername|customer|name|accountname'),
    (4, 'InvoiceValue', 'N', 'invoicevalue|invoiceamount|amount|value|grossvalue'),
    (5, 'InvoiceDate', 'D', 'invoicedate|documentdate|docdate'),
    (6, 'DueDate', 'D', 'duedate|paymentduedate'),
    (7, 'PaymentDate', 'D', 'paymentdate|paiddate|datepaid|clearingdate'),
    (8, 'PaidValue', 'N', 'paidvalue|invoicepaidvalue|amountpaid|paidamount'),
    (9, 'InvoiceCurrency', 'T', 'invoicecurrency|currency|currencycode'),
    (10, 'Country', 'T', 'country'),
    (11, 'Region', 'T', 'region'),
    (12, 'BusinessUnit', 'T', 'businessunit|businesstype|division'),
    (13, 'AccountManager', 'T', 'accountmanager|accountowner|salesperson|salesrep'),
    (14, 'PaymentTerms', 'T', 'paymentterms|paymentterm|termsofpayment|resellertermsofpayment|terms'),
    (15, 'ProductDescription', 'T', 'productdescription|description|descriptionengagement|descriptionengagementcode|product'),
    (16, 'PaymentMethod', 'T', 'paymentmethod'),
    (17, 'Factored', 'T', 'factored|isfactored'),
    (18, 'DispatchDate', 'D', 'dispatchdate|despatchdate|deliverydate|servicedate')
declare @Cols table (name sysname, k varchar(200), column_id int)
insert @Cols select name, lower(replace(replace(name, '_', ''), ' ', '')), column_id from sys.columns where object_id = object_id(@StorePlain)
update f set Col = (select top 1 c.name from string_split(f.Names, '|', 1) s join @Cols c on c.k = s.value
                    where not exists (select 1 from @F x where x.Col = c.name) order by s.ordinal)
from @F f
-- (one field at a time, so a column is used once: the update above runs as one statement, so make the order hold)
declare @i int = 1
while @i <= 18 BEGIN
    update f set Col = (select top 1 c.name from string_split(f.Names, '|', 1) s join @Cols c on c.k = s.value
                        where not exists (select 1 from @F x where x.Col = c.name and x.Ord < f.Ord) order by s.ordinal)
    from @F f where f.Ord = @i
    set @i += 1
END
if exists (select 1 from @F where Field in ('InvoiceNumber', 'CustomerID', 'InvoiceValue', 'InvoiceDate', 'DueDate') and Col is null) BEGIN
    declare @Missing nvarchar(400) = (select string_agg(Field, ', ') from @F where Field in ('InvoiceNumber', 'CustomerID', 'InvoiceValue', 'InvoiceDate', 'DueDate') and Col is null)
    raiserror('The data store has no field for: %s. Name the fields in the column map (e.g. Invoice_Date).', 16, 1, @Missing); return 1
END

-- each field read from the store: text trimmed, numbers and dates as the checks read them
select @Sel = string_agg(cast(concat(quotename(Field), ' = ',
              case when Col is null then 'null'
                   when Kind = 'N' then {[SchemaName]}.DHS_SqlNumberExpr(concat('s.', quotename(Col)))
                   when Kind = 'D' then concat('cast(', {[SchemaName]}.DHS_SqlDateExpr(concat('s.', quotename(Col))), ' as date)')
                   else concat('nullif(ltrim(rtrim(cast(s.', quotename(Col), ' as nvarchar(400)))), '''')') end) as nvarchar(max)), ', ')
              within group (order by Ord)
from @F
-- the client's other fields (not the harvester's own, not used above), as JSON
select @Attr = string_agg(cast(concat('s.', quotename(c.name), ' as ', quotename(c.name)) as nvarchar(max)), ', ') within group (order by c.column_id)
from   @Cols c
where  c.name not in ('LoadDate', 'TransformDate', 'ReportOwner', 'ReportType', 'SourceTable', 'SourceFileName', 'SourceProcessDate', 'SourcePeriodStart',
                      'SourcePeriodEnd', 'DataPoint1', 'DataPoint2', 'OrganisationsID', 'OrganisationName', 'SourceDataDate', 'SourceFileDate',
                      'DataValidation', 'DataValidationStatus', 'SourceRowNumber', 'RawRowID')
and    not exists (select 1 from @F f where f.Col = c.name)

---------------------------------------------------------------------------------------------- 1. the store, typed
create table #B (SourceFileName varchar(200), SourceRowNumber int, DataDate date, DataValidationStatus varchar(10), DataValidation varchar(2000),
                 InvoiceNumber varchar(100), CustomerID varchar(100), CustomerName nvarchar(200), InvoiceValue float, InvoiceDate date, DueDate date,
                 PaymentDate date, PaidValue float, InvoiceCurrency varchar(10), Country varchar(100), Region varchar(100), BusinessUnit varchar(100),
                 AccountManager varchar(100), PaymentTerms varchar(100), ProductDescription varchar(200), PaymentMethod varchar(50), Factored varchar(50),
                 DispatchDate date, Attributes nvarchar(max))
set @sql = concat(
    'insert #B select s.SourceFileName, ', iif(col_length(@StorePlain, 'SourceRowNumber') is null, 'null', 's.SourceRowNumber'), ', u.DataDate, s.DataValidationStatus, s.DataValidation, ',
    @Sel, ', ', iif(@Attr is null, 'null', concat('(select ', @Attr, ' for json path, without_array_wrapper)')),
    ' from ', @Store, ' s',
    -- the data date of the upload the row came from (the one whose rows are in the data)
    ' outer apply (select top 1 x.DataDate from {[SchemaName]}.Data_Uploads x where x.ReportOwner = @o and x.ReportType = @t and x.SourceFileName = s.SourceFileName',
    '              and x.UploadStatus in (''Loaded'', ''Checked'', ''Imported'') order by x.ID desc) u')
exec sp_executesql @sql, N'@o varchar(50), @t varchar(70)', @o = @Owner, @t = @Type
-- a row without a data date (not uploaded through the portal): the latest invoice date of its file
update b set DataDate = m.LastDate
from   #B b join (select SourceFileName, LastDate = max(InvoiceDate) from #B group by SourceFileName) m on m.SourceFileName = b.SourceFileName
where  b.DataDate is null

---------------------------------------------------------------------------------------------- 2. the bands
create table #K (BucketSet varchar(30), SortOrder int, Label varchar(40), FromValue decimal(19,4), ToValue decimal(19,4))
insert #K select b.BucketSet, b.SortOrder, b.Label, b.FromValue, b.ToValue
from   {[SchemaName]}.Data_Process_Buckets b
where  b.OrganisationsID = @Org
or    (b.OrganisationsID = @Sys and not exists (select 1 from {[SchemaName]}.Data_Process_Buckets o where o.OrganisationsID = @Org and o.BucketSet = b.BucketSet))

---------------------------------------------------------------------------------------------- 3. the calculations
BEGIN TRAN
delete {[SchemaName]}.Data_Processed_BaseData where ReportOwner = @Owner and ReportType = @Type
insert into {[SchemaName]}.Data_Processed_BaseData (OrganisationsID, ReportOwner, ReportType, SourceFileName, SourceRowNumber, DataDate,
       DataValidationStatus, DataValidation, InvoiceNumber, CustomerID, CustomerName, InvoiceValue, InvoiceDate, DueDate, PaymentDate, PaidValue,
       InvoiceCurrency, Country, Region, BusinessUnit, AccountManager, PaymentTerms, ProductDescription, PaymentMethod, IsFactored, DispatchDate, Attributes,
       IsPaid, IsCredit, InvoiceSizeBand, Term, TermTaken, DelinquentDays, AmountTerm, AmountTermTaken, TermRange,
       InvoiceYear, InvoiceMonth, InvoiceWeek, InvoiceDayOfMonth, InvoiceWeekday, InvoiceWeekdayNo,
       PaymentYear, PaymentMonth, PaymentWeek, PaymentDayOfMonth, PaymentWeekday, PaymentWeekdayNo,
       WhenPaid, DueStatus, OverdueDays, AgedDebt, DaysPaidEarly, DaysPaidLate, DelinquentDaysAge,
       BillingDelay, AmountBillingDelay, BillingDelayRange, ProcessedDate, ProcessedBy)
select @Org, @Owner, @Type, b.SourceFileName, b.SourceRowNumber, b.DataDate, b.DataValidationStatus, b.DataValidation,
       b.InvoiceNumber, b.CustomerID, b.CustomerName, v.Amount, b.InvoiceDate, b.DueDate, b.PaymentDate, b.PaidValue,
       b.InvoiceCurrency, b.Country, b.Region, b.BusinessUnit, b.AccountManager, b.PaymentTerms, b.ProductDescription, b.PaymentMethod,
       case when b.Factored is null then null when upper(b.Factored) in ('YES', 'Y', 'TRUE', '1', 'FACTORED') then 1 else 0 end,
       b.DispatchDate, b.Attributes,
       p.IsPaid, iif(v.Amount < 0, 1, 0), sz.Label, t.Term, t.TermTaken, t.TermTaken - t.Term,
       v.Amount * t.Term, v.Amount * t.TermTaken, isnull(tr.Label, 'Out of range'),
       year(b.InvoiceDate), month(b.InvoiceDate), datepart(iso_week, b.InvoiceDate), day(b.InvoiceDate), wi.Name, wi.No,
       year(b.PaymentDate), month(b.PaymentDate), datepart(iso_week, b.PaymentDate), day(b.PaymentDate), wp.Name, wp.No,
       p.WhenPaid, p.DueStatus, p.OverdueDays,
       case when p.DueStatus = 'Overdue' then isnull(ad.Label, 'Out of range') else 'Paid or not due' end,
       iif(p.WhenPaid = 'Paid early', t.TermTaken - t.Term, 0), iif(p.WhenPaid = 'Paid late', t.TermTaken - t.Term, 0),
       case when p.IsPaid = 1 then isnull(dd.Label, 'Out of range') else 'Unpaid' end,
       bd.Delay, v.Amount * bd.Delay, case when bd.Delay is null then null else isnull(bdr.Label, 'Out of range') end,
       @Now, @inBy
from   #B b
cross apply (select Amount = cast(b.InvoiceValue as decimal(19,4))) v
cross apply (select Term = datediff(day, b.InvoiceDate, b.DueDate),
                    TermTaken = case when b.PaymentDate is not null then datediff(day, b.InvoiceDate, b.PaymentDate)
                                     when @Unpaid = 'ToDataDate' then datediff(day, b.InvoiceDate, b.DataDate) end) t
cross apply (select IsPaid = iif(b.PaymentDate is not null, 1, 0),
                    WhenPaid = case when b.PaymentDate is null then 'Unpaid' when b.PaymentDate > b.DueDate then 'Paid late'
                                    when b.PaymentDate = b.DueDate then 'Paid on time' else 'Paid early' end,
                    DueStatus = case when b.PaymentDate is not null then 'Paid' when b.DueDate < b.DataDate then 'Overdue' else 'Not due' end,
                    OverdueDays = case when b.PaymentDate is null and b.DueDate < b.DataDate then datediff(day, b.DueDate, b.DataDate) else 0 end) p
cross apply (select Delay = case when b.DispatchDate is not null then datediff(day, b.DispatchDate, b.InvoiceDate) end) bd
-- the weekday whatever the server's language (1 January 1900 was a Monday)
cross apply (select No = datediff(day, '19000101', b.InvoiceDate) % 7 + 1) wi0
cross apply (select No = wi0.No, Name = choose(wi0.No, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')) wi
cross apply (select No = datediff(day, '19000101', b.PaymentDate) % 7 + 1) wp0
cross apply (select No = wp0.No, Name = choose(wp0.No, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')) wp
outer apply (select top 1 k.Label from #K k where k.BucketSet = 'TermRange' and t.Term >= isnull(k.FromValue, t.Term) and (k.ToValue is null or t.Term < k.ToValue) order by k.SortOrder) tr
outer apply (select top 1 k.Label from #K k where k.BucketSet = 'AgedDebt' and p.OverdueDays >= isnull(k.FromValue, p.OverdueDays) and (k.ToValue is null or p.OverdueDays < k.ToValue) order by k.SortOrder) ad
outer apply (select top 1 k.Label from #K k where k.BucketSet = 'DelinquentDays' and t.TermTaken - t.Term >= isnull(k.FromValue, t.TermTaken - t.Term) and (k.ToValue is null or t.TermTaken - t.Term < k.ToValue) order by k.SortOrder) dd
outer apply (select top 1 k.Label from #K k where k.BucketSet = 'InvoiceSize' and abs(v.Amount) >= isnull(k.FromValue, abs(v.Amount)) and (k.ToValue is null or abs(v.Amount) < k.ToValue) order by k.SortOrder) sz
outer apply (select top 1 k.Label from #K k where k.BucketSet = 'BillingDelay' and bd.Delay >= isnull(k.FromValue, bd.Delay) and (k.ToValue is null or bd.Delay < k.ToValue) order by k.SortOrder) bdr
set @n = @@rowcount
COMMIT

-- each file in the data records it
insert into {[SchemaName]}.Data_Upload_Events (StatusID, OrganisationsID, Data_UploadsID, EventDate, EventBy, EventType, Detail, [RowCount], Created, CreatedBy)
select @Active, @Org, u.Data_UploadsID, @Now, @inBy, 'Processed', concat(format(c.Rows, 'N0'), N' rows worked out into the base data (term, term taken, delinquent days, aged debt ...)'), c.Rows, @Now, @inBy
from   {[SchemaName]}.Data_Uploads u
join  (select SourceFileName, Rows = count(*) from {[SchemaName]}.Data_Processed_BaseData where ReportOwner = @Owner and ReportType = @Type group by SourceFileName) c
       on c.SourceFileName = u.SourceFileName
where  u.ReportOwner = @Owner and u.ReportType = @Type and u.UploadStatus = 'Loaded' and u.RowsHeld is null

select ReportType = @Type, RowsProcessed = @n,
       Paid = sum(cast(IsPaid as int)), Unpaid = sum(1 - cast(IsPaid as int)), Overdue = sum(iif(DueStatus = 'Overdue', 1, 0)),
       Unmapped = (select string_agg(Field, ', ') from @F where Col is null), ProcessedDate = @Now
from   {[SchemaName]}.Data_Processed_BaseData where ReportOwner = @Owner and ReportType = @Type
return 0
