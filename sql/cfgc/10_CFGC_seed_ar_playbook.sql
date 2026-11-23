/*  10_CFGC_seed_ar_playbook.sql  (CFGC restructure: the AR playbook in Cash for Growth Club Client Manager's Library)

    "Account Receivable Analysis Model" v1.0, Draft, in the Library of the Store's own organisation (CFGCLUB), ready for
    an administrator to submit to the Store, publish, download to EXN and use in a workbook (all through the portal).
    From "02- ACCOUNTS RECEIVABLE TRANSACTIONAL MODEL SCOPE REQUIREMENT" and Rab's design sheet (23 Nov 2026):
        Question 1  Do you have transaction data for your business?
            Yes            -> the data date (Date, required), the file (Upload, required), a comment (Long text)
            No
            Show template  -> a link to the template
        The upload's rules (Rab: every field is Must have; those a client may leave blank have Allow empty):
            DC1-DC18   the fields of DATA COLLECTION (Must have and the former Nice to have)
            CL1-CL10   the DATA CLEANSE checks (reject, or warn for the "far from the average" ones)
            CA1-CA24   the DATA CALCULATIONS (bands as simple rules: term range, aged debt, delinquent days age)
            SC1        the file's score and risk: the share of rows that passed
    Formulas store the stable keys ({R:INVDATE}, {A:DATADATE}); people see the names (Playbooks_Rules_View).
    Skipped if the playbook is already there. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = CFGC.Store_OwnerID(), @Active nvarchar(20) = CFGC.KW('RecordState', 'Active'), @Now datetime = GETDATE(),
        @By varchar(60) = 'Setup', @Name nvarchar(80) = 'Account Receivable Analysis Model', @P nvarchar(20), @Q nvarchar(20), @A nvarchar(20), @D nvarchar(20);
IF @Org IS NULL BEGIN RAISERROR('The Store owner (System setting Library / Owner) was not found.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM CFGC.Playbooks WHERE OrganisationsID = @Org AND ShortName = @Name AND LevelID = CFGC.KW('PlaybookLevel', 'Library'))
BEGIN PRINT 'The AR playbook is already in the Library.'; RETURN; END

BEGIN TRAN;
---------------------------------------------------------------------------------------------- the playbook
INSERT INTO CFGC.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, VersionMajor, VersionMinor, PublishStatusID, Price, Currency, Created, CreatedBy)
VALUES (@Active, @Org, CFGC.KW('PlaybookLevel', 'Library'), @Name, 'Release cash for business growth by increasing productivity',
        'Validates your accounts receivable transactions and works out terms, payment performance and aged debt.', 1, 0, CFGC.KW('PublishStatus', 'Draft'), 0, 'GBP', @Now, @By);
SELECT TOP 1 @P = PlaybooksID FROM CFGC.Playbooks WHERE OrganisationsID = @Org AND ShortName = @Name ORDER BY ID DESC;

---------------------------------------------------------------------------------------------- question 1 and its answers
INSERT INTO CFGC.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, QuestionFormal, Question,
       Guidance, Weighting, ResponsibleGroup, AccountableGroup, ChangedInVersion, Created, CreatedBy)
VALUES (@Active, @Org, @P, 'TRANSACTIONS', 'Transaction data', 10, '1',
        'You will need transactional extracts from your financial system in order to be able to analyse your business cash release potential',
        'Do you have transactions data for your business?',
        'At least 12 months of invoices to external customers. Use the template if you are not sure what to include.', 1, 'Finance', 'Finance', '1.0', @Now, @By);
SELECT @Q = Playbooks_QuestionsID FROM CFGC.Playbooks_Questions WHERE PlaybooksID = @P AND QuestionKey = 'TRANSACTIONS';

INSERT INTO CFGC.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Description, ChangedInVersion, Created, CreatedBy)
VALUES (@Active, @Org, @P, @Q, 'READY',    10, 'Yes',           'I have the data and am ready', NULL, '1.0', @Now, @By),
       (@Active, @Org, @P, @Q, 'NOTREADY', 20, 'No',            'No, I don''t',                 NULL, '1.0', @Now, @By),
       (@Active, @Org, @P, @Q, 'TEMPLATE', 30, 'Show template', 'I need a template',            'Link to a template for the imports', '1.0', @Now, @By);

SELECT @A = Playbooks_AnswersID FROM CFGC.Playbooks_Answers WHERE PlaybooksID = @P AND AnswerKey = 'READY';
INSERT INTO CFGC.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, ResponseTypeID, IsRequired, HelpText, ChangedInVersion, Created, CreatedBy)
VALUES (@Active, @Org, @P, @A, 'DATADATE',    10, 'What is the data date for this file', CFGC.KW('ResponseType', 'Date'), 1,
        'The date the data was extracted: the end date of the data (overdue and aged debt are worked out to it).', '1.0', @Now, @By),
       (@Active, @Org, @P, @A, 'TRANSFILE',   20, 'Upload the file', CFGC.KW('ResponseType', 'Upload'), 1, 'Excel or CSV, one row per invoice.', '1.0', @Now, @By),
       (@Active, @Org, @P, @A, 'FILECOMMENT', 30, 'Comment about the file', CFGC.KW('ResponseType', 'TextLong'), 0, NULL, '1.0', @Now, @By);
SELECT @A = Playbooks_AnswersID FROM CFGC.Playbooks_Answers WHERE PlaybooksID = @P AND AnswerKey = 'TEMPLATE';
INSERT INTO CFGC.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, ResponseTypeID, IsRequired, HelpText, ChangedInVersion, Created, CreatedBy)
VALUES (@Active, @Org, @P, @A, 'TEMPLATELINK', 10, 'Download the template', CFGC.KW('ResponseType', 'Link'), 0,
        'A spreadsheet with a column for every field the file needs (made from the fields below).', '1.0', @Now, @By);
UPDATE CFGC.Playbooks_AnswerData SET Name = CASE DataKey WHEN 'DATADATE' THEN 'Data date' WHEN 'TRANSFILE' THEN 'Transaction file' WHEN 'FILECOMMENT' THEN 'File comment' WHEN 'TEMPLATELINK' THEN 'Template' END WHERE PlaybooksID = @P;
SELECT @D = Playbooks_AnswerDataID FROM CFGC.Playbooks_AnswerData WHERE PlaybooksID = @P AND DataKey = 'TRANSFILE';

---------------------------------------------------------------------------------------------- the upload's rules
DECLARE @R TABLE (K varchar(40), Ord int, Kind varchar(20), Name nvarchar(100), Descr nvarchar(1000), Ref varchar(20), AllowEmpty bit, Aliases nvarchar(1000),
                  RType varchar(20), MaxLen int, Mode varchar(20), Expr nvarchar(max), Act varchar(20), Score decimal(8,2), Risk varchar(20), Msg nvarchar(500));
INSERT @R (K, Ord, Kind, Name, Descr, Ref, AllowEmpty, Aliases, RType, MaxLen) VALUES
    -- DATA COLLECTION: the fields (every one Must have; Allow empty where a client may have no value)
    ('INVNO',      110, 'Field', 'Invoice number',  'Invoice number / unique identifier', 'DC1', 0, 'invoicenumber|invoiceno|invoicenum|invoiceid|documentnumber|invoice', 'Text', 100),
    ('CUSTNAME',   120, 'Field', 'Customer name',   'Customer name', 'DC2', 0, 'customername|customer|name|accountname', 'Text', 200),
    ('CUSTID',     130, 'Field', 'Customer ID',     'Customer ID number / unique identifier', 'DC3', 0, 'customerid|customerno|customernumber|customercode|accountnumber', 'Text', 100),
    ('INVVAL',     140, 'Field', 'Invoice value',   'Invoice value when raised', 'DC4', 0, 'invoicevalue|invoiceamount|amount|value', 'Number', NULL),
    ('INVDATE',    150, 'Field', 'Invoice date',    'Invoice date (when created)', 'DC5', 0, 'invoicedate|documentdate|docdate', 'Date', NULL),
    ('DUEDATE',    160, 'Field', 'Due date',        'System generated due date, based on the payment term', 'DC6', 0, 'duedate|paymentduedate', 'Date', NULL),
    ('PAYDATE',    170, 'Field', 'Payment date',    'Invoice payment date (blank if not paid)', 'DC7', 1, 'paymentdate|paiddate|datepaid|clearingdate', 'Date', NULL),
    ('PAIDVAL',    180, 'Field', 'Paid value',      'Invoice paid value', 'DC8', 1, 'paidvalue|invoicepaidvalue|amountpaid|paidamount', 'Number', NULL),
    ('REGION',     190, 'Field', 'Region',          'Region (region, business unit and / or account manager)', 'DC9', 1, 'region|area', 'Text', 100),
    ('BUSUNIT',    200, 'Field', 'Business unit',   'Business unit (region, business unit and / or account manager)', 'DC10', 1, 'businessunit|businesstype|division', 'Text', 100),
    ('ACCMGR',     210, 'Field', 'Account manager', 'Account manager (region, business unit and / or account manager)', 'DC11', 1, 'accountmanager|accountowner|salesperson|salesrep', 'Text', 100),
    ('DOCTYPE',    220, 'Field', 'Document type',   'Credit notes: whether the row is an invoice or a credit note', 'DC12', 1, 'documenttype|doctype|invoiceorcredit|transactiontype', 'Text', 50),
    ('FACTORED',   230, 'Field', 'Factored',        'Is the invoice factored?', 'DC13', 1, 'factored|isfactored', 'YesNo', NULL),
    ('EPD',        240, 'Field', 'Early payment discount', 'Was an early payment discount taken?', 'DC14', 1, 'earlypaymentdiscount|discounttaken|epd', 'YesNo', NULL),
    ('TERMS',      250, 'Field', 'Payment terms',   'Payment term description and / or code', 'DC15', 1, 'paymentterms|paymentterm|termsofpayment|resellertermsofpayment|terms', 'Text', 100),
    ('PRODUCT',    260, 'Field', 'Product or service', 'Product or service description / unique identifier', 'DC16', 1, 'productorservice|product|productdescription|description|descriptionengagement', 'Text', 200),
    ('SUPPLYDATE', 270, 'Field', 'Supply date',     'When the product or service was provided (e.g. despatched before the invoice date, or a service charged in arrears)', 'DC17', 1, 'supplydate|dispatchdate|despatchdate|deliverydate|servicedate', 'Date', NULL),
    ('PAYMETHOD',  280, 'Field', 'Payment method',  'Bank transfer, Cheque, Bill of exchange, Cash, Credit note, Direct debit or Credit card', 'DC18', 1, 'paymentmethod|methodofpayment', 'Text', 50);

INSERT @R (K, Ord, Kind, Name, Descr, Ref, Mode, Act, Score, Risk, Msg) VALUES
    -- DATA CLEANSE: rows removed for investigation (Reject)
    ('CHK_INVDATE',  310, 'Check', 'Invoice date missing',        'No invoice date, or text that is not a date (e.g. N/A, Error)', 'CL1', 'Simple', 'Reject', -5, 'High', 'Invoice date missing or not a date'),
    ('CHK_DUEDATE',  320, 'Check', 'Due date missing',            'No due date, or text that is not a date', 'CL2', 'Simple', 'Reject', -5, 'High', 'Due date missing or not a date'),
    ('CHK_DATERANGE',330, 'Check', 'Date out of range',           'Dates must fall within the data: no 01/01/1900, nothing after the data date', 'CL3', 'Simple', 'Reject', -5, 'High', 'A date is outside the period of the data'),
    ('CHK_DUEBEFORE',340, 'Check', 'Due date before invoice date', 'The due date is before the invoice date', 'CL4', 'Simple', 'Reject', -5, 'High', 'Due date before invoice date'),
    ('CHK_PAYBEFORE',350, 'Check', 'Payment date before invoice date', 'The payment date is before the invoice date', 'CL5', 'Simple', 'Reject', -5, 'High', 'Payment date before invoice date'),
    ('CHK_VALUENAN', 360, 'Check', 'Invoice value not a number',  'The invoice value cannot be read as a number (e.g. N/A, Error, not UK formatting)', 'CL6', 'Simple', 'Reject', -5, 'High', 'Invoice value missing or not a number'),
    ('CHK_VALUELOW', 370, 'Check', 'Invoice value zero or negative', 'The invoice value is zero or negative', 'CL7', 'Simple', 'Reject', -5, 'High', 'Invoice value zero or negative');

INSERT @R (K, Ord, Kind, Name, Descr, Ref, RType, Mode, Expr) VALUES
    -- DATA CALCULATIONS (in the order they build on each other)
    ('ISPAID',       410, 'Calculation', 'Is paid',            'PAID?: a payment date means paid', 'CA1', 'YesNo', 'Advanced', 'case when {R:PAYDATE} is not null then 1 else 0 end'),
    ('TERM',         420, 'Calculation', 'Term',               'TERM: Due date - Invoice date', 'CA2', 'WholeNumber', 'Advanced', 'datediff(day, {R:INVDATE}, {R:DUEDATE})'),
    ('TERMTAKEN',    430, 'Calculation', 'Term taken',         'TERM TAKEN: Payment date - Invoice date (blank while unpaid: to be decided)', 'CA3', 'WholeNumber', 'Advanced', 'case when {R:PAYDATE} is not null then datediff(day, {R:INVDATE}, {R:PAYDATE}) end'),
    ('DELDAYS',      440, 'Calculation', 'Delinquent days',    'DELINQUENT DAYS: Term taken - Term', 'CA4', 'WholeNumber', 'Advanced', '{R:TERMTAKEN} - {R:TERM}'),
    ('AMTTERM',      450, 'Calculation', 'Amount x term',      'AMOUNT*TERM: Invoice value x Term', 'CA5', 'Number', 'Advanced', '{R:INVVAL} * {R:TERM}'),
    ('AMTTERMTAKEN', 460, 'Calculation', 'Amount x term taken','AMOUNT*TERM TAKEN: Invoice value x Term taken', 'CA6', 'Number', 'Advanced', '{R:INVVAL} * {R:TERMTAKEN}'),
    ('INVYEAR',      480, 'Calculation', 'Invoice year',       'INVOICE YEAR', 'CA8', 'WholeNumber', 'Advanced', 'year({R:INVDATE})'),
    ('INVMONTH',     490, 'Calculation', 'Invoice month',      'INVOICE MONTH', 'CA9', 'WholeNumber', 'Advanced', 'month({R:INVDATE})'),
    ('INVWEEK',      500, 'Calculation', 'Invoice week',       'INVOICE WEEK (ISO week number)', 'CA10', 'WholeNumber', 'Advanced', 'datepart(iso_week, {R:INVDATE})'),
    ('INVDAY',       510, 'Calculation', 'Invoice day of month','DAY OF MONTH INVOICE RAISED, e.g. 5 or 28', 'CA11', 'WholeNumber', 'Advanced', 'day({R:INVDATE})'),
    ('INVWEEKDAY',   520, 'Calculation', 'Invoice weekday',    'DAY OF WEEK INVOICE RAISED, e.g. Monday', 'CA12', 'Text', 'Advanced',
        'choose(datediff(day, ''19000101'', {R:INVDATE}) % 7 + 1, ''Monday'', ''Tuesday'', ''Wednesday'', ''Thursday'', ''Friday'', ''Saturday'', ''Sunday'')'),
    ('PAYYEAR',      530, 'Calculation', 'Payment year',       'PAYMENT YEAR', 'CA13', 'WholeNumber', 'Advanced', 'year({R:PAYDATE})'),
    ('PAYMONTH',     540, 'Calculation', 'Payment month',      'PAYMENT MONTH', 'CA14', 'WholeNumber', 'Advanced', 'month({R:PAYDATE})'),
    ('PAYWEEK',      550, 'Calculation', 'Payment week',       'PAYMENT WEEK (ISO week number)', 'CA15', 'WholeNumber', 'Advanced', 'datepart(iso_week, {R:PAYDATE})'),
    ('PAYDAY',       560, 'Calculation', 'Payment day of month','DAY OF MONTH INVOICE PAID', 'CA16', 'WholeNumber', 'Advanced', 'day({R:PAYDATE})'),
    ('PAYWEEKDAY',   570, 'Calculation', 'Payment weekday',    'DAY OF WEEK INVOICE PAID, e.g. Monday', 'CA17', 'Text', 'Advanced',
        'choose(datediff(day, ''19000101'', {R:PAYDATE}) % 7 + 1, ''Monday'', ''Tuesday'', ''Wednesday'', ''Thursday'', ''Friday'', ''Saturday'', ''Sunday'')'),
    ('WHENPAID',     580, 'Calculation', 'When paid',          'WHEN PAID?: Paid late (after the due date), Paid on time, Paid early, or Unpaid', 'CA18', 'Text', 'Advanced',
        'case when {R:PAYDATE} is null then ''Unpaid'' when {R:PAYDATE} > {R:DUEDATE} then ''Paid late'' when {R:PAYDATE} = {R:DUEDATE} then ''Paid on time'' else ''Paid early'' end'),
    ('DUESTATUS',    590, 'Calculation', 'Not due or overdue', 'NOT DUE OR OVERDUE: an unpaid invoice is Overdue when its due date is before the data date, otherwise Not due; Paid when paid', 'CA19', 'Text', 'Advanced',
        'case when {R:PAYDATE} is not null then ''Paid'' when {R:DUEDATE} < {A:DATADATE} then ''Overdue'' else ''Not due'' end'),
    ('OVERDUEDAYS',  600, 'Calculation', 'Overdue days',       'OVERDUE DAYS: Data date - Due date when overdue, otherwise 0', 'CA20', 'WholeNumber', 'Advanced',
        'case when {R:DUESTATUS} = ''Overdue'' then datediff(day, {R:DUEDATE}, {A:DATADATE}) else 0 end'),
    ('DAYSEARLY',    620, 'Calculation', 'Days paid early',    'DAYS PAID EARLY: Term taken - Term when paid early, otherwise 0', 'CA22', 'WholeNumber', 'Advanced',
        'case when {R:WHENPAID} = ''Paid early'' then {R:DELDAYS} else 0 end'),
    ('DAYSLATE',     630, 'Calculation', 'Days paid late',     'DAYS PAID LATE: Term taken - Term when paid late, otherwise 0', 'CA23', 'WholeNumber', 'Advanced',
        'case when {R:WHENPAID} = ''Paid late'' then {R:DELDAYS} else 0 end');

INSERT @R (K, Ord, Kind, Name, Descr, Ref, RType, Mode) VALUES
    -- the configurable bands (simple rules: a Configure organisation may change the values)
    ('TERMRANGE',    470, 'Band', 'Term range',          'TERM RANGE: the term in bands (default 0-15, 16-30, 31-45, 46-60, 61-90, > 90 days)', 'CA7', 'Text', 'Simple'),
    ('AGEDDEBT',     610, 'Band', 'Aged debt',           'AGED DEBT: overdue days in bands (default 0-7, 8-30, 31-60, 61-90, > 90 days), otherwise Paid or not due', 'CA21', 'Text', 'Simple'),
    ('DELAGE',       640, 'Band', 'Delinquent days age', 'DELINQUENT DAYS AGE: days paid early or late in bands, otherwise Unpaid', 'CA24', 'Text', 'Simple');

INSERT @R (K, Ord, Kind, Name, Descr, Ref, Mode, Expr, Act, Score, Risk, Msg) VALUES
    -- DATA CLEANSE: significantly different from the average (Warn, for investigation)
    ('CHK_AVGVALUE', 710, 'Check', 'Invoice value far from the average', 'More than 3 standard deviations from the average invoice value', 'CL8', 'Advanced',
        'abs({R:INVVAL} - avg({R:INVVAL}) over ()) > 3 * stdev({R:INVVAL}) over ()', 'Warn', -1, 'Low', 'Invoice value far from the average'),
    ('CHK_AVGTERM',  720, 'Check', 'Payment term far from the average', 'More than 3 standard deviations from the average term', 'CL9', 'Advanced',
        'abs({R:TERM} - avg(cast({R:TERM} as float)) over ()) > 3 * stdev({R:TERM}) over ()', 'Warn', -1, 'Low', 'Payment term far from the average'),
    ('CHK_AVGDTC',   730, 'Check', 'Days to collect far from the average', 'More than 3 standard deviations from the average days to collect (term taken)', 'CL10', 'Advanced',
        'abs({R:TERMTAKEN} - avg(cast({R:TERMTAKEN} as float)) over ()) > 3 * stdev({R:TERMTAKEN}) over ()', 'Warn', -1, 'Low', 'Days to collect far from the average');

INSERT @R (K, Ord, Kind, Name, Descr, Ref, RType, Mode) VALUES
    ('FILESCORE',    900, 'Score', 'File score', 'The share of rows that passed every check, in bands: the answer''s score and risk', 'SC1', 'Number', 'Simple');

INSERT INTO CFGC.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name, Description, SourceRef,
       RequirementID, AllowEmpty, Aliases, ResultTypeID, MaxLength, ModeID, Expression, ActionID, Score, RiskLevelID, Message, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, @D, r.K, r.Ord, CFGC.KW('RuleKind', r.Kind), r.Name, r.Descr, r.Ref,
       CASE WHEN r.Kind = 'Field' THEN CFGC.KW('FieldRequirement', 'Must') END, ISNULL(r.AllowEmpty, 0), r.Aliases,
       CFGC.KW('ResultType', r.RType), r.MaxLen, CFGC.KW('RuleMode', r.Mode), r.Expr, CFGC.KW('RuleAction', r.Act), r.Score, CFGC.KW('RiskLevel', r.Risk), r.Msg,
       '1.0', @Now, @By
FROM   @R r ORDER BY r.Ord;

---------------------------------------------------------------------------------------------- the simple rules' lines
DECLARE @L TABLE (K varchar(40), Ord int, FieldRef varchar(60), Op varchar(20), V1 nvarchar(500), V2 nvarchar(500), ValueRef varchar(60), Label nvarchar(100), Score decimal(8,2), Risk varchar(20));
INSERT @L VALUES
    -- checks: the row fails when any line matches
    ('CHK_INVDATE',   10, '{R:INVDATE}', 'empty', NULL, NULL, NULL, NULL, NULL, NULL),
    ('CHK_DUEDATE',   10, '{R:DUEDATE}', 'empty', NULL, NULL, NULL, NULL, NULL, NULL),
    ('CHK_DATERANGE', 10, '{R:INVDATE}', 'lt', '2000-01-01', NULL, NULL, NULL, NULL, NULL),
    ('CHK_DATERANGE', 20, '{R:INVDATE}', 'gt', NULL, NULL, '{A:DATADATE}', NULL, NULL, NULL),
    ('CHK_DATERANGE', 30, '{R:DUEDATE}', 'lt', '2000-01-01', NULL, NULL, NULL, NULL, NULL),
    ('CHK_DATERANGE', 40, '{R:PAYDATE}', 'gt', NULL, NULL, '{A:DATADATE}', NULL, NULL, NULL),
    ('CHK_DUEBEFORE', 10, '{R:DUEDATE}', 'lt', NULL, NULL, '{R:INVDATE}', NULL, NULL, NULL),
    ('CHK_PAYBEFORE', 10, '{R:PAYDATE}', 'lt', NULL, NULL, '{R:INVDATE}', NULL, NULL, NULL),
    ('CHK_VALUENAN',  10, '{R:INVVAL}',  'empty', NULL, NULL, NULL, NULL, NULL, NULL),
    ('CHK_VALUELOW',  10, '{R:INVVAL}',  'le', '0', NULL, NULL, NULL, NULL, NULL),
    -- term range (on Term)
    ('TERMRANGE', 10, '{R:TERM}', 'between', '0', '15', NULL, '0-15 days', NULL, NULL),
    ('TERMRANGE', 20, '{R:TERM}', 'between', '16', '30', NULL, '16-30 days', NULL, NULL),
    ('TERMRANGE', 30, '{R:TERM}', 'between', '31', '45', NULL, '31-45 days', NULL, NULL),
    ('TERMRANGE', 40, '{R:TERM}', 'between', '46', '60', NULL, '46-60 days', NULL, NULL),
    ('TERMRANGE', 50, '{R:TERM}', 'between', '61', '90', NULL, '61-90 days', NULL, NULL),
    ('TERMRANGE', 60, '{R:TERM}', 'gt', '90', NULL, NULL, '> 90 days', NULL, NULL),
    -- aged debt (on Overdue days, only when overdue)
    ('AGEDDEBT', 10, '{R:DUESTATUS}', 'ne', 'Overdue', NULL, NULL, 'Paid or not due', NULL, NULL),
    ('AGEDDEBT', 20, '{R:OVERDUEDAYS}', 'between', '0', '7', NULL, '0-7 days', NULL, NULL),
    ('AGEDDEBT', 30, '{R:OVERDUEDAYS}', 'between', '8', '30', NULL, '8-30 days', NULL, NULL),
    ('AGEDDEBT', 40, '{R:OVERDUEDAYS}', 'between', '31', '60', NULL, '31-60 days', NULL, NULL),
    ('AGEDDEBT', 50, '{R:OVERDUEDAYS}', 'between', '61', '90', NULL, '61-90 days', NULL, NULL),
    ('AGEDDEBT', 60, '{R:OVERDUEDAYS}', 'gt', '90', NULL, NULL, '> 90 days', NULL, NULL),
    -- delinquent days age (on Delinquent days, only when paid)
    ('DELAGE', 10, '{R:ISPAID}', 'eq', '0', NULL, NULL, 'Unpaid', NULL, NULL),
    ('DELAGE', 20, '{R:DELDAYS}', 'le', '-31', NULL, NULL, '-31 days or more', NULL, NULL),
    ('DELAGE', 30, '{R:DELDAYS}', 'between', '-30', '-16', NULL, '-30 to -16 days', NULL, NULL),
    ('DELAGE', 40, '{R:DELDAYS}', 'between', '-15', '-8', NULL, '-15 to -8 days', NULL, NULL),
    ('DELAGE', 50, '{R:DELDAYS}', 'between', '-7', '-1', NULL, '-7 to -1 days', NULL, NULL),
    ('DELAGE', 60, '{R:DELDAYS}', 'eq', '0', NULL, NULL, '0 days', NULL, NULL),
    ('DELAGE', 70, '{R:DELDAYS}', 'between', '1', '7', NULL, '1-7 days', NULL, NULL),
    ('DELAGE', 80, '{R:DELDAYS}', 'between', '8', '30', NULL, '8-30 days', NULL, NULL),
    ('DELAGE', 90, '{R:DELDAYS}', 'between', '31', '60', NULL, '31-60 days', NULL, NULL),
    ('DELAGE', 100, '{R:DELDAYS}', 'between', '61', '90', NULL, '61-90 days', NULL, NULL),
    ('DELAGE', 110, '{R:DELDAYS}', 'gt', '90', NULL, NULL, '> 90 days', NULL, NULL),
    -- the file's score: the share of rows that passed ({S:PASSEDPCT}, worked out by the import)
    ('FILESCORE', 10, '{S:PASSEDPCT}', 'ge', '98', NULL, NULL, 'Good', 100, 'Low'),
    ('FILESCORE', 20, '{S:PASSEDPCT}', 'ge', '90', NULL, NULL, 'Fair', 75, 'Medium'),
    ('FILESCORE', 30, NULL, 'otherwise', NULL, NULL, NULL, 'Poor', 40, 'High');

INSERT INTO CFGC.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1, Value2, ValueRef,
       ResultLabel, Score, RiskLevelID, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, r.Playbooks_RulesID, l.Ord, l.FieldRef, CFGC.KW('Comparison', l.Op), l.V1, l.V2, l.ValueRef, l.Label, l.Score,
       CFGC.KW('RiskLevel', l.Risk), '1.0', @Now, @By
FROM   @L l JOIN CFGC.Playbooks_Rules r ON r.PlaybooksID = @P AND r.RuleKey = l.K
ORDER  BY r.RuleOrder, l.Ord;
COMMIT;

SELECT Kind, Rules = COUNT(*) FROM CFGC.Playbooks_Rules_View WHERE PlaybooksID = @P GROUP BY Kind ORDER BY MIN(RuleOrder);
SELECT * FROM CFGC.Playbooks_View WHERE PlaybooksID = @P;
