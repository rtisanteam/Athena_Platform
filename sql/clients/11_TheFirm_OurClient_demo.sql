/*  Demo data for The Firm Ltd: TF-DemoClient (company code TFDE), a fictional client organisation managed by The Firm.

      - TF-DemoClient (Customer), parent The Firm Ltd, with the default ISO groups
      - a 7-person fictional team named after their roles (Tony Org-Admin, Rishi IT-Manager ...; addresses on the reserved .example domain), with job titles and RACI roles;
        every group has one Accountable and one Responsible; the Managing Director is OrgAdmin
      - its own copy of the ISO 27001 library playbook (sqlcmd variable pbVersion) and a full workbook
      - 16 sample answers across the sections, so progress and compliance scores have something to show
      - invited logins (standard user IDs, no passwords) for the team
      - the collection titled with TF-DemoClient's own description, and a tailored workbook scheduled for 2027 Q1
        (1 Jan - 31 Mar 2027); the software-development controls a charity therapy provider does not need are
        answered Not applicable with the reason, so every control is in the Statement of Applicability
      - inclusion justifications for controls with a clear legal or risk basis (special category health data,
        safeguarding), so the Statement of Applicability shows why they are included
      - evidence for A.5.17 in the readiness workbook: the password policy and a directory user export (fictional accounts,
        dates relative to today) processed in the background into a password-age risk summary
    Needs clients\10_TheFirm_Ltd.sql first.  Run:  sqlcmd ... -v pbVersion=1.0 -i 11_TheFirm_OurClient_demo.sql
    Safe to re-run: skips anything that already exists (sample answers are only added to unanswered questions).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @pbName  varchar(60) = 'ISO/IEC 27001:2022 Information Security',
        @Version varchar(10) = '$(pbVersion)',
        @LibID   varchar(20),
        @OrgID   varchar(20),
        @ColID   varchar(20),
        @WbID    varchar(20);

DECLARE @O  TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                   c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max), c17 nvarchar(max));  -- Organisations_View
DECLARE @U  TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                   c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));                                   -- Users_View
DECLARE @G  TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max),
                   c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max));                                    -- Groups_Members_View
DECLARE @C8 TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max));  -- CopyL2C / CopyC2W
DECLARE @A  TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max));                                                       -- Workbooks_Answer_Manage

IF ACE.GETOrganisationID('GETID', '/The Firm Ltd') IS NULL BEGIN RAISERROR('The Firm Ltd not found - run clients\10_TheFirm_Ltd.sql first.', 16, 1); RETURN; END

---------------------------------------------------------------------------------------------- release 6.11.2.001: OurClient -> TF-DemoClient, people named after their role
-- Renames in place, so answers, group roles, logins (and their passwords) and evidence stay with the same people.
DECLARE @People TABLE (OldEmail varchar(60), OldLogin nvarchar(60), First varchar(30), Last varchar(30), NewEmail varchar(60), NewLogin nvarchar(60));
INSERT @People VALUES
    ('alex.morgan@ourclient.example',  'amorgan',  'Tony',  'Org-Admin',          'tony.org-admin@tf-democlient.example',          'torgadmin'),
    ('jo.bennett@ourclient.example',   'jbennett', 'Grace', 'Ops-Director',       'grace.ops-director@tf-democlient.example',      'gopsdirector'),
    ('sam.patel@ourclient.example',    'spatel',   'Rishi', 'IT-Manager',         'rishi.it-manager@tf-democlient.example',        'ritmanager'),
    ('chris.taylor@ourclient.example', 'ctaylor',  'Liam',  'IT-Support',         'liam.it-support@tf-democlient.example',         'litsupport'),
    ('pat.quinn@ourclient.example',    'pquinn',   'Mei',   'Compliance-Officer', 'mei.compliance-officer@tf-democlient.example',  'mcomplianceofficer'),
    ('kim.foster@ourclient.example',   'kfoster',  'Amara', 'Office-Manager',     'amara.office-manager@tf-democlient.example',    'aofficemanager'),
    ('lee.harper@ourclient.example',   'lharper',  'Kwame', 'Finance-Manager',    'kwame.finance-manager@tf-democlient.example',   'kfinancemanager');

IF EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'OurClient') AND NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'TF-DemoClient') BEGIN
    DECLARE @Old nvarchar(20) = ACE.GETOrganisationID('GETID', '/OurClient');
    BEGIN TRAN;
        UPDATE ACE.Organisations SET oName = 'TF-DemoClient', oLoginCode = 'ACETFDE', oNotes = 'Demo client for The Firm Ltd.',
                                     Modified = GETDATE(), ModifiedBy = 'Demo'
        WHERE  OrganisationsID = @Old;
        UPDATE u SET uFirstName = p.First, uLastName = p.Last, uFullName = CONCAT_WS(' ', p.First, u.uMiddleName, p.Last),
                     uEmailAddress = p.NewEmail, uLoginAccount = p.NewLogin, Modified = GETDATE(), ModifiedBy = 'Demo'
        FROM   ACE.Users u JOIN @People p ON p.OldEmail = u.uEmailAddress WHERE u.OrganisationsID = @Old;
        UPDATE l SET LoginAccount = p.NewLogin, Modified = GETDATE(), ModifiedBy = 'Demo'
        FROM   ACE.Logins l JOIN @People p ON p.OldLogin = l.LoginAccount WHERE l.OrganisationsID = @Old;
        UPDATE a SET AnsweredBy = COALESCE((SELECT NewEmail FROM @People WHERE OldEmail = a.AnsweredBy), (SELECT NewLogin FROM @People WHERE OldLogin = a.AnsweredBy), a.AnsweredBy),
                     AnswerComment = REPLACE(a.AnswerComment, 'OurClient', 'TF-DemoClient'),
                     AnswerFileName = REPLACE(a.AnswerFileName, 'OurClient', 'TF-DemoClient'),
                     AnswerFilePath = REPLACE(a.AnswerFilePath, 'OurClient', 'TF-DemoClient')
        FROM   ACE.Workbooks_Assignments a WHERE a.OrganisationsID = @Old;
        UPDATE ACE.Workbooks SET ExclusionReason = REPLACE(ExclusionReason, 'OurClient', 'TF-DemoClient') WHERE OrganisationsID = @Old;
        -- evidence: who submitted it, file names, and the account names inside the demo directory export
        UPDATE e SET SubmittedBy = COALESCE((SELECT NewLogin FROM @People WHERE OldLogin = e.SubmittedBy), e.SubmittedBy),
                     FileName = REPLACE(REPLACE(e.FileName, 'OurClient', 'TF-DemoClient'), 'ourclient', 'tf-democlient'),
                     StoragePath = REPLACE(REPLACE(REPLACE(e.StoragePath, '/OURC/', '/TFDE/'), 'OurClient', 'TF-DemoClient'), 'ourclient', 'tf-democlient'),
                     Content = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(e.Content,
                               '"adm.spatel"', '"adm.ritmanager"'), '"adm.ctaylor"', '"adm.litsupport"'), '"amorgan"', '"torgadmin"'),
                               '"jbennett"', '"gopsdirector"'), '"spatel"', '"ritmanager"'), '"ctaylor"', '"litsupport"'),
                               '"pquinn"', '"mcomplianceofficer"'), '"kfoster"', '"aofficemanager"'), '"lharper"', '"kfinancemanager"')
        FROM   ACE.Evidence_Uploads e WHERE e.OrganisationsID = @Old;
        UPDATE f SET Detail = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(f.Detail,
                               'adm.spatel', 'adm.ritmanager'), 'adm.ctaylor', 'adm.litsupport'), 'amorgan', 'torgadmin'),
                               'jbennett', 'gopsdirector'), 'spatel', 'ritmanager'), 'ctaylor', 'litsupport'),
                               'pquinn', 'mcomplianceofficer'), 'kfoster', 'aofficemanager'), 'lharper', 'kfinancemanager')
        FROM   ACE.Evidence_Findings f WHERE f.OrganisationsID = @Old;
    COMMIT;
    PRINT 'Renamed OurClient to TF-DemoClient (company code TFDE) and its people to role names.';
END
-- full names follow the renamed first / last names (catches up the first run of the rename above)
UPDATE ACE.Users SET uFullName = CONCAT_WS(' ', uFirstName, uMiddleName, uLastName)
WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/TF-DemoClient') AND ISNULL(uFullName, '') <> CONCAT_WS(' ', uFirstName, uMiddleName, uLastName);

---------------------------------------------------------------------------------------------- organisation
IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = 'TF-DemoClient') BEGIN
    INSERT @O EXEC ACE.Organisations_Manage 'ADD', @inName = 'TF-DemoClient', @inType = 'Customer', @inParent = '/The Firm Ltd',
                   @inNotes = 'Demo client for The Firm Ltd.', @inBy = 'Demo';
    PRINT 'Created TF-DemoClient under The Firm Ltd.';
END
SET @OrgID = ACE.GETOrganisationID('GETID', '/TF-DemoClient');

---------------------------------------------------------------------------------------------- team
DECLARE @Team TABLE (Seq int IDENTITY, FirstName varchar(30), LastName varchar(30), Email varchar(60), JobTitle varchar(100), AppRole varchar(20), Roles varchar(400));
INSERT INTO @Team (FirstName, LastName, Email, JobTitle, AppRole, Roles) VALUES
    ('Tony',  'Org-Admin', 'tony.org-admin@tf-democlient.example',  'Managing Director',      'OrgAdmin', 'Executive:A; Finance:A; HR:A; Legal & Privacy:A; Procurement:A; Operations:A; Internal Audit:A; Security:I'),
    ('Grace', 'Ops-Director', 'grace.ops-director@tf-democlient.example',  'Operations Director',    'User',     'Executive:R; Operations:R; Procurement:R; Facilities:A'),
    ('Rishi', 'IT-Manager', 'rishi.it-manager@tf-democlient.example',  'IT Manager',             'User',     'Security:A; Security Operations:A; IT:A; Development:A'),
    ('Liam',  'IT-Support', 'liam.it-support@tf-democlient.example', 'IT Support Engineer',    'User',     'IT:R; Security Operations:R; Development:R'),
    ('Mei',   'Compliance-Officer', 'mei.compliance-officer@tf-democlient.example',  'Compliance Officer',     'User',     'Security:R; Internal Audit:R; Legal & Privacy:C'),
    ('Amara', 'Office-Manager', 'amara.office-manager@tf-democlient.example',  'Office Manager',         'User',     'HR:R; Facilities:R; Legal & Privacy:R'),
    ('Kwame', 'Finance-Manager', 'kwame.finance-manager@tf-democlient.example',  'Finance Manager',        'User',     'Finance:R; Executive:I');

DECLARE @i int = 1, @max int = (SELECT MAX(Seq) FROM @Team),
        @First varchar(30), @Last varchar(30), @Email varchar(60), @Title varchar(100), @AppRole varchar(20), @Roles varchar(400),
        @Group varchar(60), @RACI char(1), @UsersAdded int = 0, @RolesAdded int = 0;

WHILE @i <= @max BEGIN
    SELECT @First = FirstName, @Last = LastName, @Email = Email, @Title = JobTitle, @AppRole = AppRole, @Roles = Roles FROM @Team WHERE Seq = @i;
    IF NOT EXISTS (SELECT 1 FROM ACE.Users WHERE OrganisationsID = @OrgID AND uEmailAddress = @Email) BEGIN
        INSERT @U EXEC ACE.Users_Manage 'ADD', '/TF-DemoClient', @inFirstName = @First, @inLastName = @Last, @inEmail = @Email,
                       @inJobTitle = @Title, @inRole = @AppRole, @inBy = 'Demo';
        SET @UsersAdded += 1;
    END
    DECLARE r CURSOR LOCAL FAST_FORWARD FOR
        SELECT trim(LEFT(value, CHARINDEX(':', value) - 1)), trim(SUBSTRING(value, CHARINDEX(':', value) + 1, 1))
        FROM   STRING_SPLIT(@Roles, ';') WHERE trim(value) <> '';
    OPEN r; FETCH NEXT FROM r INTO @Group, @RACI;
    WHILE @@FETCH_STATUS = 0 BEGIN
        IF NOT EXISTS (SELECT 1 FROM ACE.Groups_Members_View WHERE OrganisationsID = @OrgID AND GroupName = @Group AND uEmailAddress = @Email) BEGIN
            INSERT @G EXEC ACE.Groups_Manage 'ADDMEMBER', @inOrg = '/TF-DemoClient', @inGroup = @Group, @inUser = @Email, @inRACI = @RACI, @inBy = 'Demo';
            SET @RolesAdded += 1;
        END
        FETCH NEXT FROM r INTO @Group, @RACI;
    END
    CLOSE r; DEALLOCATE r;
    SET @i += 1;
END
PRINT CONCAT('TF-DemoClient team: ', @UsersAdded, ' users and ', @RolesAdded, ' group roles added.');

---------------------------------------------------------------------------------------------- playbook and workbook
SELECT @LibID = Playbooks_LibraryID FROM ACE.Playbooks_Library
WHERE  OrganisationsID = ACE.GETOrganisationID('GETID', '/AthenaCE') AND pbName = @pbName AND pbVersion = @Version;
IF @LibID IS NULL BEGIN RAISERROR('Library playbook %s v%s not found.', 16, 1, @pbName, @Version); RETURN; END

SELECT @ColID = Playbooks_CollectionID FROM ACE.Playbooks_Collection WHERE OrganisationsID = @OrgID AND pbName = @pbName AND pbVersion = @Version;
IF @ColID IS NULL BEGIN
    INSERT @C8 EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @LibID, '/TF-DemoClient', @inTitle = 'charity therapy services';
    SELECT @ColID = Playbooks_CollectionID FROM ACE.Playbooks_Collection WHERE OrganisationsID = @OrgID AND pbName = @pbName AND pbVersion = @Version;
    PRINT 'Copied ISO 27001 into TF-DemoClient''s collection ' + @ColID + '.';
END

SELECT @WbID = WorkbooksID FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @ColID AND WorkBookName = 'ISO 27001 Readiness Assessment';
IF @WbID IS NULL BEGIN
    DELETE @C8;
    INSERT @C8 EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @ColID, 'ISO 27001 Readiness Assessment';
    SELECT @WbID = c1 FROM @C8;
    PRINT 'Created workbook ' + @WbID + '.';
END

---------------------------------------------------------------------------------------------- sample answers
DECLARE @Ans TABLE (Seq int IDENTITY, Ref varchar(10), Response varchar(400), Comment varchar(4000), ByEmail varchar(60));
INSERT INTO @Ans (Ref, Response, Comment, ByEmail) VALUES
    ('4.1',    'Partially conforms',    'Context discussed at board level but not yet written up.',              'tony.org-admin@tf-democlient.example'),
    ('4.3',    'Fully conforms',        'Scope covers head office, IT systems and client data (ISMS Scope v1).', 'mei.compliance-officer@tf-democlient.example'),
    ('5.1',    'Fully conforms',        'Security is a standing item on the quarterly board agenda.',            'tony.org-admin@tf-democlient.example'),
    ('5.2',    'Partially conforms',    'Policy drafted; awaiting board approval.',                              'mei.compliance-officer@tf-democlient.example'),
    ('6.1.2',  'Does not conform',      NULL,                                                                    'mei.compliance-officer@tf-democlient.example'),
    ('A.5.1',  'Partially implemented', 'Core policies exist; topic-specific policies incomplete.',              'mei.compliance-officer@tf-democlient.example'),
    ('A.5.9',  'Partially implemented', 'Hardware list in a spreadsheet; cloud services not yet listed.',        'liam.it-support@tf-democlient.example'),
    ('A.5.15', 'Fully implemented',     'Role-based access through Microsoft 365 groups.',                       'rishi.it-manager@tf-democlient.example'),
    ('A.6.1',  'Fully implemented',     'Right-to-work and reference checks for every hire.',                    'amara.office-manager@tf-democlient.example'),
    ('A.6.3',  'Partially implemented', 'Annual training in place; no phishing simulations yet.',                'amara.office-manager@tf-democlient.example'),
    ('A.6.7',  'Not applicable',        'All staff are office-based; remote access is not permitted.',           'rishi.it-manager@tf-democlient.example'),
    ('A.7.1',  'Fully implemented',     'Badge-controlled entry to the office floor.',                           'amara.office-manager@tf-democlient.example'),
    ('A.8.5',  'Partially implemented', 'MFA on Microsoft 365; not yet on the VPN.',                             'liam.it-support@tf-democlient.example'),
    ('A.8.7',  'Fully implemented',     'Endpoint protection on all laptops and servers.',                       'liam.it-support@tf-democlient.example'),
    ('A.8.8',  'Partially implemented', 'Monthly patching; no vulnerability scanning yet.',                      'liam.it-support@tf-democlient.example'),
    ('A.8.13', 'Not implemented',       NULL,                                                                    'rishi.it-manager@tf-democlient.example');

DECLARE @Ref varchar(10), @Resp varchar(400), @Cmt varchar(4000), @By varchar(60), @Answered int = 0;
SELECT @i = 1, @max = (SELECT MAX(Seq) FROM @Ans);
WHILE @i <= @max BEGIN
    SELECT @Ref = Ref, @Resp = Response, @Cmt = Comment, @By = ByEmail FROM @Ans WHERE Seq = @i;
    IF EXISTS (SELECT 1 FROM ACE.Workbooks_Assignments WHERE WorkbooksID = @WbID AND pbqQReference = @Ref AND PlayBooks_Collection_Questions_ResponsesID IS NULL) BEGIN
        INSERT @A EXEC ACE.Workbooks_Answer_Manage 'ANSWER', @inWorkbookID = @WbID, @inReference = @Ref, @inResponse = @Resp,
                       @inComment = @Cmt, @inAnsweredBy = @By;
        SET @Answered += 1;
    END
    SET @i += 1;
END
PRINT CONCAT('Sample answers added: ', @Answered, '.');

SELECT Organisation, OrgType, ParentOrganisation, Users, Admins, Groups FROM ACE.Organisations_View WHERE Organisation IN ('The Firm Ltd', 'TF-DemoClient');
SELECT SectionCode, Questions, Answered, ScorePct, AnsweredPct FROM ACE.Workbooks_Section_Score_View WHERE WorkbooksID = @WbID ORDER BY SectionOrder;



---------------------------------------------------------------------------------------------- logins for the team (invited: no passwords)
DECLARE @L TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                  c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max),
                  c17 nvarchar(max), c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max),
                  c25 nvarchar(max));   -- Logins_View
DECLARE @LoginsAdded int = 0;
SELECT @i = 1, @max = (SELECT MAX(Seq) FROM @Team);
WHILE @i <= @max BEGIN
    SELECT @Email = Email FROM @Team WHERE Seq = @i;
    IF NOT EXISTS (SELECT 1 FROM ACE.Logins l JOIN ACE.Users u ON u.UsersID = l.UsersID WHERE u.OrganisationsID = @OrgID AND u.uEmailAddress = @Email) BEGIN
        INSERT @L EXEC ACE.Logins_Manage 'CREATE', @inOrg = '/TF-DemoClient', @inUser = @Email, @inBy = 'Demo';
        SET @LoginsAdded += 1;
    END
    SET @i += 1;
END
PRINT CONCAT('TF-DemoClient logins added: ', @LoginsAdded, ' (invited - passwords to be set through the portal).');

---------------------------------------------------------------------------------------------- the collection's title is TF-DemoClient's own description (shown as "TF-DemoClient (charity therapy services)")
DECLARE @T TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max));
IF EXISTS (SELECT 1 FROM ACE.Playbooks_Collection WHERE Playbooks_CollectionID = @ColID AND ISNULL(pbTitle, '') <> 'charity therapy services')
    INSERT @T EXEC ACE.Playbooks_Library_Catalog_Manage 'SETTITLE', @ColID, @inTitle = 'charity therapy services';

---------------------------------------------------------------------------------------------- tailored workbook for 2027 Q1
IF NOT EXISTS (SELECT 1 FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @ColID AND WorkBookName = 'ISO 27001 Assessment 2027 Q1') BEGIN
    DELETE @C8;
    INSERT @C8 EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @ColID, 'ISO 27001 Assessment 2027 Q1',
         @inStartDate         = '2027-01-01',
         @inDueDate           = '2027-03-31',
         @inExcludeReferences = 'A.8.4, A.8.25, A.8.27, A.8.28, A.8.30, A.8.31, A.8.33',
         @inExclusionReason   = 'TF-DemoClient is a charity providing therapy services. It does not develop software in-house or commission bespoke development, and has no manufacturing. Controls that only apply to writing or commissioning code are excluded. Kept: A.8.26 and A.8.29 (security requirements and acceptance testing when buying systems) and A.8.11 (masking client health data).';
    DECLARE @NewWb varchar(20) = (SELECT c1 FROM @C8);
    PRINT 'Created tailored workbook ' + @NewWb + ' for 2027 Q1.';
END

SELECT c.pbTitle AS CollectionTitle, w.WorkBookName, StartDate = CONVERT(char(10), w.AssignedDate, 23), DueDate = CONVERT(char(10), w.DueDate, 23),
       w.TotalQuestions, w.ExcludeFilter
FROM   ACE.Workbooks w JOIN ACE.Playbooks_Collection c ON c.Playbooks_CollectionID = w.PlayBooks_CollectionID
WHERE  c.OrganisationsID = @OrgID ORDER BY w.AssignedDate;

---------------------------------------------------------------------------------------------- inclusion justifications (only where none is recorded yet)
DECLARE @J TABLE (Seq int IDENTITY, Refs varchar(200), Sections varchar(50), Basis varchar(200), Justification varchar(1000));
INSERT INTO @J (Refs, Sections, Basis, Justification) VALUES
    ('A.5.31', NULL, 'Legal or regulatory, Contractual', 'UK GDPR and the Data Protection Act 2018, plus data-protection terms in funder and commissioning contracts.'),
    ('A.5.33', NULL, 'Legal or regulatory',              'Therapy and safeguarding records must be kept, protected and disposed of according to defined retention periods.'),
    ('A.5.34', NULL, 'Legal or regulatory',              'Therapy client records are special category (health) data under UK GDPR and the Data Protection Act 2018.'),
    ('A.6.1',  NULL, 'Legal or regulatory, Risk treatment', 'Staff and volunteers work with vulnerable clients and need appropriate DBS checks (Safeguarding Vulnerable Groups Act 2006).'),
    ('A.8.11', NULL, 'Legal or regulatory, Risk treatment', 'Client health data must not be exposed in reports, exports or test copies (UK GDPR data minimisation).'),
    ('A.8.24', NULL, 'Legal or regulatory',              'UK GDPR Article 32 expects appropriate security of processing, including encryption of personal data.'),
    (NULL,    'A.7', 'Risk treatment, Best practice',    'The office holds paper client notes and the IT equipment used to access client records.');
DECLARE @R TABLE (a int, b varchar(200), c varchar(1000), d varchar(max));
DECLARE @Refs varchar(200), @Secs varchar(50), @Basis varchar(200), @Just varchar(1000), @Justified int = 0;
SELECT @i = 1, @max = (SELECT MAX(Seq) FROM @J);
WHILE @i <= @max BEGIN
    SELECT @Refs = Refs, @Secs = Sections, @Basis = Basis, @Just = Justification FROM @J WHERE Seq = @i;
    IF EXISTS (SELECT 1 FROM ACE.PlayBooks_Collection_Questions
               WHERE Playbooks_CollectionID = @ColID AND pbqInclusionBasis IS NULL AND pbqInclusionJustification IS NULL
               AND ( pbqQNumber = @Refs OR (@Secs IS NOT NULL AND pbqSection LIKE @Secs + ' %') )) BEGIN
        DELETE @R;
        INSERT @R EXEC ACE.Collection_Manage 'SETJUSTIFICATION', @inCollectionID = @ColID, @inReferences = @Refs, @inSections = @Secs,
                       @inBasis = @Basis, @inJustification = @Just, @inBy = 'Demo';
        SET @Justified += (SELECT a FROM @R);
    END
    SET @i += 1;
END
PRINT CONCAT('Inclusion justifications recorded: ', @Justified, ' control(s).');

SELECT WorkBookName, Applicable, NotApplicable, ApplicableWithoutJustification
FROM   ACE.Workbooks_SoA_Summary_View WHERE Organisation = 'TF-DemoClient' ORDER BY WorkbookStart;

---------------------------------------------------------------------------------------------- evidence: password policy + directory export (readiness workbook, A.5.17)
DECLARE @RWb varchar(20) = (SELECT WorkbooksID FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @ColID AND WorkBookName = 'ISO 27001 Readiness Assessment');
DECLARE @E TABLE (a bigint, b nvarchar(20), c varchar(50), d varchar(20), e bigint);
IF @RWb IS NOT NULL AND NOT EXISTS (SELECT 1 FROM ACE.Evidence_Uploads WHERE WorkbooksID = @RWb AND EvidenceType = 'AD_UserExport') BEGIN
    INSERT @E EXEC ACE.Evidence_Submit @inWorkbookID = @RWb, @inReference = 'A.5.17', @inEvidenceType = 'PasswordPolicy',
                   @inFileName = 'TF-DemoClient Password Policy v1.2.pdf', @inStoragePath = 'evidence/TFDE/PasswordPolicy_v1.2.pdf',
                   @inBy = 'mcomplianceofficer';

    DECLARE @Export nvarchar(max) = (
        SELECT  a.AccountName, a.AccountType, a.Enabled,
                PasswordLastSet = CASE WHEN a.Days IS NULL THEN NULL ELSE CONVERT(varchar(19), DATEADD(day, -a.Days, GETDATE()), 126) END,
                LastLogon       = CONVERT(varchar(19), DATEADD(day, -a.LogonDays, GETDATE()), 126)
        FROM   (VALUES ('torgadmin',        'User',    'true',   20,   1),
                       ('gopsdirector',       'User',    'true',   45,   2),
                       ('ritmanager',         'User',    'true',   30,   1),
                       ('litsupport',        'User',    'true',  120,   1),
                       ('mcomplianceofficer',         'User',    'true',   10,   3),
                       ('aofficemanager',        'User',    'true',  200,   2),
                       ('kfinancemanager',        'User',    'true',   95,   5),
                       ('reception',      'User',    'true',  300,   1),
                       ('adm.ritmanager',     'Admin',   'true',   60,   7),
                       ('adm.litsupport',    'Admin',   'true',  150,   4),
                       ('svc.backup',     'Service', 'true',  400,   1),
                       ('svc.scanner',    'Service', 'true',   30,   1),
                       ('svc.casemgmt',   'Service', 'true',  NULL,  1),
                       ('old.contractor', 'User',    'false', 500, 480),
                       ('guest',          'User',    'false', NULL, 900)) a (AccountName, AccountType, Enabled, Days, LogonDays)
        FOR JSON PATH, INCLUDE_NULL_VALUES);
    INSERT @E EXEC ACE.Evidence_Submit @inWorkbookID = @RWb, @inReference = 'A.5.17', @inEvidenceType = 'AD_UserExport',
                   @inFileName = 'tf-democlient_ad_users.csv', @inStoragePath = 'evidence/TFDE/tf-democlient_ad_users.csv',
                   @inContent = @Export, @inParameters = '{"PolicyMaxAgeDays":90}', @inBy = 'litsupport';

    -- process now rather than waiting for the worker
    DECLARE @W TABLE (a varchar(100), b int, c int, d int, e int);
    INSERT @W EXEC ACE.TaskQ_Manager @inMaxTasks = 10, @inMaxSeconds = 30, @inWorker = 'demo script';
    PRINT 'Evidence submitted and processed for A.5.17.';
END

SELECT EvidenceType, Status, OverallRisk, Summary FROM ACE.Evidence_Uploads_View WHERE WorkbooksID = @RWb ORDER BY EvidenceUploadID;
SELECT Category, ItemCount, RiskScore, Detail FROM ACE.Evidence_Findings_View WHERE WorkbooksID = @RWb ORDER BY EvidenceUploadID, SortOrder;

