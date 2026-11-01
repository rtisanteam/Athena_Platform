/*  37_ACE_load_cyber_essentials_playbook.sql  (portal release 6.11.1.002)

    Loads a second AthenaCE library playbook, "Cyber Essentials Readiness Check" v1.0: 22 questions written by AthenaCE
    around the five Cyber Essentials technical control themes, plus governance and people. It is an unofficial readiness
    check (it does not certify anyone) and shows every answer type:
      - drop-downs (Yes / Partly / No, the Implementation set, and question-specific answers)
      - numbers checked against a target (days, minutes, characters, people, rules)
      - document uploads with key questions attached (password policy -> 4.1.a / 4.1.b / 4.1.c; device build -> 3.3.a)
    Every question has a default group (Executive, Finance, IT, Security, Security Operations, HR), a category (the axes
    of the executive summary's spider chart), RACI roles, and a plain-English risk statement with its impact.
    Published free in the library store. Safe to run again (skipped if the playbook is already loaded).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Name varchar(60) = 'Cyber Essentials Readiness Check', @Version varchar(10) = '1.0',
        @Owner nvarchar(20) = ACE.GETOrganisationID('GETID', '/AthenaCE'),
        @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @SysOrg nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Now datetime = GETDATE(), @Lib nvarchar(20);

IF EXISTS (SELECT 1 FROM ACE.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version) BEGIN
    PRINT CONCAT(@Name, ' v', @Version, ' is already in the library.');
    RETURN;
END

---------------------------------------------------------------------------------------------- the questions
DECLARE @Q TABLE (Ref varchar(10), Ord int, Sec varchar(60), Title varchar(60), Question varchar(400), Plain varchar(600), Guide varchar(400),
                  Cat varchar(60), Grp varchar(60), Resp varchar(20), Acc varchar(60), Informed varchar(20),
                  AnswerType varchar(20), RSet varchar(50), Unit varchar(20), Dir varchar(10), PassV decimal(18,2), WarnV decimal(18,2),
                  MinV decimal(18,2), MaxV decimal(18,2), EvType varchar(50), Impact varchar(10), Risk nvarchar(400), Parent varchar(10));
INSERT @Q VALUES
('1.1',  10, '1 Governance', 'Board-approved security policy',
 'Has the board or owners formally approved an information security policy within the last 12 months?',
 'Have your leaders signed off a security policy in the last year?',
 'Evidence: board minutes, or the signed policy showing its approval and review dates.',
 'Governance', 'Executive', 'Managing Director', 'Board', 'All Staff', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, null, 'High',
 'Nobody at the top owns security, so it is likely to be under-funded and dropped when things get busy.', null),
('1.2',  20, '1 Governance', 'Security budget',
 'Is there an agreed budget for IT security for the current financial year?',
 'Is money set aside this year for keeping your IT secure?',
 'Evidence: a budget line or an approved spending plan.',
 'Governance', 'Finance', 'Finance Manager', 'Managing Director', 'Top Management', 'Choice', 'Custom', null, null, null, null, null, null, null, 'Medium',
 'Security work competes with other spending, so urgent fixes may be delayed for lack of money.', null),
('1.3',  30, '1 Governance', 'Senior review of cyber risk',
 'How many days ago did senior management last review cyber security risks?',
 'When did your leadership team last discuss cyber risks? (days ago)',
 'Count the days since the last meeting minutes that covered cyber risk. Target: 90 days or fewer.',
 'Governance', 'Executive', 'Managing Director', 'Board', 'Top Management', 'Number', 'ResponseSet_Measured', 'days', 'Lower', 90, 365, 0, 3650, null, 'Medium',
 'Leaders may not know about current threats, so decisions are made without understanding the risk.', null),

('2.1',  40, '2 Firewalls', 'Firewall on every internet connection',
 'Is every device and network that connects to the internet protected by a correctly configured firewall, including home workers and cloud services?',
 'Is everything that touches the internet behind a firewall?',
 'Include office routers, home workers'' laptops (software firewall) and cloud servers.',
 'Firewalls', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Choice', 'ResponseSet_Implementation', null, null, null, null, null, null, null, 'High',
 'Attackers can reach your computers and servers directly from the internet.', null),
('2.2',  50, '2 Firewalls', 'Default passwords changed',
 'Have the default administrator passwords on all routers, firewalls and other network equipment been changed?',
 'Have you changed the factory passwords on your network equipment?',
 'Default passwords for every model are published online.',
 'Firewalls', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, null, 'High',
 'Anyone can log in to your network equipment using passwords that are published on the internet.', null),
('2.3',  60, '2 Firewalls', 'Undocumented firewall openings',
 'How many inbound firewall rules allow access from the internet without a documented business reason?',
 'How many openings in your firewall have no written reason?',
 'Every inbound rule should be approved and recorded; close the ones nobody can explain. Target: none.',
 'Firewalls', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Number', 'ResponseSet_Measured', 'rules', 'Lower', 0, 2, 0, 1000, null, 'High',
 'Every unexplained opening is a door into your network that nobody is watching.', null),

('3.1',  70, '3 Secure configuration', 'Unneeded accounts and software removed',
 'Are unnecessary user accounts, software and services removed or disabled on all computers and servers?',
 'Have you removed the software and accounts you do not need?',
 'Including guest accounts and pre-installed trial software.',
 'Secure configuration', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Choice', 'ResponseSet_Implementation', null, null, null, null, null, null, null, 'Medium',
 'Unused software and accounts give attackers extra ways in that nobody looks after.', null),
('3.2',  80, '3 Secure configuration', 'Auto-run switched off',
 'Is auto-run disabled so that files cannot run automatically from USB drives or downloads?',
 'Have you stopped files running by themselves from USB sticks and downloads?',
 'Check the device settings in your standard build.',
 'Secure configuration', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, null, 'Medium',
 'A harmful file on a USB stick or in a download can run without anyone choosing to open it.', null),
('3.3',  90, '3 Secure configuration', 'Standard device build',
 'Upload your standard build or configuration document for laptops, desktops and servers.',
 'Upload the document that describes how your computers are set up.',
 'It should cover installed software, security settings, screen lock and who may install software.',
 'Secure configuration', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Document', 'ResponseSet_Document', null, null, null, null, null, null, 'TopicPolicies', 'Medium',
 'Without a standard build every computer is set up differently, and weaknesses go unnoticed.', null),
('3.3.a', 100, '3 Secure configuration', 'Screen lock time',
 'After how many minutes of inactivity do devices lock automatically?',
 'How many minutes before an unattended computer locks itself?',
 'Set in the standard build. Target: 5 minutes or fewer.',
 'Secure configuration', 'IT', 'IT Manager', 'Managing Director', 'All Staff', 'Number', 'ResponseSet_Measured', 'minutes', 'Lower', 5, 15, 0, 1440, null, 'Low',
 'An unattended computer can be used by anyone passing by.', '3.3'),

('4.1', 110, '4 User access control', 'Password policy',
 'Upload your password policy.',
 'Upload your password policy.',
 'It should cover password length, multi-factor authentication, when passwords must be changed and what happens to unused accounts.',
 'User access', 'Security', 'Security Lead', 'Managing Director', 'All Staff', 'Document', 'ResponseSet_Document', null, null, null, null, null, null, 'PasswordPolicy', 'High',
 'Without a written password policy, weak and shared passwords go unchallenged.', null),
('4.1.a', 120, '4 User access control', 'Password change frequency',
 'How often do you require users to change their passwords?',
 'How often do you make people change their passwords?',
 'Current UK guidance (NCSC) is to change a password only when there is a sign it has been compromised; forcing regular changes leads to weaker passwords.',
 'User access', 'Security', 'Security Lead', 'Managing Director', 'All Staff', 'Choice', 'Custom', null, null, null, null, null, null, null, 'Medium',
 'Passwords are either never changed after a breach, or changed so often that people pick weak ones.', '4.1'),
('4.1.b', 130, '4 User access control', 'Unused accounts disabled',
 'After how many days without use are user accounts disabled?',
 'After how many days are unused accounts switched off?',
 'Target: 45 days or fewer.',
 'User access', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Number', 'ResponseSet_Measured', 'days', 'Lower', 45, 90, 0, 3650, null, 'High',
 'Accounts of people who have left or moved role stay open, and can be used by attackers without anyone noticing.', '4.1'),
('4.1.c', 140, '4 User access control', 'Minimum password length',
 'What is the minimum password length?',
 'How many characters must a password have, at least?',
 'Target: 12 characters or more (8 is acceptable only with multi-factor authentication).',
 'User access', 'Security', 'Security Lead', 'Managing Director', 'All Staff', 'Number', 'ResponseSet_Measured', 'characters', 'Higher', 12, 8, 0, 128, null, 'Medium',
 'Short passwords can be guessed or cracked quickly.', '4.1'),
('4.2', 150, '4 User access control', 'Multi-factor authentication',
 'Is multi-factor authentication switched on for all cloud services and remote access?',
 'Do people need a second check, such as a code on their phone, to sign in to cloud services and remote access?',
 'Includes email, file sharing, finance systems and remote access (VPN).',
 'User access', 'Security', 'Security Lead', 'Managing Director', 'All Staff', 'Choice', 'ResponseSet_Implementation', null, null, null, null, null, null, null, 'High',
 'A stolen password on its own is enough to get into your email and files.', null),
('4.3', 160, '4 User access control', 'Leavers removed promptly',
 'When someone leaves, how quickly are their accounts removed?',
 'How quickly do you switch off a leaver''s accounts?',
 'HR should tell IT before the person''s last working day.',
 'User access', 'HR', 'HR Manager', 'Managing Director', 'Top Management', 'Choice', 'Custom', null, null, null, null, null, null, null, 'High',
 'People who have left can still get into your systems and data.', null),
('4.4', 170, '4 User access control', 'Admin rights on everyday accounts',
 'How many people use an account with administrator rights for everyday work such as email and web browsing?',
 'How many people have admin rights on the account they use every day?',
 'Administrators should have a separate admin account used only for admin tasks. Target: none.',
 'User access', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Number', 'ResponseSet_Measured', 'people', 'Lower', 0, 2, 0, 100000, null, 'High',
 'One harmful email or website can take full control of a computer when the person using it is an administrator.', null),

('5.1', 180, '5 Malware protection', 'Anti-malware on every device',
 'Is anti-malware software installed, switched on and updated automatically on every laptop, desktop and server?',
 'Does every computer have up-to-date anti-virus protection?',
 'Including staff using their own devices for work.',
 'Malware protection', 'Security Operations', 'Security Ops Lead', 'Managing Director', 'All Staff', 'Choice', 'ResponseSet_Implementation', null, null, null, null, null, null, null, 'High',
 'Ransomware and viruses can spread through your computers unchecked.', null),

('6.1', 190, '6 Security updates', 'Critical updates installed',
 'Within how many days of release are critical and high-risk security updates installed?',
 'How many days does it take you to install urgent security updates?',
 'Cyber Essentials expects 14 days or fewer.',
 'Security updates', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Number', 'ResponseSet_Measured', 'days', 'Lower', 14, 30, 0, 3650, null, 'High',
 'Attackers use known weaknesses within days of them being published, so unpatched systems are easy targets.', null),
('6.2', 200, '6 Security updates', 'Supported software only',
 'Is all software in use still supported by its supplier with security updates?',
 'Are you only using software that still gets security updates?',
 'For example, no operating systems past their end of support unless covered by paid extended updates.',
 'Security updates', 'IT', 'IT Manager', 'Managing Director', 'Top Management', 'Choice', 'ResponseSet_YesNo', null, null, null, null, null, null, null, 'High',
 'Out-of-date software no longer gets fixes, so its weaknesses stay open for good.', null),

('7.1', 210, '7 People and awareness', 'Security awareness training',
 'What proportion of staff have completed security awareness training in the last 12 months?',
 'How many of your staff have had security training this year?',
 'Evidence: training records.',
 'People', 'HR', 'HR Manager', 'Managing Director', 'All Staff', 'Choice', 'Custom', null, null, null, null, null, null, null, 'Medium',
 'Staff may not recognise phishing emails, or know how to report a problem quickly.', null),
('7.2', 220, '7 People and awareness', 'Acceptable use policy',
 'Upload your acceptable use policy that staff have signed or acknowledged.',
 'Upload the rules staff agree to when using your IT.',
 'It should cover email, internet use, personal devices and how to report incidents.',
 'People', 'HR', 'HR Manager', 'Managing Director', 'All Staff', 'Document', 'ResponseSet_Document', null, null, null, null, null, null, 'TopicPolicies', 'Low',
 'Staff are not clear what is and is not allowed, which makes misuse hard to deal with.', null);

-- question-specific drop-downs
DECLARE @C TABLE (Ref varchar(10), Ord int, Answer varchar(400), Score decimal(5,2), Req varchar(20));
INSERT @C VALUES
('1.2',   1, 'Yes, an agreed budget',               100, 'No'),
('1.2',   2, 'Ad hoc spending only',                 50, 'Yes'),
('1.2',   3, 'No budget',                             0, 'No'),
('4.1.a', 1, 'Only when compromise is suspected',   100, 'No'),
('4.1.a', 2, 'Every 12 months',                      50, 'Yes'),
('4.1.a', 3, 'Every 90 days or more often',          50, 'Yes'),
('4.1.a', 4, 'Never, even after a compromise',        0, 'No'),
('4.3',   1, 'On their last working day',           100, 'No'),
('4.3',   2, 'Within a week',                        50, 'Yes'),
('4.3',   3, 'Not consistently',                      0, 'No'),
('7.1',   1, 'All staff',                           100, 'No'),
('7.1',   2, 'Most staff (over 75%)',                50, 'Yes'),
('7.1',   3, 'Some or none',                          0, 'No');

---------------------------------------------------------------------------------------------- load
BEGIN TRAN;

INSERT INTO ACE.Playbooks_Library (StatusID, OrganisationsID, pbName, pbVersion, pbDescription, Created, CreatedBy,
                                   pbListingStatus, pbSummary, pbListing, pbDownloadPrice, pbExecutionPrice, pbUpgradePrice, pbCurrency,
                                   pbPublished, pbPublishedBy)
VALUES (@Active, @Owner, @Name, @Version,
        'An unofficial readiness check by AthenaCE, built around the five Cyber Essentials technical control themes (firewalls, secure configuration, user access control, malware protection and security updates) plus governance and people. Completing it does not certify you.',
        @Now, 'Setup', 'Published',
        'Get ready for Cyber Essentials: 22 plain-English questions with targets, policy uploads and a board-ready summary.',
        N'Cyber Essentials is the UK government-backed scheme that shows customers and insurers you have the basic protections in place.

This readiness check walks your team through the five technical controls, plus governance and people, in plain English:
- drop-down questions for quick yes / no and how-far-along answers
- number questions checked against the target (for example, how quickly you install critical updates)
- policy uploads with their key questions attached (password policy, device build, acceptable use)

Each question goes to the right team (Executive, Finance, IT, Security, HR) and the executive summary turns any gaps into plain-English risks.

Free to use. This is a readiness check, not a certification.',
        0, 0, 0, 'GBP', @Now, 'Setup');

SELECT @Lib = Playbooks_LibraryID FROM ACE.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version;

INSERT INTO ACE.PlayBooks_Library_Questions (StatusID, Playbooks_LibraryID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber, pbqQuestion,
                                             pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, Created, CreatedBy)
SELECT @Active, @Lib, q.Sec, q.Title, q.Ord, q.Ref, q.Question, q.Guide, q.Plain, q.Grp, @Now, 'Setup'
FROM   @Q q ORDER BY q.Ord;

DECLARE @Map TABLE (Ref varchar(10) PRIMARY KEY, QID nvarchar(20));
INSERT @Map SELECT pbqQNumber, PlayBooks_Library_QuestionsID FROM ACE.PlayBooks_Library_Questions WHERE Playbooks_LibraryID = @Lib;
IF (SELECT COUNT(*) FROM @Map) <> (SELECT COUNT(*) FROM @Q) RAISERROR('Not every question was loaded.', 16, 1);

-- answers: standard sets from Keywords (linked), question-specific ones from @C
INSERT INTO ACE.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
SELECT @Active, m.QID, k.kOrder, k.kName, CASE WHEN k.kRequiresDetail = 1 THEN 'Yes' ELSE 'No' END, k.kSelectedValue, k.KeywordsID, @Now, 'Setup'
FROM   @Q q JOIN @Map m ON m.Ref = q.Ref
JOIN   ACE.Keywords k ON k.OrganisationsID = @SysOrg AND k.kCategoryName = q.RSet
WHERE  q.RSet <> 'Custom';
INSERT INTO ACE.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
SELECT @Active, m.QID, c.Ord, c.Answer, c.Req, c.Score, NULL, @Now, 'Setup'
FROM   @C c JOIN @Map m ON m.Ref = c.Ref;

INSERT INTO ACE.PlayBooks_Library_Questions_Categories (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqcCategoryName, Created, CreatedBy)
SELECT @Active, @Owner, m.QID, q.Cat, @Now, 'Setup' FROM @Q q JOIN @Map m ON m.Ref = q.Ref;

INSERT INTO ACE.PlayBooks_Library_Questions_Workflows (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqwResponsible, pbqwAccountable,
                                                       pbqwCommunicated, pbqwInformed, Created, CreatedBy)
SELECT @Active, @Owner, m.QID, q.Resp, q.Acc, CASE WHEN q.Grp = 'IT' THEN 'Security Lead' ELSE 'IT Manager' END, q.Informed, @Now, 'Setup'
FROM   @Q q JOIN @Map m ON m.Ref = q.Ref;

INSERT INTO ACE.Playbooks_Library_Question_Rules (Playbooks_LibraryID, Reference, AnswerType, ParentReference, Unit, Direction, PassValue, WarnValue,
                                                  MinValue, MaxValue, EvidenceType, Impact, RiskStatement)
SELECT @Lib, q.Ref, q.AnswerType, q.Parent, q.Unit, q.Dir, q.PassV, q.WarnV, q.MinV, q.MaxV, q.EvType, q.Impact, q.Risk FROM @Q q;

COMMIT;

SELECT Playbook = @Name, Version = @Version, Questions = (SELECT COUNT(*) FROM @Map),
       Answers = (SELECT COUNT(*) FROM ACE.PlayBooks_Library_Questions_Responses r JOIN @Map m ON m.QID = r.PlayBooks_Library_QuestionsID),
       Numbers = (SELECT COUNT(*) FROM @Q WHERE AnswerType = 'Number'), Documents = (SELECT COUNT(*) FROM @Q WHERE AnswerType = 'Document'),
       Categories = (SELECT COUNT(DISTINCT Cat) FROM @Q), Groups = (SELECT COUNT(DISTINCT Grp) FROM @Q);
GO
