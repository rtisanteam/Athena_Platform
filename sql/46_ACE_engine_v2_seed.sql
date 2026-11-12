/*  46_ACE_engine_v2_seed.sql  (playbook engine v2 - Athena-CE's library and demo data)

    Loads the new engine's tables (sql/shared) with Athena-CE's content. The version 1 tables are read, not changed, so
    the current portal keeps working until the switch-over; until then its workbook list ignores version 2 workbooks.
      0. clears the version 2 data (playbooks, reports, version 2 workbooks and their archives) - safe to run again
      1. reports: the evidence types (documents and data reports, with their fields) owned by AthenaCE
      2. library: ISO/IEC 27001:2022 and the Cyber Essentials Readiness Check, from the version 1 library
         (sections, questions, answers, categories, RACI, rules -> question columns, evidence links)
      3. library: the Risk Register: the standard areas of risk, answered likelihood x impact (answer type Risk)
      4. each demo organisation (ACE-DemoClient, TF-DemoClient, The Firm Ltd) downloads all three; ACE-DemoClient and
         TF-DemoClient keep their Statement of Applicability reasons; ACE-DemoClient excludes one area of risk
      5. workbooks as before (ISO readiness, ISO 2027 Q1 with its exclusions, Cyber Essentials), with the answers copied
         from the version 1 workbooks; The Firm Ltd gets a Cyber Essentials workbook too
      6. a live Risk Register workbook for each, with risks scored, a risk of its own, and earlier reviews
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- transitional: the version 1 workbook list ignores version 2 workbooks
DECLARE @def nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID('ACE.Workbooks_View'));
IF @def NOT LIKE '%PlaybooksID is null%' BEGIN
    SET @def = STUFF(@def, PATINDEX('%create%', @def), 6, N'CREATE OR ALTER') + CHAR(10) + N'where       w.PlaybooksID is null   -- version 2 workbooks are not shown here (until the switch-over)';
    EXEC sp_executesql @def;
END
GO

---------------------------------------------------------------------------------------------- 0. clear version 2 data
DECLARE @t sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.tables WHERE schema_id = SCHEMA_ID('ACE')
    AND name IN ('Playbooks','Playbooks_Listing','Playbooks_Sections','Playbooks_Questions','Playbooks_Answer_Options','Playbooks_Question_Categories',
                 'Playbooks_Question_RACI','Playbooks_Question_Conditions','Playbooks_Question_Reports','Reports','Reports_Fields','Reports_Rules',
                 'Workbooks_Questions','Workbooks_Answer_Options','Workbooks_Response_Values','Workbooks_RACI','Workbooks_Evidence',
                 'Workbooks_Evidence_Findings','Workbooks_Reviews')
    UNION ALL SELECT 'Transactions_' + name FROM sys.tables WHERE schema_id = SCHEMA_ID('ACE')
    AND name IN ('Playbooks','Playbooks_Listing','Playbooks_Sections','Playbooks_Questions','Playbooks_Answer_Options','Playbooks_Question_Categories',
                 'Playbooks_Question_RACI','Playbooks_Question_Conditions','Playbooks_Question_Reports','Reports','Reports_Fields','Reports_Rules',
                 'Workbooks_Questions','Workbooks_Answer_Options','Workbooks_Response_Values','Workbooks_RACI','Workbooks_Evidence',
                 'Workbooks_Evidence_Findings','Workbooks_Reviews');
OPEN c; FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0 BEGIN SET @sql = N'DELETE ACE.' + QUOTENAME(@t); EXEC sp_executesql @sql; FETCH NEXT FROM c INTO @t; END
CLOSE c; DEALLOCATE c;
DELETE ACE.Transactions_Workbooks WHERE PlaybooksID IS NOT NULL;
DELETE ACE.Workbooks WHERE PlaybooksID IS NOT NULL;
DELETE ACE.Transactions_Workbooks WHERE PlaybooksID IS NOT NULL;
PRINT 'Version 2 data cleared.';
GO

---------------------------------------------------------------------------------------------- 1. reports (evidence definitions)
DECLARE @Owner nvarchar(20) = ACE.Library_OwnerID(), @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Now datetime = GETDATE();
INSERT INTO ACE.Reports (StatusID, OrganisationsID, ReportKey, Version, StateID, Code, Name, Description, ReportTypeID, MaxAgeDays, AllowedExtensions,
                         ContainsPersonalData, ProcessTaskType, Created, CreatedBy)
SELECT @Active, @Owner, e.EvidenceType, '1.0', ACE.KW('PlaybookState', 'Published'), e.EvidenceType, e.etName, e.etDescription,
       ACE.KW('ReportType', CASE WHEN e.etKind = 'DataReport' THEN 'CSV' ELSE 'PDF' END),
       CASE WHEN e.etKind = 'DataReport' THEN 30 ELSE 365 END,
       CASE WHEN e.etKind = 'DataReport' THEN 'csv,xlsx' ELSE 'pdf,docx' END,
       CASE WHEN e.etKind = 'DataReport' THEN 1 ELSE 0 END, e.etProcessTaskType, @Now, 'Setup'
FROM   ACE.Evidence_Types e WHERE ISNULL(e.Enabled, 1) = 1;
INSERT INTO ACE.Reports_Fields (StatusID, OrganisationsID, ReportsID, SortOrder, FieldName, FieldTypeID, IsRequired, Created, CreatedBy)
SELECT @Active, @Owner, r.ReportsID, f.ordinal, TRIM(f.value), ACE.KW('FieldType', 'Text'), 1, @Now, 'Setup'
FROM   ACE.Evidence_Types e JOIN ACE.Reports r ON r.ReportKey = e.EvidenceType
CROSS APPLY STRING_SPLIT(e.etFields, ',', 1) f WHERE NULLIF(TRIM(e.etFields), '') IS NOT NULL;
DECLARE @nR int = (SELECT COUNT(*) FROM ACE.Reports); PRINT CONCAT('Reports: ', @nR);
GO

---------------------------------------------------------------------------------------------- 2. library: ISO 27001 and Cyber Essentials from version 1
DECLARE @Owner nvarchar(20) = ACE.Library_OwnerID(), @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Now datetime = GETDATE(), @Old nvarchar(20), @New nvarchar(20), @Name varchar(200), @Prefix varchar(12);
DECLARE lib CURSOR LOCAL FAST_FORWARD FOR
    SELECT Playbooks_LibraryID, pbName, CASE WHEN pbName LIKE 'ISO%' THEN 'ISO27001' ELSE 'CYBERESS' END
    FROM   ACE.Playbooks_Library WHERE pbName IN ('ISO/IEC 27001:2022 Information Security', 'Cyber Essentials Readiness Check');
OPEN lib; FETCH NEXT FROM lib INTO @Old, @Name, @Prefix;
WHILE @@FETCH_STATUS = 0 BEGIN
    INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, KindID, Name, Description, StandardName, StandardVersion, Version, StateID,
                               PublisherOrganisationsID, PublisherName, ValidFrom, Notes, Created, CreatedBy)
    SELECT @Active, @Owner, ACE.KW('PlaybookKind', 'Library'), l.pbName, l.pbDescription,
           CASE WHEN @Prefix = 'ISO27001' THEN 'ISO/IEC 27001' ELSE 'Cyber Essentials' END, CASE WHEN @Prefix = 'ISO27001' THEN '2022' ELSE 'Montpellier (2025)' END,
           l.pbVersion, ACE.KW('PlaybookState', 'Published'), @Owner, 'AthenaCE', '2026-11-01', l.Notes, @Now, 'Setup'
    FROM   ACE.Playbooks_Library l WHERE l.Playbooks_LibraryID = @Old;
    SELECT @New = PlaybooksID FROM ACE.Playbooks WHERE ID = SCOPE_IDENTITY();
    INSERT INTO ACE.Playbooks_Listing (StatusID, OrganisationsID, PlaybooksID, ListingStatusID, Summary, Listing, DownloadPrice, ExecutionPrice, UpgradePrice, Currency,
                                       Published, PublishedBy, Created, CreatedBy)
    SELECT @Active, @Owner, @New, ACE.KW('ListingStatus', 'Published'), l.pbSummary, l.pbListing, 0, 0, 0, ISNULL(l.pbCurrency, 'GBP'),
           ISNULL(l.pbPublished, @Now), 'Setup', @Now, 'Setup'
    FROM   ACE.Playbooks_Library l WHERE l.Playbooks_LibraryID = @Old;

    -- sections: "A.5 Organizational controls" -> code A.5, name Organizational controls
    INSERT INTO ACE.Playbooks_Sections (StatusID, OrganisationsID, PlaybooksID, SectionKey, Code, Name, SortOrder, Created, CreatedBy)
    SELECT @Active, @Owner, @New, CONCAT(@Prefix, ':S:', LEFT(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') - 1)),
           LEFT(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') - 1), LTRIM(SUBSTRING(s.pbqSection, CHARINDEX(' ', s.pbqSection + ' ') + 1, 200)),
           MIN(s.pbqQOrder), @Now, 'Setup'
    FROM   ACE.PlayBooks_Library_Questions s WHERE s.Playbooks_LibraryID = @Old GROUP BY s.pbqSection;

    -- questions, with their rule folded in
    INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, Playbooks_SectionsID, SortOrder, QuestionKey, Reference, Title, Question, QuestionPlain,
                                         Guidance, AnswerTypeID, Unit, DirectionID, PassValue, WarnValue, MinValue, MaxValue, EvidenceRequired, ImpactID, RiskStatement,
                                         DefaultGroupName, Created, CreatedBy)
    SELECT @Active, @Owner, @New, s.Playbooks_SectionsID, q.pbqQOrder, CONCAT(@Prefix, ':', q.pbqQNumber), q.pbqQNumber, q.pbqSubSection, q.pbqQuestion,
           q.pbqQuestionPlain, q.pbqQuestionDescription, ACE.KW('AnswerType', ISNULL(r.AnswerType, 'Choice')), r.Unit, ACE.KW('Direction', r.Direction),
           r.PassValue, r.WarnValue, r.MinValue, r.MaxValue, CASE WHEN r.AnswerType = 'Document' THEN 1 ELSE 0 END, ACE.KW('Impact', r.Impact), r.RiskStatement,
           q.pbqGroupName, @Now, 'Setup'
    FROM   ACE.PlayBooks_Library_Questions q
    JOIN   ACE.Playbooks_Sections s ON s.PlaybooksID = @New AND s.SectionKey = CONCAT(@Prefix, ':S:', LEFT(q.pbqSection, CHARINDEX(' ', q.pbqSection + ' ') - 1))
    LEFT JOIN ACE.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = @Old AND r.Reference = q.pbqQNumber
    WHERE  q.Playbooks_LibraryID = @Old;
    UPDATE n SET ParentQuestionsID = p.Playbooks_QuestionsID
    FROM   ACE.Playbooks_Questions n
    JOIN   ACE.Playbooks_Library_Question_Rules r ON r.Playbooks_LibraryID = @Old AND r.Reference = n.Reference AND r.ParentReference IS NOT NULL
    JOIN   ACE.Playbooks_Questions p ON p.PlaybooksID = @New AND p.Reference = r.ParentReference
    WHERE  n.PlaybooksID = @New;

    -- answers (number answers carry Pass / Warn / Fail)
    INSERT INTO ACE.Playbooks_Answer_Options (StatusID, OrganisationsID, Playbooks_QuestionsID, OptionKey, SortOrder, AnswerText, AnswerValue, KeywordsID, Score,
                                              RequiresComment, RequiresEvidence, Created, CreatedBy)
    SELECT @Active, @Owner, n.Playbooks_QuestionsID, CONCAT(n.QuestionKey, ':', r.pbqrOrder), r.pbqrOrder, r.pbqrResponse,
           CASE WHEN k.kCategoryName = 'ResponseSet_Measured' THEN CASE r.pbqrOrder WHEN 1 THEN 'Pass' WHEN 2 THEN 'Warn' ELSE 'Fail' END END,
           r.pbqrKeywordsID, r.pbqrScore, CASE WHEN r.pbqrIsRequired = 'Yes' THEN 1 ELSE 0 END, 0, @Now, 'Setup'
    FROM   ACE.PlayBooks_Library_Questions_Responses r
    JOIN   ACE.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
    JOIN   ACE.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber
    LEFT JOIN ACE.Keywords k ON k.KeywordsID = r.pbqrKeywordsID;

    INSERT INTO ACE.Playbooks_Question_Categories (StatusID, OrganisationsID, Playbooks_QuestionsID, CategoryName, Created, CreatedBy)
    SELECT @Active, @Owner, n.Playbooks_QuestionsID, c.pbqcCategoryName, @Now, 'Setup'
    FROM   ACE.PlayBooks_Library_Questions_Categories c
    JOIN   ACE.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = c.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
    JOIN   ACE.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber;

    -- RACI: one row per role
    INSERT INTO ACE.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, RoleName, Created, CreatedBy)
    SELECT @Active, @Owner, n.Playbooks_QuestionsID, ACE.KW('RACI', x.R), x.RoleName, @Now, 'Setup'
    FROM   ACE.PlayBooks_Library_Questions_Workflows w
    JOIN   ACE.PlayBooks_Library_Questions q ON q.PlayBooks_Library_QuestionsID = w.PlayBooks_Library_QuestionsID AND q.Playbooks_LibraryID = @Old
    JOIN   ACE.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = q.pbqQNumber
    CROSS APPLY (VALUES ('R', w.pbqwResponsible), ('A', w.pbqwAccountable), ('C', w.pbqwCommunicated), ('I', w.pbqwInformed)) x (R, RoleName)
    WHERE  NULLIF(TRIM(x.RoleName), '') IS NOT NULL;
    -- and the team it goes to, as Responsible
    INSERT INTO ACE.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, GroupName, Created, CreatedBy)
    SELECT @Active, @Owner, n.Playbooks_QuestionsID, ACE.KW('RACI', 'R'), n.DefaultGroupName, @Now, 'Setup'
    FROM   ACE.Playbooks_Questions n WHERE n.PlaybooksID = @New AND n.DefaultGroupName IS NOT NULL;

    -- evidence the question needs
    INSERT INTO ACE.Playbooks_Question_Reports (StatusID, OrganisationsID, Playbooks_QuestionsID, ReportsID, IsRequired, SortOrder, Created, CreatedBy)
    SELECT @Active, @Owner, n.Playbooks_QuestionsID, rp.ReportsID, e.Required, ROW_NUMBER() OVER (PARTITION BY n.Playbooks_QuestionsID ORDER BY e.EvidenceType), @Now, 'Setup'
    FROM   ACE.Evidence_Requirements e
    JOIN   ACE.Playbooks_Questions n ON n.PlaybooksID = @New AND n.Reference = e.QuestionRef
    JOIN   ACE.Reports rp ON rp.ReportKey = e.EvidenceType
    WHERE  e.PlaybookName = @Name;

    DECLARE @nQ int = (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @New); PRINT CONCAT(@Name, ': ', @nQ, ' questions');
    FETCH NEXT FROM lib INTO @Old, @Name, @Prefix;
END
CLOSE lib; DEALLOCATE lib;
GO

---------------------------------------------------------------------------------------------- 3. library: the Risk Register (areas of risk)
DECLARE @Owner nvarchar(20) = ACE.Library_OwnerID(), @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Now datetime = GETDATE(), @RR nvarchar(20);
INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, KindID, Name, Description, StandardName, StandardVersion, Version, StateID, PublisherOrganisationsID, PublisherName,
                           ValidFrom, Created, CreatedBy)
VALUES (@Active, @Owner, ACE.KW('PlaybookKind', 'Library'), 'Risk Register',
        'An information security risk register following ISO/IEC 27001 6.1.2, 6.1.3 and 8.2 and ISO/IEC 27005. Each area of risk is scored likelihood x impact (1 - 5 each) before and after controls, with its owner, treatment and next review. Add your own risks to the register at any time.',
        'ISO/IEC 27005', '2022', '1.0', ACE.KW('PlaybookState', 'Published'), @Owner, 'AthenaCE', '2026-11-12', @Now, 'Setup');
SELECT @RR = PlaybooksID FROM ACE.Playbooks WHERE ID = SCOPE_IDENTITY();
INSERT INTO ACE.Playbooks_Listing (StatusID, OrganisationsID, PlaybooksID, ListingStatusID, Summary, Listing, Published, PublishedBy, Created, CreatedBy)
VALUES (@Active, @Owner, @RR, ACE.KW('ListingStatus', 'Published'),
        'A living risk register: the common information security risks, scored before and after controls, with owners, treatment and reviews.',
        'Keep your risk register in Athena-CE instead of a spreadsheet.

It starts with the risks most organisations face - phishing, ransomware, suppliers, lost devices, key people, outages, data protection - and you add your own at any time.
- score each one: likelihood x impact, before and after your controls (Low, Medium, High, Critical)
- record its owner, the treatment (reduce, accept, avoid or transfer) and the actions
- review it: every review is kept, so you can see how each risk has moved
- a register grid and a heat map for the board

Free to use. Supports ISO/IEC 27001 clauses 6.1.2, 6.1.3 and 8.2.', @Now, 'Setup', @Now, 'Setup');

DECLARE @S TABLE (Code varchar(10), Name varchar(100), Ord int);
INSERT @S VALUES ('R1', 'Cyber threats', 10), ('R2', 'Third parties', 20), ('R3', 'People', 30), ('R4', 'Technology', 40), ('R5', 'Premises', 50), ('R6', 'Compliance', 60);
INSERT INTO ACE.Playbooks_Sections (StatusID, OrganisationsID, PlaybooksID, SectionKey, Code, Name, SortOrder, Created, CreatedBy)
SELECT @Active, @Owner, @RR, CONCAT('RISKREG:S:', Code), Code, Name, Ord, @Now, 'Setup' FROM @S;

DECLARE @Q TABLE (Ref varchar(10), Sec varchar(10), Ord int, Title varchar(200), Question nvarchar(2000), Guidance nvarchar(2000), Impact varchar(10),
                  Risk nvarchar(1000), Grp varchar(60), Cat varchar(60));
INSERT @Q VALUES
('R1.1', 'R1', 10, 'Phishing and account takeover', 'Staff are tricked by phishing, an attacker takes over an email or cloud account, and uses it for fraud or to reach data.',
 'Think about: fake invoices or bank-change emails, password reuse, MFA coverage, awareness training. Controls: ISO 27001 A.5.17, A.6.3, A.8.5, A.8.7.', 'High',
 'Payment fraud, data stolen from mailboxes, and customers deceived in our name.', 'Security', 'Confidentiality'),
('R1.2', 'R1', 20, 'Ransomware', 'Ransomware gets in through a phishing email or an unpatched system and encrypts our files and servers.',
 'Think about: offline and tested backups, patching, endpoint protection, admin rights. Controls: A.8.7, A.8.8, A.8.13.', 'High',
 'Days without systems, the cost of recovery, and data possibly leaked.', 'Security', 'Availability'),
('R1.3', 'R1', 30, 'Unpatched software', 'A known weakness in software we use is not fixed in time and is used to break in.',
 'Think about: how fast critical updates are installed, unsupported software, remote access. Controls: A.8.8, A.8.19.', 'Medium',
 'Attackers use weaknesses within days of them being published.', 'IT', 'Integrity'),
('R2.1', 'R2', 40, 'Supplier breach', 'A supplier that holds or processes our data (payroll, IT support, cloud services) is breached.',
 'Think about: which suppliers hold personal data, their certifications, contract clauses, reviews. Controls: A.5.19 - A.5.22.', 'High',
 'Our data is exposed through someone else, and we still answer for it.', 'Finance', 'Confidentiality'),
('R2.2', 'R2', 50, 'Loss of a key service', 'A service we depend on (internet, cloud platform, line-of-business system) is unavailable for a long time.',
 'Think about: single providers, service levels, offline workarounds, exit plans. Controls: A.5.23, A.5.30.', 'Medium',
 'Work stops while we wait for someone else to fix it.', 'Operations', 'Availability'),
('R3.1', 'R3', 60, 'Key person dependency', 'Only one person knows how a critical system or process works; if they are away or leave, nobody can run or fix it.',
 'Think about: documentation, shared admin access in a password manager, cover arrangements.', 'Medium',
 'An outage lasts until that person is back.', 'Executive', 'Availability'),
('R3.2', 'R3', 70, 'Insider misuse', 'Someone inside misuses their access, by mistake or on purpose (e.g. takes data when leaving).',
 'Think about: least privilege, leavers process, monitoring, acceptable use. Controls: A.5.15, A.5.18, A.6.5.', 'Medium',
 'Data misused by someone who already has access.', 'HR', 'Confidentiality'),
('R3.3', 'R3', 80, 'Human error with data', 'Personal or confidential data is sent to the wrong person, shared too widely or deleted by mistake.',
 'Think about: email auto-complete, sharing links, training, data loss prevention. Controls: A.5.10, A.5.14.', 'Medium',
 'A data breach that has to be reported, and loss of trust.', 'Security', 'Confidentiality'),
('R4.1', 'R4', 90, 'Lost or stolen device', 'A laptop or phone holding our data is lost or stolen.',
 'Think about: disk encryption, remote wipe, screen locks, mobile device management. Controls: A.8.1, A.7.9.', 'Medium',
 'Data on the device is exposed if it is not encrypted.', 'IT', 'Confidentiality'),
('R4.2', 'R4', 100, 'Cloud misconfiguration', 'A cloud service or file share is set up so that data is open to the internet or to the wrong people.',
 'Think about: public sharing links, storage permissions, admin roles, configuration reviews. Controls: A.5.23, A.8.9.', 'Medium',
 'Data open to anyone who finds the link.', 'IT', 'Confidentiality'),
('R5.1', 'R5', 110, 'Fire, flood or power loss', 'Our office or server room is damaged or unusable because of fire, flood or a long power cut.',
 'Think about: where the servers are, off-site backups, working from home, the business continuity plan. Controls: A.7.5, A.5.30.', 'Medium',
 'No office and no systems until they are replaced.', 'Operations', 'Availability'),
('R6.1', 'R6', 120, 'Data protection non-compliance', 'We do not meet UK GDPR duties (lawful basis, records, retention, breach reporting, subject requests).',
 'Think about: the record of processing, privacy notices, 72-hour breach reporting, retention. Controls: A.5.31, A.5.34.', 'High',
 'Fines, complaints and reputational damage.', 'Legal & Privacy', 'Compliance');

INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, Playbooks_SectionsID, SortOrder, QuestionKey, Reference, Title, Question, QuestionPlain,
                                     Guidance, AnswerTypeID, CommentRequired, ImpactID, RiskStatement, DefaultGroupName, Created, CreatedBy)
SELECT @Active, @Owner, @RR, s.Playbooks_SectionsID, q.Ord, CONCAT('RISKREG:', q.Ref), q.Ref, q.Title, q.Question, q.Question, q.Guidance,
       ACE.KW('AnswerType', 'Risk'), 0, ACE.KW('Impact', q.Impact), q.Risk, q.Grp, @Now, 'Setup'
FROM   @Q q JOIN ACE.Playbooks_Sections s ON s.PlaybooksID = @RR AND s.Code = q.Sec;

-- the answers of every risk: the rating (from the score) and the 1 - 5 scales
INSERT INTO ACE.Playbooks_Answer_Options (StatusID, OrganisationsID, Playbooks_QuestionsID, OptionKey, DimensionID, SortOrder, AnswerText, AnswerValue, Score, RiskLevelID,
                                          RequiresComment, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, CONCAT(n.QuestionKey, ':', x.K), ACE.KW('AnswerDimension', x.Dim), x.Ord, x.Txt, x.Val, x.Score, ACE.KW('RiskLevel', x.Lvl),
       x.Cmt, @Now, 'Setup'
FROM   ACE.Playbooks_Questions n
CROSS APPLY (VALUES ('RL', NULL, 1, 'Low', 'Low', 100, 'Low', 0), ('RM', NULL, 2, 'Medium', 'Medium', 60, 'Medium', 0), ('RH', NULL, 3, 'High', 'High', 30, 'High', 1),
                    ('RC', NULL, 4, 'Critical', 'Critical', 0, 'Critical', 1),
                    ('L1', 'Likelihood', 1, '1 - Rare', '1', NULL, NULL, 0), ('L2', 'Likelihood', 2, '2 - Unlikely', '2', NULL, NULL, 0), ('L3', 'Likelihood', 3, '3 - Possible', '3', NULL, NULL, 0),
                    ('L4', 'Likelihood', 4, '4 - Likely', '4', NULL, NULL, 0), ('L5', 'Likelihood', 5, '5 - Almost certain', '5', NULL, NULL, 0),
                    ('I1', 'Impact', 1, '1 - Negligible', '1', NULL, NULL, 0), ('I2', 'Impact', 2, '2 - Minor', '2', NULL, NULL, 0), ('I3', 'Impact', 3, '3 - Moderate', '3', NULL, NULL, 0),
                    ('I4', 'Impact', 4, '4 - Major', '4', NULL, NULL, 0), ('I5', 'Impact', 5, '5 - Severe', '5', NULL, NULL, 0)) x (K, Dim, Ord, Txt, Val, Score, Lvl, Cmt)
WHERE  n.PlaybooksID = @RR;
INSERT INTO ACE.Playbooks_Question_Categories (StatusID, OrganisationsID, Playbooks_QuestionsID, CategoryName, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, q.Cat, @Now, 'Setup' FROM @Q q JOIN ACE.Playbooks_Questions n ON n.PlaybooksID = @RR AND n.Reference = q.Ref;
INSERT INTO ACE.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, GroupName, RoleName, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, ACE.KW('RACI', x.R), x.G, x.Role, @Now, 'Setup'
FROM   ACE.Playbooks_Questions n
CROSS APPLY (VALUES ('R', n.DefaultGroupName, NULL), ('A', NULL, 'Managing Director'), ('C', 'Security', NULL), ('I', 'Executive', NULL)) x (R, G, Role)
WHERE  n.PlaybooksID = @RR;
INSERT INTO ACE.Playbooks_Question_Reports (StatusID, OrganisationsID, Playbooks_QuestionsID, ReportsID, IsRequired, Purpose, SortOrder, Created, CreatedBy)
SELECT @Active, @Owner, n.Playbooks_QuestionsID, r.ReportsID, 0, 'Supports the risk assessment', 1, @Now, 'Setup'
FROM   ACE.Playbooks_Questions n JOIN ACE.Reports r ON r.ReportKey = CASE n.Reference WHEN 'R1.2' THEN 'BackupTestReport' WHEN 'R1.3' THEN 'VulnerabilityScan'
                                                                                   WHEN 'R2.1' THEN 'SupplierRegister' WHEN 'R5.1' THEN 'BCPlan' END
WHERE  n.PlaybooksID = @RR;
DECLARE @nA int = (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @RR); PRINT CONCAT('Risk Register: ', @nA, ' areas of risk');
GO

---------------------------------------------------------------------------------------------- 4. downloads into the demo organisations' collections
DECLARE @org varchar(20), @lib nvarchar(20), @title varchar(200);
DECLARE @L TABLE (PlaybooksID nvarchar(20), Title varchar(200));
INSERT @L SELECT PlaybooksID, CASE WHEN Name LIKE 'ISO%' THEN 'ISO 27001 - charity therapy services' WHEN Name LIKE 'Cyber%' THEN 'Cyber Essentials - charity therapy services' END
FROM   ACE.Playbooks WHERE KindID = ACE.KW('PlaybookKind', 'Library');
DECLARE @Out TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                    c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max),
                    c17 nvarchar(max), c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max),
                    c25 nvarchar(max), c26 nvarchar(max), c27 nvarchar(max), c28 nvarchar(max), c29 nvarchar(max), c30 nvarchar(max), c31 nvarchar(max), c32 nvarchar(max),
                    c33 nvarchar(max), c34 nvarchar(max), c35 nvarchar(max), c36 nvarchar(max), c37 nvarchar(max));
DECLARE d CURSOR LOCAL FAST_FORWARD FOR
    SELECT o.Code, l.PlaybooksID, CASE WHEN o.Code = 'ACEFIRM' THEN REPLACE(l.Title, 'charity therapy services', 'The Firm') ELSE l.Title END
    FROM   (VALUES ('ACEDEMO'), ('ACETFDE'), ('ACEFIRM')) o (Code) CROSS JOIN @L l;
OPEN d; FETCH NEXT FROM d INTO @org, @lib, @title;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC ACE.Playbook_Manage 'DOWNLOAD', @lib, @inTitle = @title, @inOrg = @org, @inBy = 'Setup';
    FETCH NEXT FROM d INTO @org, @lib, @title;
END
CLOSE d; DEALLOCATE d;

-- the Statement of Applicability reasons the organisations gave in version 1
UPDATE n SET InclusionBasis = q.pbqInclusionBasis, InclusionJustification = q.pbqInclusionJustification, ModifiedBy = 'Setup', Modified = GETDATE()
FROM   ACE.Playbooks_Questions n
JOIN   ACE.Playbooks p ON p.PlaybooksID = n.PlaybooksID AND p.KindID = ACE.KW('PlaybookKind', 'Collection') AND p.Name LIKE 'ISO%'
JOIN   ACE.Playbooks_Collection c ON c.OrganisationsID = p.OrganisationsID
JOIN   ACE.Playbooks_Library l ON l.Playbooks_LibraryID = c.Playbooks_LibraryID AND l.pbName = p.Name
JOIN   ACE.PlayBooks_Collection_Questions q ON q.Playbooks_CollectionID = c.Playbooks_CollectionID AND q.pbqQNumber = n.Reference
WHERE  q.pbqInclusionBasis IS NOT NULL;

-- ACE-DemoClient leaves one area out of its register (only its Org Admins see it in the workbook)
UPDATE n SET IsIncluded = 0, ExclusionReason = 'All our services run on premises; no cloud storage is used.', Modified = GETDATE(), ModifiedBy = 'Setup'
FROM   ACE.Playbooks_Questions n JOIN ACE.Playbooks p ON p.PlaybooksID = n.PlaybooksID
WHERE  p.OrganisationsID = ACE.GETOrganisationID('GETID', 'ACEDEMO') AND p.KindID = ACE.KW('PlaybookKind', 'Collection') AND p.Name = 'Risk Register' AND n.Reference = 'R4.2';
SELECT Organisation, DisplayName, Questions, Included FROM ACE.Playbooks_View WHERE Kind = 'Collection' ORDER BY Organisation, DisplayName;
GO

---------------------------------------------------------------------------------------------- 5. workbooks with the version 1 answers
DECLARE @org varchar(20), @src varchar(20), @wbname varchar(200), @pbname varchar(200), @pb nvarchar(20), @old nvarchar(20), @new nvarchar(20), @start datetime, @due datetime;
DECLARE @X TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max),
                  c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max), c17 nvarchar(max),
                  c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max), c25 nvarchar(max),
                  c26 nvarchar(max), c27 nvarchar(max), c28 nvarchar(max), c29 nvarchar(max), c30 nvarchar(max), c31 nvarchar(max), c32 nvarchar(max), c33 nvarchar(max),
                  c34 nvarchar(max), c35 nvarchar(max), c36 nvarchar(max), c37 nvarchar(max), c38 nvarchar(max), c39 nvarchar(max), c40 nvarchar(max));
DECLARE w CURSOR LOCAL FAST_FORWARD FOR
    SELECT o.Code, o.Src, v.WorkBookName, v.pbName
    FROM   (VALUES ('ACEDEMO', 'ACEDEMO'), ('ACETFDE', 'ACETFDE'), ('ACEFIRM', 'ACEDEMO')) o (Code, Src)
    CROSS JOIN (VALUES ('ISO 27001 Readiness Assessment', 'ISO/IEC 27001:2022 Information Security'), ('ISO 27001 Assessment 2027 Q1', 'ISO/IEC 27001:2022 Information Security'),
                       ('Cyber Essentials Readiness 2026', 'Cyber Essentials Readiness Check')) v (WorkBookName, pbName)
    WHERE  o.Code <> 'ACEFIRM' OR v.pbName LIKE 'Cyber%';
OPEN w; FETCH NEXT FROM w INTO @org, @src, @wbname, @pbname;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @pb = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = ACE.GETOrganisationID('GETID', @org) AND KindID = ACE.KW('PlaybookKind', 'Collection') AND Name = @pbname;
    SELECT @old = WorkbooksID, @start = AssignedDate, @due = DueDate FROM ACE.Workbooks
    WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', @src) AND WorkBookName = @wbname AND PlaybooksID IS NULL;
    -- (the version 1 primary key is organisation + collection + name, so the new workbook takes a version 2 name until the switch-over)
    EXEC ACE.Workbook_Create @pb, @wbname, @inStartDate = @start, @inDueDate = @due, @inBy = 'Setup';
    SELECT @new = WorkbooksID FROM ACE.Workbooks WHERE OrganisationsID = ACE.GETOrganisationID('GETID', @org) AND WorkBookName = @wbname AND PlaybooksID = @pb;

    -- the answers, as given in version 1
    UPDATE wq SET Workbooks_Answer_OptionsID = ao.Workbooks_Answer_OptionsID, AnswerText = ao.AnswerText, Score = ao.Score,
           NumberValue = a.AnswerNumber, ResultID = ACE.KW('ResultType', a.AnswerResult), Comment = a.AnswerComment,
           ResponseStatusID = ACE.KW('ResponseStatus', 'Answered'), AnsweredBy = a.AnsweredBy, AnsweredDate = a.AnsweredDate, Modified = GETDATE(), ModifiedBy = 'Setup'
    FROM   ACE.Workbooks_Questions wq
    JOIN   ACE.Workbooks_Assignments a ON a.WorkbooksID = @old AND a.pbqQReference = wq.Reference AND a.AnsweredDate IS NOT NULL
    JOIN   ACE.PlayBooks_Collection_Questions_Responses r ON r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
    JOIN   ACE.Workbooks_Answer_Options ao ON ao.Workbooks_QuestionsID = wq.Workbooks_QuestionsID AND ao.AnswerText = r.pbqrResponse AND ao.DimensionID IS NULL
    WHERE  wq.WorkbooksID = @new;
    INSERT INTO ACE.Workbooks_Evidence (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, ReportsID, FileName, StorageURI, UploadedBy, UploadedDate,
                                        ValidationStatusID, Created, CreatedBy)
    SELECT wq.StatusID, wq.OrganisationsID, @new, wq.Workbooks_QuestionsID,
           (SELECT TOP 1 qr.ReportsID FROM ACE.Playbooks_Question_Reports qr WHERE qr.Playbooks_QuestionsID = wq.Playbooks_QuestionsID ORDER BY qr.SortOrder),
           a.AnswerFileName, a.AnswerFilePath, a.AnsweredBy, a.AnsweredDate, ACE.KW('ValidationStatus', 'Pending'), GETDATE(), 'Setup'
    FROM   ACE.Workbooks_Questions wq JOIN ACE.Workbooks_Assignments a ON a.WorkbooksID = @old AND a.pbqQReference = wq.Reference
    WHERE  wq.WorkbooksID = @new AND a.AnswerFileName IS NOT NULL;
    -- the controls this workbook left out (version 1: excluded at creation)
    UPDATE wq SET IsApplicable = 0, NotApplicableReason = ow.ExclusionReason, ResponseStatusID = ACE.KW('ResponseStatus', 'Not applicable'),
           Workbooks_Answer_OptionsID = NULL, AnswerText = NULL, Score = NULL, AnsweredBy = NULL, AnsweredDate = NULL, Modified = GETDATE(), ModifiedBy = 'Setup'
    FROM   ACE.Workbooks_Questions wq JOIN ACE.Workbooks ow ON ow.WorkbooksID = @old
    WHERE  wq.WorkbooksID = @new AND ow.ExcludeFilter IS NOT NULL
    AND    wq.Reference IN (SELECT TRIM(value) FROM STRING_SPLIT(ow.ExcludeFilter, ','));
    EXEC ACE.Workbook_Recount @new;
    FETCH NEXT FROM w INTO @org, @src, @wbname, @pbname;
END
CLOSE w; DEALLOCATE w;
SELECT o.oName, w.WorkBookName, w.TotalQuestions, w.CompletedQuestions FROM ACE.Workbooks w JOIN ACE.Organisations o ON o.OrganisationsID = w.OrganisationsID
WHERE  w.PlaybooksID IS NOT NULL ORDER BY 1, 2;
GO

---------------------------------------------------------------------------------------------- 6. live risk registers
DECLARE @org varchar(20), @pb nvarchar(20), @wb nvarchar(20), @q nvarchar(20), @ref varchar(10), @vals nvarchar(max), @cmt nvarchar(4000), @rev datetime, @next date, @note nvarchar(2000);
DECLARE @X TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max),
                  c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max), c17 nvarchar(max),
                  c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max), c25 nvarchar(max),
                  c26 nvarchar(max), c27 nvarchar(max), c28 nvarchar(max), c29 nvarchar(max), c30 nvarchar(max), c31 nvarchar(max), c32 nvarchar(max), c33 nvarchar(max),
                  c34 nvarchar(max), c35 nvarchar(max), c36 nvarchar(max), c37 nvarchar(max), c38 nvarchar(max), c39 nvarchar(max), c40 nvarchar(max), c41 nvarchar(max),
                  c42 nvarchar(max), c43 nvarchar(max), c44 nvarchar(max), c45 nvarchar(max), c46 nvarchar(max), c47 nvarchar(max), c48 nvarchar(max), c49 nvarchar(max),
                  c50 nvarchar(max), c51 nvarchar(max), c52 nvarchar(max), c53 nvarchar(max), c54 nvarchar(max), c55 nvarchar(max), c56 nvarchar(max), c57 nvarchar(max),
                  c58 nvarchar(max), c59 nvarchar(max), c60 nvarchar(max), c61 nvarchar(max), c62 nvarchar(max), c63 nvarchar(max), c64 nvarchar(max), c65 nvarchar(max));
DECLARE @R TABLE (Org varchar(20), Ref varchar(10), Vals nvarchar(max), Cmt nvarchar(4000));
INSERT @R VALUES
('ACEDEMO', 'R1.1', N'{"InherentLikelihood":4,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":4,"Owner":"Sam Patel","Treatment":"Reduce"}',
 'In progress: MFA for every user by 30 Nov (Sam Patel); phishing simulation each quarter (HR). 12 Oct: a fake bank-change email was reported before payment.'),
('ACEDEMO', 'R1.2', N'{"InherentLikelihood":3,"InherentImpact":5,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Sam Patel","Treatment":"Reduce"}',
 'Daily offline backups, restore tested monthly (3 hours). Accepted by Sam Patel.'),
('ACEDEMO', 'R1.3', N'{"InherentLikelihood":3,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Sam Patel","Treatment":"Reduce"}',
 'Critical updates within 14 days via the managed patching service.'),
('ACEDEMO', 'R2.1', N'{"InherentLikelihood":2,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Priya Shah","Treatment":"Transfer"}',
 'PayCloud holds ISO 27001; breach notification in the contract; cyber insurance covers notification costs. Annual supplier review from Jan 2027.'),
('ACEDEMO', 'R3.1', N'{"InherentLikelihood":3,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Alex Morgan","Treatment":"Reduce"}',
 'Top 10 admin tasks being documented; managed IT support as cover (by Feb 2027). Trend increasing: Sam is on leave from January.'),
('ACEDEMO', 'R4.1', N'{"InherentLikelihood":4,"InherentImpact":3,"Owner":"Tom Briggs","Treatment":"Reduce"}',
 'Not started: BitLocker and remote wipe for all laptops (Sam Patel, by 15 Dec). Two laptops lost in the last year.'),
('ACEDEMO', 'R5.1', N'{"InherentLikelihood":1,"InherentImpact":4,"ResidualLikelihood":1,"ResidualImpact":2,"Owner":"Tom Briggs","Treatment":"Accept"}',
 'Servers on raised racks, water sensor alarm, backups off site. Within appetite.'),
('ACEDEMO', 'R6.1', N'{"InherentLikelihood":3,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":4,"Owner":"Alex Morgan","Treatment":"Reduce"}',
 'Record of processing up to date; retention schedule agreed. Subject access requests handled within the month.'),
('ACETFDE', 'R1.1', N'{"InherentLikelihood":4,"InherentImpact":4,"ResidualLikelihood":3,"ResidualImpact":4,"Owner":"IT Manager","Treatment":"Reduce"}', 'MFA on email being rolled out.'),
('ACETFDE', 'R1.2', N'{"InherentLikelihood":3,"InherentImpact":5,"ResidualLikelihood":2,"ResidualImpact":4,"Owner":"IT Manager","Treatment":"Reduce"}', 'Cloud backups; restore not yet tested.'),
('ACETFDE', 'R3.3', N'{"InherentLikelihood":3,"InherentImpact":3,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Office Manager","Treatment":"Reduce"}', 'Training planned for Q1.'),
('ACEFIRM', 'R1.1', N'{"InherentLikelihood":4,"InherentImpact":4,"Owner":"Managing Director","Treatment":"Reduce"}', 'To be assessed with our IT supplier.'),
('ACEFIRM', 'R2.1', N'{"InherentLikelihood":3,"InherentImpact":4,"ResidualLikelihood":2,"ResidualImpact":4,"Owner":"Finance Manager","Treatment":"Transfer"}', 'Covered by our cyber insurance.');

DECLARE o CURSOR LOCAL FAST_FORWARD FOR SELECT Code FROM (VALUES ('ACEDEMO'), ('ACETFDE'), ('ACEFIRM')) x (Code);
OPEN o; FETCH NEXT FROM o INTO @org;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @pb = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = ACE.GETOrganisationID('GETID', @org) AND KindID = ACE.KW('PlaybookKind', 'Collection') AND Name = 'Risk Register';
    EXEC ACE.Workbook_Create @pb, 'Risk Register', @inStartDate = '2026-06-02', @inDueDate = '2027-02-02', @inIsLive = 1,
                   @inDescription = 'Our information security risk register, reviewed every quarter.', @inBy = 'Setup';
    SELECT @wb = WorkbooksID FROM ACE.Workbooks WHERE OrganisationsID = ACE.GETOrganisationID('GETID', @org) AND WorkBookName = 'Risk Register' AND PlaybooksID = @pb;
    DECLARE r CURSOR LOCAL FAST_FORWARD FOR SELECT Ref, Vals, Cmt FROM @R WHERE Org = @org;
    OPEN r; FETCH NEXT FROM r INTO @ref, @vals, @cmt;
    WHILE @@FETCH_STATUS = 0 BEGIN
        SELECT @q = Workbooks_QuestionsID FROM ACE.Workbooks_Questions WHERE WorkbooksID = @wb AND Reference = @ref;
        EXEC ACE.Workbook_Answer 'ANSWER', @q, @inValuesJson = @vals, @inComment = @cmt, @inBy = 'Setup';
        FETCH NEXT FROM r INTO @ref, @vals, @cmt;
    END
    CLOSE r; DEALLOCATE r;
    FETCH NEXT FROM o INTO @org;
END
CLOSE o; DEALLOCATE o;

-- ACE-DemoClient: a risk of its own, and earlier reviews
SELECT @wb = WorkbooksID FROM ACE.Workbooks WHERE OrganisationsID = ACE.GETOrganisationID('GETID', 'ACEDEMO') AND WorkBookName = 'Risk Register' AND PlaybooksID IS NOT NULL;
EXEC ACE.Workbook_Question 'ADD', @inWorkbookID = @wb, @inBy = 'Setup',
     @inJson = N'{"Question":"Our booking website is defaced or taken offline, and clients cannot book therapy sessions.","Title":"Booking website outage","Reference":"L1","AnswerType":"Risk","SectionName":"Our own risks","Impact":"Medium","RiskStatement":"Clients cannot book, and see a damaged site.","Group":"IT"}';
SELECT @q = Workbooks_QuestionsID FROM ACE.Workbooks_Questions WHERE WorkbooksID = @wb AND Reference = 'L1';
EXEC ACE.Workbook_Answer 'ANSWER', @q, @inValuesJson = N'{"InherentLikelihood":3,"InherentImpact":3,"ResidualLikelihood":2,"ResidualImpact":3,"Owner":"Tom Briggs","Treatment":"Reduce"}',
     @inComment = 'Hosting provider has daily backups and DDoS protection; admin login moved behind MFA.', @inBy = 'Setup';

DECLARE @V TABLE (Ref varchar(10), Rev datetime, NextR date, Note nvarchar(2000));
INSERT @V VALUES ('R1.1', '2026-06-02 10:00', '2026-09-02', 'Logged after the June phishing test: 1 in 4 staff clicked.'),
                 ('R1.1', '2026-09-02 10:00', '2026-12-02', 'MFA on admin accounts done; all-user MFA planned for November.'),
                 ('R1.2', '2026-06-02 10:00', '2026-08-04', 'Backups not yet tested.'),
                 ('R1.2', '2026-08-04 10:00', '2026-11-04', 'Restore test passed in 3 hours. Accepted by Sam Patel.'),
                 ('R5.1', '2026-06-02 10:00', '2027-06-02', 'Within appetite; review yearly.');
DECLARE v CURSOR LOCAL FAST_FORWARD FOR SELECT Ref, Rev, NextR, Note FROM @V ORDER BY Rev;
OPEN v; FETCH NEXT FROM v INTO @ref, @rev, @next, @note;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @q = Workbooks_QuestionsID FROM ACE.Workbooks_Questions WHERE WorkbooksID = @wb AND Reference = @ref;
    EXEC ACE.Workbook_Review @wb, @q, @inNote = @note, @inNextReview = @next, @inReviewDate = @rev, @inBy = 'Setup';
    FETCH NEXT FROM v INTO @ref, @rev, @next, @note;
END
CLOSE v; DEALLOCATE v;
SELECT o.oName, Reference, Title, AnswerText, NumberValue, IsApplicable, AdminOnly
FROM   ACE.Workbooks_Questions_View q JOIN ACE.Organisations o ON o.OrganisationsID = q.OrganisationsID
WHERE  q.WorkBookName = 'Risk Register' AND (q.IsAnswered = 1 OR q.AdminOnly = 1) ORDER BY o.oName, q.SortOrder;
GO
