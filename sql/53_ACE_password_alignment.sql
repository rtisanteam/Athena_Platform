/*  53_ACE_password_alignment.sql  (Athena-CE, 28 Nov 2026)

    Passwords and accounts, the same way in every Store playbook (Rab, 28 Nov 2026):
        1. the password POLICY is uploaded, then three questions about what it says:
             complexity    - minimum length (PWD_MINLEN) and what a password must contain (PWD_CHARS)
             forced change - how often, in days; 0 = only when a compromise is known or suspected (PWD_MAXAGE)
             lockout       - failed attempts before the account locks (PWD_LOCKOUT)
        2. a DIRECTORY REPORT from the system (Active Directory, Entra ID, Google) with its data date, one row per account:
             User name (personal data: administrators see it, everyone else sees it anonymised), Department, Role or title,
             Account type (User, Service, Admin), Enabled, Password last changed (and MFA enforced, Last sign-in when present)
        3. the CHECK: an enabled account whose password is older than the policy allows (or was never set) is a finding,
           with the risk by account type - User 60, Service 80, Admin 100 (6/10, 8/10, 10/10); the report's risk is the
           highest risk of its findings, in bands.
    Matched to each playbook's purpose:
        ISO/IEC 27001     A.5.17 Authentication information: the policy and its three questions
                          A.5.16 Identity management: the directory report and the check (A.8.2 privileged access is the Admin line)
        Cyber Essentials Demo   4.1 Upload your password policy: the three questions after the upload
                          4.1.b Unused accounts: the directory report and the check
        Risk Register     R1.1 Phishing and account takeover: the policy's change period and the directory report, so the
                          likelihood is judged on evidence (old passwords on admin and service accounts)
        Cyber Essentials  had both already (E6 the policy and its questions; E5 the directory report, where the scheme checks
                          old passwords only on accounts without MFA, as it does not ask for forced changes): its report
                          gains Department and Role or title, and the User name is marked as personal data
    Each one through the Store's own steps: a new version (1.1) of the author's Library playbook (ACE-DemoClient), the
    content added there (Changed in 1.1), then submitted and published; the Store's 1.0 is superseded. Libraries that
    downloaded 1.0 keep it until they take 1.1. Masking the user name for non-administrators is applied when the report is
    shown (the Athena-CE import, to come): the field is marked here.
    Skips a playbook that already has a 1.1 in ACE-DemoClient's Library. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'ACE-DemoClient'),
        @Active nvarchar(20) = ACE.KW('RecordState', 'Active'), @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library'),
        @StoreLvl nvarchar(20) = ACE.KW('PlaybookLevel', 'Store'), @Now datetime = GETDATE(), @By varchar(60) = 'Setup', @V varchar(10) = '1.1';
IF @Org IS NULL BEGIN RAISERROR('The author organisation ACE-DemoClient was not found.', 16, 1); RETURN; END

-- the playbooks: code, name, the question for the policy, the question for the directory report, and which answers get the items
DECLARE @Books TABLE (Code varchar(10), Name nvarchar(200), PolQ varchar(40), DirQ varchar(40), Answers varchar(10), Src nvarchar(20), New nvarchar(20));
INSERT @Books (Code, Name, PolQ, DirQ, Answers) VALUES
('ISO',  N'ISO/IEC 27001:2022 Information Security', 'ISO27001:A.5.17', 'ISO27001:A.5.16', 'POS'),
('DEMO', N'Cyber Essentials Demo',                   'CYBERESS:4.1',    'CYBERESS:4.1.b',  'POS'),
('RR',   N'Risk Register',                           'RISKREG:R1.1',    'RISKREG:R1.1',    'ALL'),
('CEF',  N'Cyber Essentials',                        NULL,              NULL,              NULL);
UPDATE b SET Src = p.PlaybooksID
FROM   @Books b JOIN ACE.Playbooks p ON p.OrganisationsID = @Org AND p.LevelID = @Lib AND p.ShortName = b.Name AND p.VersionMajor = 1 AND p.VersionMinor = 0;

-- the answer data: Q = P (the policy question) or D (the directory question); Books = the playbooks it goes into
DECLARE @D TABLE (Q char(1), Books varchar(40), DK varchar(40), Ord int, Prompt nvarchar(500), Name nvarchar(100), Type varchar(20), Req bit, Help nvarchar(1000), Opts nvarchar(1000));
INSERT @D VALUES
('P','ISO','POL_PWD',110,N'Upload the password policy','Password policy','Upload',1,N'The approved policy (or the part of a wider policy) that sets the rules for passwords and other sign-in details.',NULL),
('P','ISO,DEMO','PWD_MINLEN',120,N'Policy: the minimum number of characters in a password','Minimum length','Number',1,N'From the policy. 12 or more is the usual target (8 is enough only with multi-factor authentication).',NULL),
('P','ISO,DEMO','PWD_CHARS',130,N'Policy: what must a password contain?','Character rules','Choice',1,N'From the policy.',N'Letters, numbers and symbols|Letters and numbers|A long passphrase (no character rules)|No rule'),
('P','ISO,DEMO,RR','PWD_MAXAGE',140,N'Policy: after how many days must a password be changed? (0 = only when it is known or suspected to be compromised)','Password change days','Number',1,N'From the policy. The directory report is checked against it: an enabled account with an older password is a finding.',NULL),
('P','ISO,DEMO','PWD_LOCKOUT',150,N'Policy: after how many failed attempts does an account lock?','Lockout attempts','Number',1,N'From the policy. 10 or fewer is the usual target.',NULL),
('D','ISO,DEMO,RR','DD_DIR',210,N'Data date of the directory report','Directory report date','Date',1,N'The date the report was taken from the system: password ages are counted to this date.',NULL),
('D','ISO,DEMO,RR','UP_DIR',220,N'Upload the directory accounts report','Directory accounts','Upload',1,
   N'From Active Directory, Entra ID or Google: one row per account with User name, Department, Role or title, Account type (User, Service or Admin), Enabled and Password last changed (MFA enforced and Last sign-in too, where you have them). User names are personal data: only administrators see them; everyone else sees them anonymised.',NULL);

-- the rules on the directory report (ISO, DEMO, RR); for CEF only the two new fields and the personal-data note
DECLARE @R TABLE (Books varchar(40), K varchar(40), Ord int, Kind varchar(20), Name nvarchar(100), Descr nvarchar(1000), RType varchar(20),
                  MaxLen int, Mode varchar(20), Expr nvarchar(max), Act varchar(20), Risk varchar(20), Msg nvarchar(500), Mand bit, AllowEmpty bit);
INSERT @R VALUES
('ISO,DEMO,RR','DIR_USER',7010,'Field','User name','The account''s sign-in name. Personal data: shown to administrators only; anonymised (User 0001 ...) for everyone else.','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('ISO,DEMO,RR,CEF','DIR_DEPT',7012,'Field','Department','The department the account belongs to (Service accounts: the team that owns it)','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('ISO,DEMO,RR,CEF','DIR_TITLE',7014,'Field','Role or title','The person''s job title or role (Service accounts: what the account is for)','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('ISO,DEMO,RR','DIR_TYPE',7020,'Field','Account type','User, Service or Admin','Text',20,NULL,NULL,NULL,NULL,NULL,1,0),
('ISO,DEMO,RR','DIR_ENABLED',7030,'Field','Enabled','Yes when the account can sign in','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('ISO,DEMO,RR','DIR_LASTSIGNIN',7040,'Field','Last sign-in','When the account last signed in (when the system gives it)','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('ISO,DEMO,RR','DIR_PWDSET',7050,'Field','Password last changed','When the password was last set (blank: never)','Date',NULL,NULL,NULL,NULL,NULL,NULL,1,1),
('ISO,DEMO,RR','DIR_MFA',7060,'Field','MFA enforced','Yes when MFA is required to sign in (when the system gives it)','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('ISO,DEMO,RR','DIR_PWDAGE',7120,'Calculation','Password age','Data date - Password last changed, in days','WholeNumber',NULL,'Advanced','datediff(day, {R:DIR_PWDSET}, {A:DD_DIR})',NULL,NULL,NULL,0,0),
('ISO,DEMO,RR','DIR_PWDPOLICY',7130,'Calculation','Password outside the policy','The account type when an enabled account''s password was never set, or is older than the policy allows (when the policy forces changes)','Text',20,'Advanced',
   'case when {R:DIR_ENABLED} = 1 and ({R:DIR_PWDSET} is null or ({A:PWD_MAXAGE} > 0 and {R:DIR_PWDAGE} > {A:PWD_MAXAGE})) then {R:DIR_TYPE} end',NULL,NULL,NULL,0,0),
('ISO,DEMO,RR','CHK_DIR_POLICY',7210,'Check','Password not in line with the policy','An enabled account whose password is older than the policy allows, or was never set. Risk by account type: User 60, Service 80, Admin 100.',NULL,NULL,NULL,NULL,'Warn','High','Password not in line with the password policy',0,0),
('ISO,DEMO,RR','RISK_DIR',7900,'Score','Directory accounts risk','The highest risk of the report''s findings, in bands','Text',NULL,NULL,NULL,NULL,NULL,NULL,0,0);

DECLARE @L TABLE (K varchar(40), Ord int, FieldRef varchar(60), Op varchar(20), V1 nvarchar(500), Label nvarchar(100), RV int, Risk varchar(20));
INSERT @L VALUES
('CHK_DIR_POLICY',10,'{R:DIR_PWDPOLICY}','eq','Admin',NULL,100,'Critical'),
('CHK_DIR_POLICY',20,'{R:DIR_PWDPOLICY}','eq','Service',NULL,80,'High'),
('CHK_DIR_POLICY',30,'{R:DIR_PWDPOLICY}','eq','User',NULL,60,'Medium'),
('RISK_DIR',10,'{S:MAXRISK}','ge','100','Critical',NULL,'Critical'),
('RISK_DIR',20,'{S:MAXRISK}','ge','80','High',NULL,'High'),
('RISK_DIR',30,'{S:MAXRISK}','ge','50','Medium',NULL,'Medium'),
('RISK_DIR',40,'{S:MAXRISK}','otherwise',NULL,'Low',NULL,'Low');

---------------------------------------------------------------------------------------------- each playbook
DECLARE @Code varchar(10), @Name nvarchar(200), @PolQ varchar(40), @DirQ varchar(40), @Ans varchar(10), @Src nvarchar(20), @P nvarchar(20), @Store nvarchar(20), @Msg nvarchar(2000);
DECLARE b CURSOR LOCAL FAST_FORWARD FOR SELECT Code, Name, PolQ, DirQ, Answers, Src FROM @Books;
OPEN b; FETCH b INTO @Code, @Name, @PolQ, @DirQ, @Ans, @Src;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @Src IS NULL BEGIN PRINT CONCAT(@Name, ': version 1.0 not found in ACE-DemoClient''s Library - skipped.'); GOTO NextBook; END
    IF EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name AND VersionMajor = 1 AND VersionMinor = 1)
    BEGIN PRINT CONCAT(@Name, ': version 1.1 is already in ACE-DemoClient''s Library - skipped.'); GOTO NextBook; END

    -- 1. the next version of the author's Library playbook
    EXEC ACE.Playbook_Manage @inCmd = 'NEWVERSION', @inPlaybookID = @Src, @inBy = @By;
    SELECT TOP 1 @P = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name AND VersionMajor = 1 AND VersionMinor = 1 ORDER BY ID DESC;
    IF @P IS NULL BEGIN RAISERROR('%s: the new version was not made.', 16, 1, @Name); RETURN; END

    BEGIN TRAN;
    -- 2. the answer data: on the chosen answers of the policy and directory questions (POS = those scoring 50 or more)
    INSERT INTO ACE.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
           HelpText, Options, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, a.Playbooks_AnswersID, d.DK, d.Ord, d.Prompt, d.Name, ACE.KW('ResponseType', d.Type), d.Req, d.Help, d.Opts, 1, @V, @Now, @By
    FROM   @D d
    JOIN   ACE.Playbooks_Questions q ON q.PlaybooksID = @P AND q.QuestionKey = CASE d.Q WHEN 'P' THEN @PolQ ELSE @DirQ END
    JOIN   ACE.Playbooks_Answers a ON a.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND (@Ans = 'ALL' OR a.Score >= 50)
    WHERE  CHARINDEX(CONCAT(',', @Code, ','), CONCAT(',', d.Books, ',')) > 0
    AND    NOT EXISTS (SELECT 1 FROM ACE.Playbooks_AnswerData x WHERE x.Playbooks_AnswersID = a.Playbooks_AnswersID AND x.DataKey = d.DK)
    ORDER  BY q.DisplayOrder, a.AnswerOrder, d.Ord;

    -- 3. the rules on the directory report (one per playbook, on the first UP_DIR item: the report is the same whichever answer)
    INSERT INTO ACE.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name, Description, SourceRef,
           RequirementID, AllowEmpty, IsMandatory, ResultTypeID, MaxLength, ModeID, Expression, ActionID, RiskLevelID, Message, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, u.Playbooks_AnswerDataID, r.K, r.Ord, ACE.KW('RuleKind', r.Kind), r.Name, r.Descr,
           (SELECT QuestionNumber FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND QuestionKey = ISNULL(@DirQ, 'CEF:E5')),
           CASE WHEN r.Kind = 'Field' THEN ACE.KW('FieldRequirement', 'Must') END, r.AllowEmpty, r.Mand,
           ACE.KW('ResultType', r.RType), r.MaxLen, ACE.KW('RuleMode', r.Mode), r.Expr, ACE.KW('RuleAction', r.Act), ACE.KW('RiskLevel', r.Risk), r.Msg, 1, @V, @Now, @By
    FROM   @R r
    CROSS APPLY (SELECT TOP 1 d.Playbooks_AnswerDataID FROM ACE.Playbooks_AnswerData d WHERE d.PlaybooksID = @P AND d.DataKey = 'UP_DIR' ORDER BY d.ID) u
    WHERE  CHARINDEX(CONCAT(',', @Code, ','), CONCAT(',', r.Books, ',')) > 0
    AND    NOT EXISTS (SELECT 1 FROM ACE.Playbooks_Rules x WHERE x.PlaybooksID = @P AND x.RuleKey = r.K)
    ORDER  BY r.Ord;

    INSERT INTO ACE.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1, ResultLabel, RiskLevelID, RiskValue,
           ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, nr.Playbooks_RulesID, l.Ord, l.FieldRef, ACE.KW('Comparison', l.Op), l.V1, l.Label, ACE.KW('RiskLevel', l.Risk), l.RV, @V, @Now, @By
    FROM   @L l JOIN ACE.Playbooks_Rules nr ON nr.PlaybooksID = @P AND nr.RuleKey = l.K AND nr.ChangedInVersion = @V
    WHERE  NOT EXISTS (SELECT 1 FROM ACE.Playbooks_RuleLines x WHERE x.Playbooks_RulesID = nr.Playbooks_RulesID);

    -- 4. Cyber Essentials: the user name is personal data; the report asks for Department and Role or title too
    IF @Code = 'CEF' BEGIN
        UPDATE ACE.Playbooks_Rules SET Description = N'The account''s sign-in name. Personal data: shown to administrators only; anonymised (User 0001 ...) for everyone else.',
               ChangedInVersion = @V, Modified = @Now, ModifiedBy = @By
        WHERE  PlaybooksID = @P AND RuleKey = 'DIR_USER';
        UPDATE ACE.Playbooks_AnswerData SET HelpText = N'From Active Directory, Entra ID or Google: one row per account, with Department and Role or title. Add the leave date from HR where you have it. User names are personal data: only administrators see them; everyone else sees them anonymised.',
               ChangedInVersion = @V, Modified = @Now, ModifiedBy = @By
        WHERE  PlaybooksID = @P AND DataKey = 'UP_DIR';
    END
    SET @Msg = CONCAT(N'Version 1.1: passwords and accounts aligned - ',
                      CASE WHEN @Code = 'CEF' THEN N'the directory report (E5) asks for Department and Role or title too, and the user name is marked as personal data (anonymised for non-administrators).'
                           ELSE CONCAT(N'the password policy and its three questions (', @PolQ, N'), the directory accounts report (', @DirQ,
                                       N') and its check: a password older than the policy allows, or never set, is a finding with risk User 60, Service 80, Admin 100.') END);
    EXEC ACE.Notes_Log 'Playbooks', @P, @Msg, NULL, @By;
    COMMIT;

    -- 5. submitted and published (the Store's 1.0 is superseded)
    EXEC ACE.Playbook_Manage @inCmd = 'SUBMIT', @inPlaybookID = @P, @inType = 'Configure', @inPrice = 0, @inBy = @By;
    SELECT TOP 1 @Store = PlaybooksID FROM ACE.Playbooks WHERE SourcePlaybooksID = @P AND LevelID = @StoreLvl ORDER BY ID DESC;
    EXEC ACE.Playbook_Manage @inCmd = 'APPROVE', @inPlaybookID = @Store, @inReason = N'Passwords and accounts aligned across the Store playbooks (28 Nov 2026).', @inBy = @By;
    SET @Msg = CONCAT(@Name, ': 1.1 published - ', (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData WHERE PlaybooksID = @P AND ChangedInVersion = @V), ' answer items and ',
                      (SELECT COUNT(*) FROM ACE.Playbooks_Rules WHERE PlaybooksID = @P AND ChangedInVersion = @V), ' rules new or changed in 1.1.');
    PRINT @Msg;
    NextBook:
    SET @P = NULL; SET @Store = NULL;
    FETCH b INTO @Code, @Name, @PolQ, @DirQ, @Ans, @Src;
END
CLOSE b; DEALLOCATE b;

SELECT Level = ACE.KWName(p.LevelID), Organisation = o.oName, p.ShortName, Version = CONCAT(p.VersionMajor, '.', p.VersionMinor), Status = ACE.KWName(p.PublishStatusID),
       Items = (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData d WHERE d.PlaybooksID = p.PlaybooksID),
       Rules = (SELECT COUNT(*) FROM ACE.Playbooks_Rules r WHERE r.PlaybooksID = p.PlaybooksID)
FROM   ACE.Playbooks p JOIN ACE.Organisations o ON o.OrganisationsID = p.OrganisationsID
WHERE  p.ShortName IN (SELECT Name FROM @Books) AND p.LevelID IN (@Lib, @StoreLvl)
ORDER  BY p.ShortName, p.LevelID, p.VersionMinor;
