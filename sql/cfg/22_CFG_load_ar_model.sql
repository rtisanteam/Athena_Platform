/*  22_CFG_load_ar_model.sql  (CFGC 6.11.11.003 - the Accounts Receivable Model, master playbook)

    Loads "Accounts Receivable Model" v0.1 into the library of Cash for Growth Club: 46 questions in seven sections, as in
    the draft cfgc/docs/AR Model Playbook (draft).pdf:
        1 Organisation profile   2 Data request   3 Column mapping   4 Data validation   5 Processed data
        6 Checks and sign-off    7 Reports and what-if (settings for the reports, which come later)
    Answer types: Choice, Number, Document, Text, Date, Action (a step the system runs: import, validate, load) and
    Review (a result someone checks). Published free to Cash for Growth Club's clients.
    Then, for the demo: copies it to a Nova Forge collection, creates the workbook "AR review Q4 2026" and answers steps 1 to
    4.1 from Nova Forge's data already in the Data Harvester, so the workbook is in progress at 4.2 (review the results).
    Safe to run again (each part is skipped if already done).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Name varchar(60) = 'Accounts Receivable Model', @Version varchar(10) = '0.1',
        @Owner nvarchar(20) = CFG.GETOrganisationID('GETID', '/Cash for Growth Club'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @SysOrg nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Now datetime = GETDATE(), @Lib nvarchar(20);

IF @Owner IS NULL BEGIN RAISERROR('Run 03_CFG_identity_seed.sql first (Cash for Growth Club).', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM CFG.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version) BEGIN
    PRINT CONCAT(@Name, ' v', @Version, ' is already in the library.');
    RETURN;
END

---------------------------------------------------------------------------------------------- the questions
-- Who: Resp = responsible, Acc = accountable. Grp = the client's default group (Management, Finance, Credit Control, Sales).
DECLARE @Q TABLE (Ref varchar(10), Ord int, Sec varchar(60), Title varchar(60), Question varchar(400), Plain varchar(600), Guide varchar(400),
                  Cat varchar(60), Grp varchar(60), Resp varchar(40), Acc varchar(40),
                  AnswerType varchar(20), RSet varchar(50), Unit varchar(20), Dir varchar(10), PassV decimal(18,2), WarnV decimal(18,2),
                  MinV decimal(18,2), MaxV decimal(18,2), Impact varchar(10), Risk nvarchar(400));
INSERT @Q VALUES
-- 1 Organisation profile
('1.1', 10, '1 Organisation profile', 'Reporting currency', 'What currency do you report in?', 'Which currency are your accounts in?',
 'All values and the cash-release figures are shown in this currency.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('1.2', 20, '1 Organisation profile', 'Financial year end', 'When does your financial year end?', 'What is your year-end date?',
 'Used for the annual DSO.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Date', 'ResponseSet_Answered', null, null, null, null, null, null, 'Low', null),
('1.3', 30, '1 Organisation profile', 'Annual sales', 'What were your sales in the last full financial year?', 'How much did you sell last year?',
 'Include or exclude VAT, but be consistent with the AR balance (1.4). One day''s sales = annual sales / 365.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Number', 'Custom', 'GBP', 'Higher', 0, 0, 0, 999999999999, 'Medium', null),
('1.4', 40, '1 Organisation profile', 'AR balance', 'What was the accounts receivable balance at the last month end, excluding doubtful debt?', 'How much were customers owing you at the last month end?',
 'DSO = AR balance / one day''s sales. Checked against the data in step 6.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Number', 'Custom', 'GBP', 'Higher', 0, 0, 0, 999999999999, 'Medium', null),
('1.5', 50, '1 Organisation profile', 'Accounting system', 'Which accounting or ERP system will the data come from?', 'Which finance system do you use?',
 'Helps us read the export, and reuse the column mapping next time.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Text', 'ResponseSet_Answered', null, null, null, null, null, null, 'Low', null),
('1.6', 60, '1 Organisation profile', 'Standard payment terms', 'What payment terms do you normally offer?', 'How long do customers normally get to pay?',
 'End-of-month terms hide late payment (see AR Calculations and Definitions).', 'Profile', 'Sales', 'Finance Director', 'Finance Director',
 'Choice', 'Custom', null, null, null, null, null, null, 'Medium', null),
('1.7', 70, '1 Organisation profile', 'Scope', 'Which countries, regions or business units are in scope?', 'Which parts of the business are we looking at?',
 'Used for the country overview.', 'Profile', 'Management', 'Finance Director', 'Finance Director',
 'Text', 'ResponseSet_Answered', null, null, null, null, null, null, 'Low', null),
('1.8', 80, '1 Organisation profile', 'Factoring', 'Are any invoices factored?', 'Do you sell any invoices to a factoring company?',
 'Requirement 2.02.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('1.9', 90, '1 Organisation profile', 'Early payment discount', 'Do you offer an early payment discount?', 'Do customers get money off for paying early?',
 'Requirement 2.03; feeds the early settlement discount calculator.', 'Profile', 'Finance', 'Finance Director', 'Finance Director',
 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
-- 2 Data request
('2.1', 100, '2 Data request', 'Data request template', 'Has the data request template been sent to the client, with its notes?', 'Have you received our data request template?',
 'Data Request AR Model: invoice-by-invoice transactions, following the notes so the analysis is valid.', 'Data', 'Finance', 'CFGC Consultant', 'CFGC Consultant',
 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('2.2', 110, '2 Data request', 'Period from', 'What is the first invoice date the data covers?', 'From which date does your data start?',
 'Several extracts may together cover one period.', 'Data', 'Finance', 'Credit Controller', 'Finance Director',
 'Date', 'ResponseSet_Answered', null, null, null, null, null, null, 'Low', null),
('2.3', 120, '2 Data request', 'Period to', 'What is the last invoice date the data covers?', 'Up to which date does your data go?',
 null, 'Data', 'Finance', 'Credit Controller', 'Finance Director',
 'Date', 'ResponseSet_Answered', null, null, null, null, null, null, 'Low', null),
('2.4', 130, '2 Data request', 'Extract date', 'On what date was the data extracted ("end date of data provided")?', 'When did you run the export?',
 'Unpaid invoices are judged not due or overdue at this date (requirements 4.18, 4.19).', 'Data', 'Finance', 'Credit Controller', 'Finance Director',
 'Date', 'ResponseSet_Answered', null, null, null, null, null, null, 'Medium', null),
('2.5', 140, '2 Data request', 'Transaction file', 'Upload the transaction file (CSV or Excel).', 'Upload your invoice export.',
 'One row per invoice. Several files can be uploaded for one period.', 'Data', 'Finance', 'Credit Controller', 'Finance Director',
 'Document', 'ResponseSet_Document', null, null, null, null, null, null, 'High', null),
('2.6', 150, '2 Data request', 'Import', 'Import the file into the Data Harvester.', 'We load your file.',
 'Runs as a task (DHS_Import): Queued, Running, Done.', 'Data', 'Finance', 'CFGC Consultant', 'CFGC Consultant',
 'Action', 'ResponseSet_Action', null, null, null, null, null, null, 'High', null),
-- 3 Column mapping (requirements 1 - 2.07)
('3.1', 160, '3 Column mapping', 'Invoice number', 'Which column holds the invoice number? (requirement 1, Must)', 'Where is the invoice number?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.2', 170, '3 Column mapping', 'Customer name', 'Which column holds the customer name? (requirement 1.01, Must)', 'Where is the customer name?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.3', 180, '3 Column mapping', 'Customer ID', 'Which column holds the customer ID? (requirement 1.02, Must)', 'Where is the customer ID?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.4', 190, '3 Column mapping', 'Invoice value', 'Which column holds the invoice value when raised? (requirement 1.03, Must)', 'Where is the invoice amount?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.5', 200, '3 Column mapping', 'Invoice date', 'Which column holds the invoice date? (requirement 1.04, Must)', 'Where is the invoice date?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.6', 210, '3 Column mapping', 'Due date', 'Which column holds the system-generated due date? (requirement 1.05, Must)', 'Where is the due date?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.7', 220, '3 Column mapping', 'Payment date', 'Which column holds the payment date, blank if unpaid? (requirement 1.06, Must)', 'Where is the date it was paid?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'High', null),
('3.8', 230, '3 Column mapping', 'Region or account manager', 'Which column holds the region, business unit or account manager? (requirement 2, Nice)', 'Where is the region or account manager?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.9', 240, '3 Column mapping', 'Credit notes', 'Which column shows credit notes? (requirement 2.01, Nice)', 'How are credit notes marked?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.10', 250, '3 Column mapping', 'Factored', 'Which column shows whether an invoice is factored? (requirement 2.02, Nice)', 'Where is factoring shown?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.11', 260, '3 Column mapping', 'Early payment discount taken', 'Which column shows an early payment discount taken? (requirement 2.03, Nice)', 'Where is the discount shown?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.12', 270, '3 Column mapping', 'Payment term', 'Which column holds the payment term description or code? (requirement 2.04, Nice)', 'Where is the payment term?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.13', 280, '3 Column mapping', 'Product or service', 'Which column holds the product or service? (requirement 2.05, Nice)', 'Where is what was sold?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.14', 290, '3 Column mapping', 'Date provided', 'Which column holds the date the product or service was provided? (requirement 2.06, Nice)', 'Where is the delivery date?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
('3.15', 300, '3 Column mapping', 'Payment method', 'Which column holds the payment method? (requirement 2.07, Nice)', 'Where is how they paid?', null,
 'Mapping', 'Credit Control', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Mapped', null, null, null, null, null, null, 'Low', null),
-- 4 Data validation (rules 3.00 - 3.09)
('4.1', 310, '4 Data validation', 'Run the checks', 'Run the validation checks on the imported data.', 'We check your data.',
 'Runs as a task (DHS_Build): rules 3.00 to 3.09 in DHS_ConfigValidationRules.', 'Validation', 'Finance', 'CFGC Consultant', 'CFGC Consultant',
 'Action', 'ResponseSet_Action', null, null, null, null, null, null, 'High', null),
('4.2', 320, '4 Data validation', 'Review the results', 'Review the rejected and warned rows: accept a rejected row to load it anyway, or keep it out.', 'Check the rows we flagged.',
 'Counts by rule, then the rows. Rejected rows are not loaded unless accepted.', 'Validation', 'Finance', 'CFGC Consultant', 'Finance Director',
 'Review', 'ResponseSet_Review', null, null, null, null, null, null, 'High', null),
('4.3', 330, '4 Data validation', 'Errors to raise', 'Which significant-value errors need raising with the client''s management or ERP team?', 'Which errors should we look into together?',
 'From the data cleanse guide: investigate errors that hold a significant value.', 'Validation', 'Finance', 'CFGC Consultant', 'Finance Director',
 'Text', 'ResponseSet_Answered', null, null, null, null, null, null, 'Medium', null),
-- 5 Processed data (calculations 4 - 4.23)
('5.1', 340, '5 Processed data', 'Term range buckets', 'Which term range buckets should be used? (requirement 4.06)', 'How should payment terms be grouped?',
 'Defaults to confirm.', 'Processing', 'Finance', 'CFGC Consultant', 'CFGC Consultant', 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('5.2', 350, '5 Processed data', 'Aged debt buckets', 'Which aged debt buckets should be used? (requirement 4.20)', 'How should overdue debt be grouped?',
 'Defaults to confirm.', 'Processing', 'Finance', 'CFGC Consultant', 'CFGC Consultant', 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('5.3', 360, '5 Processed data', 'Delinquent days buckets', 'Which delinquent days buckets should be used for paid early and late? (requirement 4.23)', 'How should early and late payment be grouped?',
 'Defaults to confirm.', 'Processing', 'Finance', 'CFGC Consultant', 'CFGC Consultant', 'Choice', 'Custom', null, null, null, null, null, null, 'Low', null),
('5.4', 370, '5 Processed data', 'Term taken when unpaid', 'For unpaid invoices, how should term taken be worked out? (requirement 4.02)', 'How should unpaid invoices count?',
 'Open question for Cash for Growth Club.', 'Processing', 'Finance', 'CFGC Consultant', 'CFGC Consultant', 'Choice', 'Custom', null, null, null, null, null, null, 'Medium', null),
('5.5', 380, '5 Processed data', 'Load and calculate', 'Load the accepted rows into the data store and calculate every field (requirements 4 to 4.23).', 'We work out the figures.',
 'Runs as a task (DHS_Load), then the calculations. Replaces "refresh the pivots".', 'Processing', 'Finance', 'CFGC Consultant', 'CFGC Consultant',
 'Action', 'ResponseSet_Action', null, null, null, null, null, null, 'High', null),
-- 6 Checks and sign-off
('6.1', 390, '6 Checks and sign-off', 'Agrees to the AR balance', 'Does the unpaid total agree closely enough with the AR balance in 1.4?', 'Do the totals match your books?',
 'The difference is shown alongside.', 'Checks', 'Management', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, 'High', null),
('6.2', 400, '6 Checks and sign-off', 'Extreme values reviewed', 'Have extreme terms, terms taken and delinquent days been reviewed (largest and smallest)?', 'Have odd dates been looked at?',
 'For example dates of 01/01/1900.', 'Checks', 'Management', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, 'Medium', null),
('6.3', 410, '6 Checks and sign-off', 'Unusual customers explained', 'Have customers far from the average been explained or corrected?', 'Are unusual customers explained?',
 'Rule 3.05 and the customer details view.', 'Checks', 'Management', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, 'Medium', null),
('6.4', 420, '6 Checks and sign-off', 'Sign-off', 'Is the data ready for analysis?', 'Can we start the analysis?',
 'Nothing reaches the reports until this is approved.', 'Checks', 'Management', 'CFGC Consultant', 'Finance Director', 'Choice', 'ResponseSet_Approval', null, null, null, null, null, null, 'High', null),
-- 7 Reports and what-if (settings; the reports come with the charting engine)
('7.1', 430, '7 Reports and what-if', 'Good and bad payers', 'How many days late separates a good payer from a bad payer?', 'When is a customer a late payer?',
 'Collection segmentation.', 'Reports', 'Management', 'CFGC Consultant', 'Finance Director', 'Number', 'Custom', 'days', 'Higher', 0, 0, 0, 365, 'Low', null),
('7.2', 440, '7 Reports and what-if', 'Big customers', 'What share of sales makes a customer "big"? (80% is the usual starting point)', 'How much of your sales come from your biggest customers?',
 'Sales coverage for collection segmentation (the 80/20 rule).', 'Reports', 'Management', 'CFGC Consultant', 'Finance Director', 'Number', 'Custom', '%', 'Higher', 0, 0, 0, 100, 'Low', null),
('7.3', 450, '7 Reports and what-if', 'Target weighted average term', 'What target weighted average term (days) should the terms segmentation use?', 'What payment term are you aiming for?',
 'Produces the cash release from shorter terms.', 'Reports', 'Management', 'CFGC Consultant', 'Finance Director', 'Number', 'Custom', 'days', 'Higher', 0, 0, 0, 365, 'Low', null),
('7.4', 460, '7 Reports and what-if', 'Customer targets', 'Set a target per customer to work out the potential cash release.', 'Set targets for your biggest customers.',
 'Details and targets view.', 'Reports', 'Management', 'CFGC Consultant', 'Finance Director', 'Review', 'ResponseSet_Review', null, null, null, null, null, null, 'Medium', null);

-- question-specific answers
DECLARE @C TABLE (Ref varchar(10), Ord int, Answer varchar(400), Score decimal(5,2), Req varchar(20));
INSERT @C VALUES
('1.1', 1, 'GBP', 100, 'No'), ('1.1', 2, 'EUR', 100, 'No'), ('1.1', 3, 'USD', 100, 'No'), ('1.1', 4, 'Other', 100, 'Yes'),
('1.3', 1, 'Recorded', 100, 'No'), ('1.4', 1, 'Recorded', 100, 'No'),
('1.6', 1, '30 days net', 100, 'No'), ('1.6', 2, '30 days end of month', 100, 'No'), ('1.6', 3, '60 days net', 100, 'No'), ('1.6', 4, 'Mixed', 100, 'Yes'),
('1.8', 1, 'Yes', 100, 'Yes'), ('1.8', 2, 'No', 100, 'No'), ('1.9', 1, 'Yes', 100, 'Yes'), ('1.9', 2, 'No', 100, 'No'),
('2.1', 1, 'Sent to the client', 100, 'No'), ('2.1', 2, 'Not sent yet', 0, 'No'),
('5.1', 1, 'Use the defaults', 100, 'No'), ('5.1', 2, 'Changed (see note)', 100, 'Yes'),
('5.2', 1, 'Use the defaults', 100, 'No'), ('5.2', 2, 'Changed (see note)', 100, 'Yes'),
('5.3', 1, 'Use the defaults', 100, 'No'), ('5.3', 2, 'Changed (see note)', 100, 'Yes'),
('5.4', 1, 'Leave blank', 100, 'No'), ('5.4', 2, 'Count to the data end date', 100, 'No'),
('7.1', 1, 'Recorded', 100, 'No'), ('7.2', 1, 'Recorded', 100, 'No'), ('7.3', 1, 'Recorded', 100, 'No');

---------------------------------------------------------------------------------------------- load
BEGIN TRAN;

INSERT INTO CFG.Playbooks_Library (StatusID, OrganisationsID, pbName, pbVersion, pbDescription, Created, CreatedBy,
                                   pbListingStatus, pbSummary, pbListing, pbDownloadPrice, pbExecutionPrice, pbUpgradePrice, pbCurrency,
                                   pbPublished, pbPublishedBy)
VALUES (@Active, @Owner, @Name, @Version,
        'Cash for Growth Club''s Accounts Receivable Model: from the client''s organisation profile and transaction data, through column mapping, validation and calculation, to a signed-off data set ready for the AR reports and what-if analysis.',
        @Now, 'Setup', 'Published',
        'Find the cash tied up in your receivables: profile, data request, mapping, validation, calculations, checks and reports.',
        N'Draft v0.1 for review. Built from AR Calculations and Definitions, How to Use - AR Model, the requirements list 1 to 4.23 and validation rules 3.00 to 3.09.',
        0, 0, 0, 'GBP', @Now, 'Setup');

SELECT @Lib = Playbooks_LibraryID FROM CFG.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version;

INSERT INTO CFG.PlayBooks_Library_Questions (StatusID, Playbooks_LibraryID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber, pbqQuestion,
                                             pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, Created, CreatedBy)
SELECT @Active, @Lib, q.Sec, q.Title, q.Ord, q.Ref, q.Question, q.Guide, q.Plain, q.Grp, @Now, 'Setup'
FROM   @Q q ORDER BY q.Ord;

DECLARE @Map TABLE (Ref varchar(10) PRIMARY KEY, QID nvarchar(20));
INSERT @Map SELECT pbqQNumber, PlayBooks_Library_QuestionsID FROM CFG.PlayBooks_Library_Questions WHERE Playbooks_LibraryID = @Lib;
IF (SELECT COUNT(*) FROM @Map) <> (SELECT COUNT(*) FROM @Q) RAISERROR('Not every question was loaded.', 16, 1);

INSERT INTO CFG.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
SELECT @Active, m.QID, k.kOrder, k.kName, CASE WHEN k.kRequiresDetail = 1 THEN 'Yes' ELSE 'No' END, k.kSelectedValue, k.KeywordsID, @Now, 'Setup'
FROM   @Q q JOIN @Map m ON m.Ref = q.Ref
JOIN   CFG.Keywords k ON k.OrganisationsID = @SysOrg AND k.kCategoryName = q.RSet
WHERE  q.RSet <> 'Custom';
INSERT INTO CFG.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
SELECT @Active, m.QID, c.Ord, c.Answer, c.Req, c.Score, NULL, @Now, 'Setup'
FROM   @C c JOIN @Map m ON m.Ref = c.Ref;

INSERT INTO CFG.PlayBooks_Library_Questions_Categories (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqcCategoryName, Created, CreatedBy)
SELECT @Active, @Owner, m.QID, q.Cat, @Now, 'Setup' FROM @Q q JOIN @Map m ON m.Ref = q.Ref;

INSERT INTO CFG.PlayBooks_Library_Questions_Workflows (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqwResponsible, pbqwAccountable,
                                                       pbqwCommunicated, pbqwInformed, Created, CreatedBy)
SELECT @Active, @Owner, m.QID, q.Resp, q.Acc, 'Finance Director', 'Management', @Now, 'Setup'
FROM   @Q q JOIN @Map m ON m.Ref = q.Ref;

INSERT INTO CFG.Playbooks_Library_Question_Rules (Playbooks_LibraryID, Reference, AnswerType, ParentReference, Unit, Direction, PassValue, WarnValue,
                                                  MinValue, MaxValue, EvidenceType, Impact, RiskStatement)
SELECT @Lib, q.Ref, q.AnswerType, null, q.Unit, q.Dir, q.PassV, q.WarnV, q.MinV, q.MaxV, null, q.Impact, q.Risk FROM @Q q;

COMMIT;

SELECT Playbook = @Name, Version = @Version, Questions = (SELECT COUNT(*) FROM @Map),
       Answers = (SELECT COUNT(*) FROM CFG.PlayBooks_Library_Questions_Responses r JOIN @Map m ON m.QID = r.PlayBooks_Library_QuestionsID),
       Sections = (SELECT COUNT(DISTINCT Sec) FROM @Q);
SELECT AnswerType, Questions = COUNT(*) FROM @Q GROUP BY AnswerType ORDER BY 2 DESC;
GO

---------------------------------------------------------------------------------------------- demo: Nova Forge's collection and workbook
DECLARE @Lib nvarchar(20) = (SELECT Playbooks_LibraryID FROM CFG.Playbooks_Library
                             WHERE OrganisationsID = CFG.GETOrganisationID('GETID', '/Cash for Growth Club') AND pbName = 'Accounts Receivable Model' AND pbVersion = '0.1'),
        @Org nvarchar(20) = CFG.GETOrganisationID('GETID', '/Nova Forge'), @Col nvarchar(20), @WB nvarchar(20);

SELECT @Col = Playbooks_CollectionID FROM CFG.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @Lib;
IF @Col IS NULL BEGIN
    EXEC CFG.Playbooks_Library_Catalog_Manage 'CopyL2C', @inParm1 = @Lib, @inParm2 = '/Nova Forge', @inTitle = 'Accounts Receivable Model';
    SELECT @Col = Playbooks_CollectionID FROM CFG.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @Lib;
END

SELECT @WB = WorkbooksID FROM CFG.Workbooks WHERE OrganisationsID = @Org AND PlayBooks_CollectionID = @Col AND WorkBookName = 'AR review Q4 2026';
IF @WB IS NULL BEGIN
    EXEC CFG.Playbooks_Library_Catalog_Manage 'CopyC2W', @inParm1 = @Col, @inParm2 = 'AR review Q4 2026', @inStartDate = '2026-11-02', @inDueDate = '2026-12-18';
    SELECT @WB = WorkbooksID FROM CFG.Workbooks WHERE OrganisationsID = @Org AND PlayBooks_CollectionID = @Col AND WorkBookName = 'AR review Q4 2026';
END

IF EXISTS (SELECT 1 FROM CFG.Workbooks_Assignments WHERE WorkbooksID = @WB AND AnsweredDate IS NOT NULL) BEGIN
    PRINT 'The Nova Forge workbook already has answers.';
    RETURN;
END

-- K = kind: C choice (Response), N number, D date, T text, F file
DECLARE @A TABLE (Ref varchar(10), K char(1), Resp varchar(400), Num decimal(18,2), Dt date, Txt varchar(4000), Who varchar(60));
INSERT @A VALUES
('1.1', 'C', 'GBP', null, null, null, 'Finance Director'),
('1.2', 'D', null, null, '2026-03-31', null, 'Finance Director'),
('1.3', 'N', null, 4850000, null, 'From the 2025/26 accounts, excluding VAT.', 'Finance Director'),
('1.4', 'N', null, 920000, null, 'At 31 October 2026, excluding doubtful debt.', 'Finance Director'),
('1.5', 'T', null, null, null, 'Sage 200', 'Finance Director'),
('1.6', 'C', '30 days end of month', null, null, null, 'Finance Director'),
('1.7', 'T', null, null, null, 'UK, with the offices in Spain and the USA.', 'Finance Director'),
('1.8', 'C', 'No', null, null, null, 'Finance Director'),
('1.9', 'C', 'No', null, null, null, 'Finance Director'),
('2.1', 'C', 'Sent to the client', null, null, 'Sent with the notes on 2 November 2026.', 'CFGC Consultant'),
('2.2', 'D', null, null, '2019-05-01', null, 'Credit Controller'),
('2.3', 'D', null, null, '2020-04-30', null, 'Credit Controller'),
('2.4', 'D', null, null, '2023-03-30', null, 'Credit Controller'),
('2.5', 'F', null, null, null, 'Nova_Forge_AR Transactional Data 2019-2020.csv', 'Credit Controller'),
('2.6', 'C', 'Done', null, null, 'Imported 28,386 rows (DHS_Import).', 'CFGC Consultant'),
('3.1', 'C', 'Mapped', null, null, 'INVOICE_NUMBER', 'CFGC Consultant'),
('3.2', 'C', 'Mapped', null, null, 'CUSTOMER_NAME', 'CFGC Consultant'),
('3.3', 'C', 'Mapped', null, null, 'CUSTOMER_ID', 'CFGC Consultant'),
('3.4', 'C', 'Mapped', null, null, 'INVOICE_VALUE', 'CFGC Consultant'),
('3.5', 'C', 'Mapped', null, null, 'INVOICE_DATE_DDMMYYYY', 'CFGC Consultant'),
('3.6', 'C', 'Mapped', null, null, 'DUE_DATE_DDMMYYYY', 'CFGC Consultant'),
('3.7', 'C', 'Mapped', null, null, 'PAYMENT_DATE__DDMMYYYY', 'CFGC Consultant'),
('3.8', 'C', 'Mapped', null, null, 'Region_if_multiple_regions', 'CFGC Consultant'),
('3.9', 'C', 'Not in the file', null, null, 'Credit notes are the negative values.', 'CFGC Consultant'),
('3.10', 'C', 'Mapped', null, null, 'Factored', 'CFGC Consultant'),
('3.11', 'C', 'Not in the file', null, null, null, 'CFGC Consultant'),
('3.12', 'C', 'Mapped', null, null, 'Terms_of_Payment_Reseller', 'CFGC Consultant'),
('3.13', 'C', 'Not in the file', null, null, null, 'CFGC Consultant'),
('3.14', 'C', 'Mapped', null, null, 'DISPATCH_DATE_DDMMYYYY', 'CFGC Consultant'),
('3.15', 'C', 'Mapped', null, null, 'Payment_Method', 'CFGC Consultant'),
('4.1', 'C', 'Done', null, null, '28,386 rows checked: 200 rejected, 10,084 warned.', 'CFGC Consultant');

DECLARE @Ref varchar(10), @K char(1), @Resp varchar(400), @Num decimal(18,2), @Dt date, @Txt varchar(4000), @Who varchar(60), @Asg varchar(20);
DECLARE a CURSOR LOCAL FAST_FORWARD FOR SELECT Ref, K, Resp, Num, Dt, Txt, Who FROM @A;
OPEN a; FETCH a INTO @Ref, @K, @Resp, @Num, @Dt, @Txt, @Who;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @Asg = Workbooks_AssignmentsID FROM CFG.Workbooks_Assignments WHERE WorkbooksID = @WB AND pbqQReference = @Ref;
    IF @K = 'C' EXEC CFG.Workbooks_Answer_Manage 'ANSWER', @inWorkbookID = @WB, @inReference = @Ref, @inResponse = @Resp, @inComment = @Txt, @inAnsweredBy = @Who;
    IF @K = 'N' EXEC CFG.Workbooks_Answer_Value 'NUMBER', @inAssignmentID = @Asg, @inNumber = @Num, @inComment = @Txt, @inBy = @Who;
    IF @K = 'D' EXEC CFG.Workbooks_Answer_Value 'DATE', @inAssignmentID = @Asg, @inDate = @Dt, @inBy = @Who;
    IF @K = 'T' EXEC CFG.Workbooks_Answer_Value 'TEXT', @inAssignmentID = @Asg, @inComment = @Txt, @inBy = @Who;
    IF @K = 'F' EXEC CFG.Workbooks_Answer_Value 'DOCUMENT', @inAssignmentID = @Asg, @inFileName = @Txt,
                     @inStoragePath = 'demo/Nova Forge/Nova_Forge_AR Transactional Data 2019-2020.csv', @inDocumentStatus = 'Provided', @inBy = @Who;
    FETCH a INTO @Ref, @K, @Resp, @Num, @Dt, @Txt, @Who;
END
CLOSE a; DEALLOCATE a;

SELECT pbqQReference, r.pbqrResponse, AnswerNumber, AnswerResult, AnswerFileName, LEFT(AnswerComment, 50) Comment, AnsweredBy
FROM   CFG.Workbooks_Assignments w LEFT JOIN CFG.PlayBooks_Collection_Questions_Responses r ON r.PlayBooks_Collection_Questions_ResponsesID = w.PlayBooks_Collection_Questions_ResponsesID
WHERE  w.WorkbooksID = @WB AND w.AnsweredDate IS NOT NULL;
GO

---------------------------------------------------------------------------------------------- repair (6.11.11.003): 1.8 and 1.9 are facts
-- First loaded with the Yes / Partly / No answer set, where "No" scores 0 and shows as a problem. They now have their own
-- Yes and No, both complete. Brings an already-loaded library, its collections and workbooks into line.
DECLARE @Lib nvarchar(20) = (SELECT Playbooks_LibraryID FROM CFG.Playbooks_Library
                             WHERE OrganisationsID = CFG.GETOrganisationID('GETID', '/Cash for Growth Club') AND pbName = 'Accounts Receivable Model' AND pbVersion = '0.1');
DELETE r FROM CFG.PlayBooks_Library_Questions_Responses r
JOIN   CFG.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID
WHERE  q.Playbooks_LibraryID = @Lib AND q.pbqQNumber IN ('1.8', '1.9') AND r.pbqrResponse = 'Partly';
UPDATE r SET pbqrScore = 100, pbqrKeywordsID = NULL, pbqrIsRequired = CASE r.pbqrResponse WHEN 'Yes' THEN 'Yes' ELSE 'No' END,
             pbqrOrder = CASE r.pbqrResponse WHEN 'Yes' THEN 1 ELSE 2 END
FROM   CFG.PlayBooks_Library_Questions_Responses r
JOIN   CFG.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID
WHERE  q.Playbooks_LibraryID = @Lib AND q.pbqQNumber IN ('1.8', '1.9') AND (r.pbqrScore <> 100 OR r.pbqrKeywordsID IS NOT NULL);
PRINT CONCAT('Library answers repaired: ', @@ROWCOUNT);

DELETE r FROM CFG.PlayBooks_Collection_Questions_Responses r
JOIN   CFG.PlayBooks_Collection_Questions q ON q.PlayBooks_Collection_QuestionsID = r.PlayBooks_Collection_QuestionsID
JOIN   CFG.Playbooks_Collection c ON c.Playbooks_CollectionID = q.Playbooks_CollectionID
WHERE  c.Playbooks_LibraryID = @Lib AND q.pbqQNumber IN ('1.8', '1.9') AND r.pbqrResponse = 'Partly'
  AND  NOT EXISTS (SELECT 1 FROM CFG.Workbooks_Assignments w WHERE w.PlayBooks_Collection_Questions_ResponsesID = r.PlayBooks_Collection_Questions_ResponsesID);
UPDATE r SET pbqrScore = 100, pbqrKeywordsID = NULL, pbqrIsRequired = CASE r.pbqrResponse WHEN 'Yes' THEN 'Yes' ELSE 'No' END,
             pbqrOrder = CASE r.pbqrResponse WHEN 'Yes' THEN 1 ELSE 2 END
FROM   CFG.PlayBooks_Collection_Questions_Responses r
JOIN   CFG.PlayBooks_Collection_Questions q ON q.PlayBooks_Collection_QuestionsID = r.PlayBooks_Collection_QuestionsID
JOIN   CFG.Playbooks_Collection c ON c.Playbooks_CollectionID = q.Playbooks_CollectionID
WHERE  c.Playbooks_LibraryID = @Lib AND q.pbqQNumber IN ('1.8', '1.9') AND (r.pbqrScore <> 100 OR r.pbqrKeywordsID IS NOT NULL);
PRINT CONCAT('Collection answers repaired: ', @@ROWCOUNT);
GO
