/*  25_CFG_engine_v2_seed.sql  (CFGC 6.11.13.002 - playbook engine v2: CFGC's library and Nova Forge)

    Loads the shared engine's tables (sql/shared) with CFGC's content, read from the version 1 tables (left unchanged;
    26_CFG_engine_v2_switchover.sql clears them):
      0. clears the version 2 data - safe to run again
      1. report: "AR ledger export", the client file the Data Harvester imports: its fields (the column map's fields)
         and its validation rules (3.00 - 3.09)
      2. library: the Accounts Receivable Model, owned and published by Cash for Growth Club; answer types carried over
         (column mapping questions become Mapping, sign-off questions SignOff); upload question 2.5 needs the report above
      3. Nova Forge downloads it into its collection ("Accounts Receivable Model")
      4. its workbook "AR review Q4 2026" with the version 1 answers (31), the uploaded file as evidence, and the mapped
         columns as response values (SourceColumn)
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 0. clear version 2 data
DECLARE @t sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT x.n FROM (VALUES ('Playbooks'),('Playbooks_Listing'),('Playbooks_Sections'),('Playbooks_Questions'),('Playbooks_Answer_Options'),
                            ('Playbooks_Question_Categories'),('Playbooks_Question_RACI'),('Playbooks_Question_Conditions'),('Playbooks_Question_Reports'),
                            ('Reports'),('Reports_Fields'),('Reports_Rules'),('Workbooks_Questions'),('Workbooks_Answer_Options'),('Workbooks_Response_Values'),
                            ('Workbooks_RACI'),('Workbooks_Evidence'),('Workbooks_Evidence_Findings'),('Workbooks_Reviews')) x (n)
    CROSS APPLY (VALUES (x.n), ('Transactions_' + x.n)) y (t) WHERE OBJECT_ID('CFG.' + QUOTENAME(y.t)) IS NOT NULL
    -- (the cross apply only feeds the WHERE; each table is cleared below with its archive)
    GROUP BY x.n;
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = N'DELETE CFG.' + QUOTENAME(@t) + N'; DELETE CFG.' + QUOTENAME('Transactions_' + @t) + N';'; EXEC sp_executesql @sql;
    FETCH NEXT FROM c INTO @t;
END
CLOSE c; DEALLOCATE c;
DELETE CFG.Workbooks WHERE PlaybooksID IS NOT NULL;
DELETE CFG.Transactions_Workbooks WHERE PlaybooksID IS NOT NULL;
PRINT 'Version 2 data cleared.';
GO

---------------------------------------------------------------------------------------------- 1. the client ledger report (Data Harvester)
DECLARE @Owner nvarchar(20) = CFG.Library_OwnerID(), @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Now datetime = GETDATE(), @R nvarchar(20);
INSERT INTO CFG.Reports (StatusID, OrganisationsID, ReportKey, Version, StateID, Code, Name, Description, SourceSystem, ReportTypeID, Instructions, MaxAgeDays,
                         AllowedExtensions, ContainsPersonalData, ValidationInstructions, ExampleFileName, Created, CreatedBy)
VALUES (@Active, @Owner, 'AR_LEDGER', '1.0', CFG.KW('PlaybookState', 'Published'), 'AR-001', 'AR ledger export',
        'The client''s sales ledger: one row per invoice, open and paid, for the period agreed in step 2.',
        'The client''s accounting system (Sage, Xero, SAP ...)', CFG.KW('ReportType', 'CSV'),
        'Export every invoice raised in the period with its customer, dates, value, currency and payment date. CSV or Excel, one row per invoice, with a header row.',
        45, 'csv,xlsx,xls,txt', 1,
        'Rows are checked by rules 3.00 - 3.09: rejected rows are kept out of the analysis, warned rows are loaded and flagged for review in step 4.',
        'AR_Ledger_2026-10-31.csv', @Now, 'Setup');
SELECT @R = ReportsID FROM CFG.Reports WHERE ID = SCOPE_IDENTITY();
INSERT INTO CFG.Reports_Fields (StatusID, OrganisationsID, ReportsID, SortOrder, FieldName, FieldTypeID, IsRequired, Description, Created, CreatedBy)
SELECT @Active, @Owner, @R, MIN(m.SourceColumnNumber), m.DesiredTitle,
       CFG.KW('FieldType', CASE WHEN MAX(m.DesiredType) LIKE '%date%' THEN 'Date' WHEN MAX(m.DesiredType) LIKE '%decimal%' OR MAX(m.DesiredType) LIKE '%money%' THEN 'Money'
                                WHEN MAX(m.DesiredType) LIKE '%int%' THEN 'Number' ELSE 'Text' END),
       CASE WHEN m.DesiredTitle IN ('Invoice_Number', 'CustomerID', 'Invoice_Date', 'Due_Date', 'Invoice_Value') THEN 1 ELSE 0 END, MAX(m.DesiredType), @Now, 'Setup'
FROM   CFG.DHS_ConfigDataColumnMap m WHERE m.ReportType = 'Nova_Forge_AR' AND m.ForDataHub = 1 AND m.DesiredTitle IS NOT NULL
GROUP  BY m.DesiredTitle;
INSERT INTO CFG.Reports_Rules (StatusID, OrganisationsID, ReportsID, RuleCode, RuleName, CheckTypeID, Field1, Field2, Value, OnDetectionID, UnlessCheckTypeID, UnlessField1,
                               RuleStateID, SortOrder, Notes, Created, CreatedBy)
SELECT @Active, @Owner, @R, v.RuleCode, v.RuleName, CFG.KW('CheckType', CFG.KWName(v.CheckTypeID)), v.Field1, v.Field2, CAST(v.Threshold AS varchar(200)),
       CFG.KW('OnDetection', CFG.KWName(v.OnDetectionID)), CFG.KW('CheckType', CFG.KWName(v.UnlessCheckTypeID)), v.UnlessField1,
       CFG.KW('RuleState', ISNULL(CFG.KWName(v.StatusID), 'Implemented')), v.RuleOrder, v.Description, @Now, 'Setup'
FROM   CFG.DHS_ConfigValidationRules v WHERE v.ReportType IS NULL;   -- the general rules (a rule for one data flow overrides them)
DECLARE @nF int = (SELECT COUNT(*) FROM CFG.Reports_Fields), @nR int = (SELECT COUNT(*) FROM CFG.Reports_Rules);
PRINT CONCAT('AR ledger export: ', @nF, ' fields, ', @nR, ' rules');
GO

---------------------------------------------------------------------------------------------- 2. library: the Accounts Receivable Model
DECLARE @Owner nvarchar(20) = CFG.Library_OwnerID(), @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Now datetime = GETDATE(), @Old nvarchar(20), @New nvarchar(20), @Prefix varchar(12) = 'ARMODEL';
SELECT @Old = Playbooks_LibraryID FROM CFG.Playbooks_Library WHERE pbName = 'Accounts Receivable Model';
IF @Old IS NULL BEGIN RAISERROR('The version 1 Accounts Receivable Model is not loaded (22_CFG_load_ar_model.sql).', 16, 1); RETURN; END

INSERT INTO CFG.Playbooks (StatusID, OrganisationsID, KindID, Name, Description, StandardName, StandardVersion, Version, StateID, PublisherOrganisationsID, PublisherName,
                           ValidFrom, Notes, Created, CreatedBy)
SELECT @Active, @Owner, CFG.KW('PlaybookKind', 'Library'), l.pbName, l.pbDescription, 'Cash for Growth Club', 'AR Model', l.pbVersion,
       CFG.KW('PlaybookState', 'Published'), @Owner, 'Cash for Growth Club', '2026-11-11', l.Notes, @Now, 'Setup'
FROM   CFG.Playbooks_Library l WHERE l.Playbooks_LibraryID = @Old;
SELECT @New = PlaybooksID FROM CFG.Playbooks WHERE ID = SCOPE_IDENTITY();
INSERT INTO CFG.Playbooks_Listing (StatusID, OrganisationsID, PlaybooksID, ListingStatusID, Summary, Listing, Published, PublishedBy, Created, CreatedBy)
SELECT @Active, @Owner, @New, CFG.KW('ListingStatus', 'Published'),
       ISNULL(l.pbSummary, 'Cash for Growth Club''s accounts receivable review: the client''s ledger in, checked and analysed, out come the reports and what-if.'),
       l.pbListing, @Now, 'Setup', @Now, 'Setup'
FROM   CFG.Playbooks_Library l WHERE l.Playbooks_LibraryID = @Old;

INSERT INTO CFG.Playbooks_Sections (StatusID, OrganisationsID, PlaybooksID, SectionKey, Code, Name, SortOrder, Created, CreatedBy)
SELECT @Active, @Owner, @New, CONCAT(@Prefix, ':S:', LEFT(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') - 1)),
       LEFT(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') - 1), LTRIM(SUBSTRING(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') + 1, 200)), MIN(s.pbqQOrder), @Now, 'Setup'
FROM   CFG.PlayBooks_Library_Questions s WHERE s.Playbooks_LibraryID = @Old GROUP BY s.pbqSection;

-- the answer type: as in version 1, except column mapping (Mapped / Not in the file) and sign-off (Approved / Not yet) questions
INSERT INTO CFG.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, Playbooks_SectionsID, SortOrder, QuestionKey, Reference, Title, Question, QuestionPlain,
                                     Guidance, AnswerTypeID, Unit, DirectionID, PassValue, WarnValue, MinValue, MaxValue, EvidenceRequired, ImpactID, RiskStatement,
                                     DefaultGroupName, Created, CreatedBy)
SELECT @Active, @Owner, @New, s.Playbooks_SectionsID, q.pbqQOrder, CONCAT(@Prefix, ':', q.pbqQNumber), q.pbqQNumber, q.pbqSubSection, q.pbqQuestion,
       q.pbqQuestionPlain, q.pbqQuestionDescription,
       CFG.KW('AnswerType', CASE WHEN EXISTS (SELECT 1 FROM CFG.PlayBooks_Library_Questions_Responses lr JOIN CFG.Keywords k ON k.KeywordsID = lr.pbqrKeywordsID
                                              WHERE lr.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID AND k.kCategoryName = 'ResponseSet_Mapped') THEN 'Mapping'
                                 WHEN EXISTS (SELECT 1 FROM CFG.PlayBooks_Library_Questions_Responses lr JOIN CFG.Keywords k ON k.KeywordsID = lr.pbqrKeywordsID
                                              WHERE lr.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID AND k.kCategoryName = 'ResponseSet_Approval') THEN 'SignOff'
                                 ELSE ISNULL(r.AnswerType, 'Choice') END),
       r.Unit, CFG.KW('Direction', r.Direction), r.PassValue, r.WarnValue, r.MinValue, r.MaxValue, CASE WHEN r.AnswerType = 'Document' THEN 1 ELSE 0 END,
       CFG.KW('Impact', r.Impact), r.RiskStatement, q.pbqGroupName, @Now, 'Setup'
FROM   CFG.PlayBooks_Library_Questions q
JOIN   CFG.Playbooks_Sections s ON s.PlaybooksID = @New AND s.SectionKey = CONCAT(@Prefix, ':S:', LEFT(q.pbqSection, CHARINDEX(' ', q.pbqSection + ' ') - 1))
LEFT JOIN CFG.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = @Old AND r.Reference = q.pbqQNumber
WHERE  q.Playbooks_LibraryID = @Old;
UPDATE n SET ParentQuestionsID = p.Playbooks_QuestionsID
FROM   CFG.Playbooks_Questions n
JOIN   CFG.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = @Old AND r.Reference = n.Reference AND r.ParentReference IS NOT NULL
JOIN   CFG.Playbooks_Questions p ON p.PlaybooksID = @New AND p.Reference = r.ParentReference
WHERE  n.PlaybooksID = @New;

INSERT INTO CFG.Playbooks_Answer_Options (StatusID, OrganisationsID, Playbooks_QuestionsID, OptionKey, SortOrder, AnswerText, AnswerValue, KeywordsID, Score,
                                          RequiresComment, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, CONCAT(n.QuestionKey, ':', r.pbqrOrder), r.pbqrOrder, r.pbqrResponse,
       CASE WHEN k.kCategoryName = 'ResponseSet_Measured' THEN CASE r.pbqrOrder WHEN 1 THEN 'Pass' WHEN 2 THEN 'Warn' ELSE 'Fail' END END,
       r.pbqrKeywordsID, r.pbqrScore, CASE WHEN r.pbqrIsRequired = 'Yes' THEN 1 ELSE 0 END, @Now, 'Setup'
FROM   CFG.PlayBooks_Library_Questions_Responses r
JOIN   CFG.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
JOIN   CFG.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber
LEFT JOIN CFG.Keywords k ON k.KeywordsID = r.pbqrKeywordsID;

INSERT INTO CFG.Playbooks_Question_Categories (StatusID, OrganisationsID, Playbooks_QuestionsID, CategoryName, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, c.pbqcCategoryName, @Now, 'Setup'
FROM   CFG.PlayBooks_Library_Questions_Categories c
JOIN   CFG.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = c.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
JOIN   CFG.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber;

INSERT INTO CFG.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, RoleName, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, CFG.KW('RACI', x.R), x.RoleName, @Now, 'Setup'
FROM   CFG.PlayBooks_Library_Questions_Workflows w
JOIN   CFG.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = w.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
JOIN   CFG.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber
CROSS APPLY (VALUES ('R', w.pbqwResponsible), ('A', w.pbqwAccountable), ('C', w.pbqwCommunicated), ('I', w.pbqwInformed)) x (R, RoleName)
WHERE  NULLIF(TRIM(x.RoleName), '') IS NOT NULL;
INSERT INTO CFG.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, GroupName, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, CFG.KW('RACI', 'R'), n.DefaultGroupName, @Now, 'Setup'
FROM   CFG.Playbooks_Questions n WHERE n.PlaybooksID = @New AND n.DefaultGroupName IS NOT NULL;

-- the upload question needs the client's ledger
INSERT INTO CFG.Playbooks_Question_Reports (StatusID, OrganisationsID, Playbooks_QuestionsID, ReportsID, IsRequired, Purpose, SortOrder, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, r.ReportsID, 1, 'The ledger the Data Harvester imports and checks', 1, @Now, 'Setup'
FROM   CFG.Playbooks_Questions n JOIN CFG.Reports r ON r.ReportKey = 'AR_LEDGER'
WHERE  n.PlaybooksID = @New AND n.AnswerTypeID = CFG.KW('AnswerType', 'Document');
SELECT Type = CFG.KWName(AnswerTypeID), n = COUNT(*) FROM CFG.Playbooks_Questions WHERE PlaybooksID = @New GROUP BY AnswerTypeID ORDER BY 1;
GO

---------------------------------------------------------------------------------------------- 3. Nova Forge downloads it; 4. its workbook with the version 1 answers
DECLARE @lib nvarchar(20) = (SELECT PlaybooksID FROM CFG.Playbooks WHERE KindID = CFG.KW('PlaybookKind', 'Library') AND Name = 'Accounts Receivable Model'),
        @pb nvarchar(20), @old nvarchar(20), @new nvarchar(20), @start datetime, @due datetime,
        @Nova nvarchar(20) = CFG.GETOrganisationID('GETID', 'CFGNOVA');
EXEC CFG.Playbook_Manage 'DOWNLOAD', @lib, @inTitle = 'Accounts Receivable Model', @inOrg = 'CFGNOVA', @inBy = 'Setup';
SELECT @pb = PlaybooksID FROM CFG.Playbooks WHERE OrganisationsID = @Nova AND KindID = CFG.KW('PlaybookKind', 'Collection');
SELECT @old = WorkbooksID, @start = AssignedDate, @due = DueDate FROM CFG.Workbooks WHERE OrganisationsID = @Nova AND WorkBookName = 'AR review Q4 2026' AND PlaybooksID IS NULL;
EXEC CFG.Workbook_Create @pb, 'AR review Q4 2026', @inStartDate = @start, @inDueDate = @due, @inBy = 'Setup';
SELECT @new = WorkbooksID FROM CFG.Workbooks WHERE OrganisationsID = @Nova AND WorkBookName = 'AR review Q4 2026' AND PlaybooksID = @pb;

UPDATE wq SET Workbooks_Answer_OptionsID = ao.Workbooks_Answer_OptionsID, Score = ao.Score,
       AnswerText = CASE WHEN ACE_t.T IN ('Text') THEN LEFT(a.AnswerComment, 500) WHEN ACE_t.T = 'Date' THEN a.AnswerComment ELSE ao.AnswerText END,
       TextValue = CASE WHEN ACE_t.T = 'Text' THEN a.AnswerComment END,
       DateValue = CASE WHEN ACE_t.T = 'Date' THEN TRY_PARSE(a.AnswerComment AS date USING 'en-GB') END,
       NumberValue = a.AnswerNumber, ResultID = CFG.KW('ResultType', a.AnswerResult),
       Comment = CASE WHEN ACE_t.T IN ('Text', 'Date') THEN NULL ELSE a.AnswerComment END,
       ResponseStatusID = CFG.KW('ResponseStatus', 'Answered'), AnsweredBy = a.AnsweredBy, AnsweredDate = a.AnsweredDate, Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   CFG.Workbooks_Questions wq
CROSS APPLY (SELECT T = CFG.KWName(wq.AnswerTypeID)) ACE_t
JOIN   CFG.Workbooks_Assignments a ON a.WorkbooksID = @old AND a.pbqQReference = wq.Reference AND a.AnsweredDate IS NOT NULL
JOIN   CFG.PlayBooks_Collection_Questions_Responses r ON r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
JOIN   CFG.Workbooks_Answer_Options ao ON ao.Workbooks_QuestionsID = wq.Workbooks_QuestionsID AND ao.AnswerText = r.pbqrResponse AND ao.DimensionID IS NULL
WHERE  wq.WorkbooksID = @new;
-- the mapped columns, as response values
INSERT INTO CFG.Workbooks_Response_Values (StatusID, OrganisationsID, Workbooks_QuestionsID, FieldID, TextValue, SortOrder, Created, CreatedBy)
SELECT wq.StatusID, wq.OrganisationsID, wq.Workbooks_QuestionsID, CFG.KW('ResponseField', 'SourceColumn'), wq.Comment, 8, GETDATE(), 'Setup'
FROM   CFG.Workbooks_Questions wq
WHERE  wq.WorkbooksID = @new AND wq.AnswerTypeID = CFG.KW('AnswerType', 'Mapping') AND wq.AnswerText = 'Mapped' AND NULLIF(wq.Comment, '') IS NOT NULL;
-- the uploaded file, as evidence against the ledger report
INSERT INTO CFG.Workbooks_Evidence (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, ReportsID, FileName, StorageURI, UploadedBy, UploadedDate,
                                    ReportGeneratedDate, IsWithinAgeLimit, ValidationStatusID, Created, CreatedBy)
SELECT wq.StatusID, wq.OrganisationsID, @new, wq.Workbooks_QuestionsID, (SELECT ReportsID FROM CFG.Reports WHERE ReportKey = 'AR_LEDGER'),
       a.AnswerFileName, a.AnswerFilePath, a.AnsweredBy, a.AnsweredDate, a.AnsweredDate, 1, CFG.KW('ValidationStatus', 'Valid'), GETDATE(), 'Setup'
FROM   CFG.Workbooks_Questions wq JOIN CFG.Workbooks_Assignments a ON a.WorkbooksID = @old AND a.pbqQReference = wq.Reference
WHERE  wq.WorkbooksID = @new AND a.AnswerFileName IS NOT NULL;
EXEC CFG.Workbook_Recount @new;
SELECT WorkBookName, TotalQuestions, CompletedQuestions FROM CFG.Workbooks WHERE WorkbooksID = @new;
SELECT Type = CFG.KWName(AnswerTypeID), Answered = SUM(CASE WHEN AnsweredDate IS NOT NULL THEN 1 ELSE 0 END), Total = COUNT(*)
FROM   CFG.Workbooks_Questions WHERE WorkbooksID = @new GROUP BY AnswerTypeID ORDER BY 1;
GO
