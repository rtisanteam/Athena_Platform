/*  52_ACE_seed_cyber_essentials_full.sql  (Athena-CE, 24 Nov 2026)

    The full Cyber Essentials playbook, in ACE-DemoClient's Library, then published in the Store (not downloaded by any
    demo client; through Playbook_Manage, so each step is in the notes history). Its own checklist and data points,
    separate from Cyber Essentials Demo and from ISO/IEC 27001 (mapping between them comes later).

    Built on the evidence pattern (see the Athena-CE Evidence Map):
        policy / discovery questions  ->  a standard system report with its data date  ->  rules on the report
    Every requirement is written in our own words (paraphrased from the scheme, never quoted).
    Nine reports carry rules: device inventory, firewall rules, device configuration, installed software, update
    compliance, admin accounts, directory accounts, MFA registration, anti-malware status.
    A check's lines give each failed row a risk value (0-100, higher is worse, first matching line wins); a report's
    risk is the highest risk value of its failed rows ({S:MAXRISK}), put into a band.
    Discovery answers set thresholds ({A:key}), so an organisation is measured against what it says it does.
    Skipped if ACE-DemoClient's Library already has it. Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'ACE-DemoClient'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active'), @Now datetime = GETDATE(), @By varchar(60) = 'Setup',
        @Name nvarchar(80) = N'Cyber Essentials', @P nvarchar(20), @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library');
IF @Org IS NULL BEGIN RAISERROR('The author organisation ACE-DemoClient was not found.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Org AND ShortName = @Name AND LevelID = @Lib)
BEGIN PRINT 'Cyber Essentials is already in ACE-DemoClient''s Library.'; RETURN; END

---------------------------------------------------------------------------------------------- the questions
-- AnsSet: YN (Yes / Partly / No / Not applicable), INFO (Provided / Not yet known), DECL (Signed off / Not yet)
DECLARE @Q TABLE (K varchar(40), Sec nvarchar(100), Ord int, Num varchar(20), Title nvarchar(200), Formal nvarchar(1000), Plain nvarchar(1000),
                  Guidance nvarchar(2000), Basis varchar(20), Req nvarchar(1000), Why nvarchar(1000), R nvarchar(100), A nvarchar(100), AnsSet varchar(10));
INSERT @Q VALUES
-- A. Organisation and scope
('CEF:A1','A Organisation and scope',10,'A1','Organisation details','Give the organisation''s legal name, registration number, sector, size and main contact for the assessment.','Who are you, and who should we talk to about this assessment?',NULL,'Explicit','State who is being assessed: legal identity, size, sector and a named contact.','The certificate is issued to a named organisation, so its identity must be clear.','Executive','Executive','INFO'),
('CEF:A2','A Organisation and scope',20,'A2','Scope of the assessment','Is the whole organisation in scope? If only part is, describe the part and why the rest is excluded.','Does this cover the whole business, or only part of it?','A sub-set must be separated from the rest of the network (its own network segment or firewall).','Explicit','Define the scope: the whole organisation, or a part separated from the rest by network controls, with the reason.','A clear boundary decides which devices, users and services must meet every control.','IT','Executive','INFO'),
('CEF:A3','A Organisation and scope',30,'A3','Locations and remote workers','List the locations in scope, and say how many people work from home or remotely.','Where do people work: offices, home, on the move?','Home workers'' devices are in scope; their home routers are not, if the device''s own firewall is used.','Explicit','Include all locations and remote or home workers who use in-scope devices or services.','Remote working moves devices outside the office''s protections.','IT','Security','INFO'),
('CEF:A4','A Organisation and scope',40,'A4','Devices in scope','Provide an inventory of the end user devices and servers in scope, with operating system and version.','Which computers, phones, tablets and servers do you use, and what software runs them?','Upload an export from your device management tool (Intune, Jamf, Google admin, an asset register).','Explicit','List every in-scope end user device and server, with its operating system and version, including bring-your-own devices that reach organisational data.','Every listed device must be supported and configured securely; anything unlisted is uncontrolled.','IT','Security','YN'),
('CEF:A5','A Organisation and scope',50,'A5','Cloud services in scope','List the cloud services (infrastructure, platforms and software as a service) the organisation uses.','Which online services do you use (email, file storage, finance, CRM)?',NULL,'Explicit','Include all cloud services in scope; the organisation remains responsible for the controls it can configure in them.','Cloud accounts are a common way in when MFA or admin controls are missing.','IT','Security','INFO'),
('CEF:A6','A Organisation and scope',60,'A6','Networks and network equipment','Describe the networks in scope and list the firewalls and routers that protect them.','What equipment connects you to the internet?',NULL,'Explicit','Identify the internet connections in scope and the boundary devices (firewalls, routers) protecting them.','The boundary is the first defence; every connection needs one.','IT','Security','INFO'),
('CEF:A7','A Organisation and scope',70,'A7','Responsibility and managed services','Who is responsible for each control area, including any managed service providers?','Who looks after your IT: your own staff, a supplier, or both?',NULL,'Implied','Name who runs each control, including suppliers, so the organisation can answer for all of them.','Outsourced IT is still the organisation''s responsibility.','Executive','Executive','INFO'),
-- B. Firewalls
('CEF:B1','B Firewalls',110,'B1','A firewall on every connection','Is every in-scope device protected by a correctly configured firewall, at the boundary or on the device?','Is everything that touches the internet behind a firewall?',NULL,'Explicit','Protect every in-scope device with a boundary firewall or a software firewall on the device, configured as below.','Firewalls block most unrequested connections from the internet.','IT','Security','YN'),
('CEF:B2','B Firewalls',120,'B2','Firewall default passwords','Have default administrative passwords on firewalls and routers been changed to strong, unique ones?','Have you changed the factory passwords on your firewall and router?',NULL,'Explicit','Replace default admin passwords on boundary devices with strong, unique passwords.','Default passwords are published and tried first by attackers.','IT','Security','YN'),
('CEF:B3','B Firewalls',130,'B3','Firewall admin interface','Is the firewall''s admin interface unreachable from the internet, or protected by MFA or an allow list of trusted addresses?','Can someone on the internet reach the page that manages your firewall?',NULL,'Explicit','Block internet access to the firewall admin interface unless it is needed, and then protect it with MFA or an IP allow list.','An exposed admin page lets an attacker take over the boundary itself.','IT','Security','YN'),
('CEF:B4','B Firewalls',140,'B4','Inbound rules approved','Are inbound firewall rules approved, documented with a business reason, and removed when no longer needed?','Is there a written reason for every opening in your firewall?','Upload the firewall rule export; we check each inbound rule.','Explicit','Allow inbound connections only when there is an approved, documented business need, and remove rules that are no longer needed.','Every undocumented opening is a possible way in.','IT','Security','YN'),
('CEF:B5','B Firewalls',150,'B5','Blocked by default','Are unauthenticated inbound connections blocked by default?','Does your firewall block anything you have not explicitly allowed?',NULL,'Explicit','Set the firewall to block unauthenticated inbound connections unless a rule allows them.','Default-deny means mistakes fail safe.','IT','Security','YN'),
('CEF:B6','B Firewalls',160,'B6','Firewalls on devices away from the office','Do devices used on untrusted networks (home, public wifi) have their software firewall switched on?','Is the firewall on laptops switched on when people work away from the office?',NULL,'Explicit','Enable the software firewall on devices that connect to untrusted networks.','Home and public networks offer no boundary protection.','IT','Security','YN'),
-- C. Secure configuration
('CEF:C1','C Secure configuration',210,'C1','Unneeded accounts removed','Have unnecessary user accounts (guest, default and unused accounts) been removed or disabled?','Have you removed accounts nobody needs?',NULL,'Explicit','Remove or disable user accounts that are not needed, including guest and default accounts.','Unused accounts are easy to misuse unnoticed.','IT','Security','YN'),
('CEF:C2','C Secure configuration',220,'C2','Default passwords changed','Have default or guessable passwords been changed on all devices and software?','Have you changed the passwords that came with your devices and software?',NULL,'Explicit','Change default or easily guessed passwords on every device and piece of software.','Default credentials are the first thing attackers try.','IT','Security','YN'),
('CEF:C3','C Secure configuration',230,'C3','Unneeded software removed','Has unnecessary software (applications, utilities, services) been removed or disabled?','Have you removed software you do not use?',NULL,'Explicit','Remove or disable software and services that are not needed.','Every program is something that may need patching or be exploited.','IT','Security','YN'),
('CEF:C4','C Secure configuration',240,'C4','Auto-run disabled','Is auto-run disabled, so files and media cannot run without the user''s authorisation?','Have you stopped files running by themselves from USB sticks and downloads?',NULL,'Explicit','Disable auto-run and auto-play so nothing executes without the user choosing to run it.','Auto-run is a classic way for malware to spread.','IT','Security','YN'),
('CEF:C5','C Secure configuration',250,'C5','Sign in before access','Must users authenticate before they can reach organisational data or services?','Do people have to sign in before they can see your data?',NULL,'Explicit','Require users to authenticate before accessing organisational data or services.','Unauthenticated access gives data to anyone who finds it.','IT','Security','YN'),
('CEF:C6','C Secure configuration',260,'C6','Device locking','Are devices locked when unattended, needing a PIN, password or biometric to unlock?','Does a computer or phone lock itself when nobody is using it?','Upload a device configuration report (screen lock, auto-run, default accounts, lockout).','Explicit','Lock devices when idle, with a credential to unlock; use device locking and throttling or lockout against guessing.','An unlocked unattended device gives anyone the user''s access.','IT','Security','YN'),
('CEF:C7','C Secure configuration',270,'C7','Protection against password guessing','Are devices protected against brute-force guessing, by throttling or locking out after repeated failures?','Does a device lock people out after too many wrong passwords?',NULL,'Explicit','Limit guessing with throttling (rate limiting) or a lockout after no more than 10 failed attempts.','Without limits, short PINs and passwords are guessed quickly.','IT','Security','YN'),
-- D. Security update management
('CEF:D1','D Security update management',310,'D1','Licensed and supported software','Is all software in scope licensed and supported by its vendor with security updates?','Is all your software still getting security updates?','Upload an installed software report.','Explicit','Use only software that is licensed and still supported with security updates.','Unsupported software stays vulnerable for ever.','IT','Security','YN'),
('CEF:D2','D Security update management',320,'D2','Automatic updates','Are automatic updates switched on wherever they are available?','Do your devices install updates by themselves?',NULL,'Explicit','Turn on automatic updates where possible.','Automatic updates close weaknesses without waiting for someone to act.','IT','Security','YN'),
('CEF:D3','D Security update management',330,'D3','Critical updates within 14 days','Are critical and high-risk security updates installed within 14 days of release?','How quickly do you install urgent security updates?','Upload an update compliance report; we measure each update''s time to install.','Explicit','Install updates rated critical or high risk (or with no rating given) within 14 days of release.','Attackers exploit published weaknesses within days.','IT','Security','YN'),
('CEF:D4','D Security update management',340,'D4','Unsupported software removed or isolated','Is unsupported software removed, or moved out of scope into a separate network with no internet access?','What happens to software that no longer gets updates?',NULL,'Explicit','Remove unsupported software, or segregate it out of scope so it cannot reach the internet.','Isolating what cannot be patched limits the damage it can cause.','IT','Security','YN'),
-- E. User access control
('CEF:E1','E User access control',410,'E1','Account creation and approval','Is there a process for creating and approving user accounts?','How do you decide who gets an account?','Upload the procedure for creating, approving and removing accounts.','Explicit','Have a process to create, approve and review user accounts.','A process makes sure each account is needed and known.','IT','Security','YN'),
('CEF:E2','E User access control',420,'E2','Individual accounts','Does each user have their own account, with shared accounts limited and controlled?','Does everyone sign in with their own account?',NULL,'Explicit','Give users individual accounts and authenticate them before access; control any shared account.','Shared accounts hide who did what.','IT','Security','YN'),
('CEF:E3','E User access control',430,'E3','Admin rights','Are admin rights given only to those who need them, through separate admin accounts?','Who has admin rights, and do they use a separate account for admin work?','Upload a list of admin accounts and roles.','Explicit','Grant admin access only where needed, through separate accounts used only for admin tasks.','Malware run from an everyday admin account takes over the whole device.','IT','Security','YN'),
('CEF:E4','E User access control',440,'E4','Admin accounts not used for email or web','Are admin accounts kept away from email and web browsing?','Do people read email or browse the web while signed in as admin?',NULL,'Explicit','Do not use admin accounts for everyday tasks such as email and web browsing.','Phishing and malicious websites target whoever is signed in.','IT','Security','YN'),
('CEF:E5','E User access control',450,'E5','Leavers and unused accounts','Are leavers'' and unused accounts removed or disabled promptly?','How quickly do you switch off accounts that are no longer used?','Upload a directory user export (Active Directory, Entra ID, Google): we check unused accounts, leavers and password age.','Explicit','Remove or disable accounts promptly when they are no longer needed, including leavers.','Dormant accounts and leavers'' access are a direct route to misuse.','IT','Security','YN'),
('CEF:E6','E User access control',460,'E6','Password rules','Are passwords protected by length (with MFA or not), blocked common passwords, and throttling?','How strong must passwords be?','Upload the password policy and answer the questions about it.','Explicit','Use MFA, or long passwords (at least 12 characters, or 8 with MFA), block common passwords, and limit guessing.','Short or common passwords are cracked in seconds.','IT','Security','YN'),
('CEF:E7','E User access control',470,'E7','Password changes','Are passwords changed when compromise is suspected, rather than on a fixed schedule?','When do people change their passwords?','The scheme does not require regular forced changes: change them when a compromise is known or suspected.','Explicit','Change a password promptly when it is known or suspected to be compromised; do not rely on forced regular changes.','Forced changes lead to weaker, predictable passwords.','IT','Security','YN'),
('CEF:E8','E User access control',480,'E8','Multi-factor authentication','Is MFA used for all cloud services and for admin accounts?','Do people need a second check, such as a code on their phone, to sign in to online services?','Upload the MFA registration report from your identity provider.','Explicit','Enable MFA on every cloud service where it is available, and always for admin accounts.','A second factor stops most account takeovers with stolen passwords.','IT','Security','YN'),
-- F. Malware protection
('CEF:F1','F Malware protection',510,'F1','Anti-malware on every device','Is every in-scope device protected by anti-malware or application allow-listing?','Does every device have anti-virus or only allow approved apps?','Upload the anti-malware console''s device report.','Explicit','Protect every in-scope device with anti-malware software or application allow-listing.','Malware protection stops known malicious software before it runs.','IT','Security','YN'),
('CEF:F2','F Malware protection',520,'F2','Kept up to date and scanning','Is anti-malware kept up to date, scanning files on access?','Is your anti-virus up to date and checking files as they open?',NULL,'Explicit','Keep anti-malware updated in line with the vendor and set it to scan files on access.','Out-of-date protection misses new malware.','IT','Security','YN'),
('CEF:F3','F Malware protection',530,'F3','Web protection','Are websites checked for malicious content, or known bad sites blocked?','Do you block dangerous websites?',NULL,'Explicit','Prevent connections to malicious websites, through the anti-malware product or web filtering.','Many infections start from a visited website.','IT','Security','YN'),
('CEF:F4','F Malware protection',540,'F4','Approved applications only','Are only approved applications installed, from a managed store or an allow list?','Can people install any app they like?',NULL,'Explicit','Allow only approved, signed applications to be installed and run.','Unapproved apps are a common source of malware.','IT','Security','YN'),
-- G. Declaration
('CEF:G1','G Declaration',610,'G1','Senior sign-off','Has a board member or equivalent senior person reviewed and approved the answers?','Has someone senior checked and signed off these answers?',NULL,'Explicit','A senior person (board level or equivalent) confirms the answers are accurate.','Senior sign-off makes leadership accountable for the result.','Executive','Executive','DECL');

-- the answers each set offers
DECLARE @A TABLE (AnsSet varchar(10), K varchar(40), Ord int, Formal nvarchar(200), Plain nvarchar(200), Score decimal(8,2), Risk varchar(20), Cmt bit);
INSERT @A VALUES
('YN','YES',10,'Yes','Yes, fully in place',100,'Low',0),
('YN','PARTLY',20,'Partly','Partly in place (say what is missing)',50,'Medium',1),
('YN','NO',30,'No','Not in place',0,'High',1),
('YN','NA',40,'Not applicable','Not applicable (say why)',NULL,NULL,1),
('INFO','GIVEN',10,'Provided','Here are the details',100,'Low',0),
('INFO','NOTYET',20,'Not yet known','We need to find out',0,'Medium',1),
('DECL','SIGNED',10,'Signed off','A senior person has approved the answers',100,'Low',0),
('DECL','NOTYET',20,'Not yet','Not signed off yet',0,'High',1);

-- what an answer asks for next (Type: Date | Upload | Choice | Text | TextLong | Number | Link)
DECLARE @D TABLE (QK varchar(40), AK varchar(40), DK varchar(40), Ord int, Prompt nvarchar(500), Name nvarchar(100), Type varchar(20), Req bit, Help nvarchar(1000), Opts nvarchar(1000));
INSERT @D VALUES
('CEF:A1','GIVEN','ORG_NAME',10,'Legal name and registration number','Organisation',  'Text',1,NULL,NULL),
('CEF:A1','GIVEN','ORG_SIZE',20,'Number of employees','Employees','Number',1,NULL,NULL),
('CEF:A1','GIVEN','ORG_SECTOR',30,'Sector','Sector','Text',0,NULL,NULL),
('CEF:A1','GIVEN','ORG_CONTACT',40,'Main contact for the assessment (name, role, email)','Contact','Text',1,NULL,NULL),
('CEF:A2','GIVEN','SCOPE_WHOLE',10,'What is in scope?','Scope','Choice',1,NULL,'The whole organisation|Part of the organisation'),
('CEF:A2','GIVEN','SCOPE_DESC',20,'Describe the part in scope and how it is separated (if not the whole organisation)','Scope description','TextLong',0,NULL,NULL),
('CEF:A3','GIVEN','LOCATIONS',10,'Locations in scope','Locations','TextLong',1,NULL,NULL),
('CEF:A3','GIVEN','REMOTE_N',20,'How many people work from home or remotely?','Remote workers','Number',1,NULL,NULL),
('CEF:A4','YES','DD_DEV',10,'Data date of the device inventory','Device inventory date','Date',1,'The date the export was taken: device ages and support are measured to it.',NULL),
('CEF:A4','YES','UP_DEV',20,'Upload the device inventory','Device inventory','Upload',1,'An export from Intune, Jamf, Google admin or your asset register: one row per device.',NULL),
('CEF:A4','YES','BYOD',30,'Do personal devices (bring your own) access organisational data?','Personal devices','Choice',1,'If yes, they are in scope.','Yes|No'),
('CEF:A5','GIVEN','CLOUD_LIST',10,'List the cloud services you use','Cloud services','TextLong',1,'For example Microsoft 365, Google Workspace, Xero, Salesforce, AWS.',NULL),
('CEF:A6','GIVEN','NET_LIST',10,'List the internet connections and the firewalls or routers protecting them','Network equipment','TextLong',1,NULL,NULL),
('CEF:A7','GIVEN','MSP_LIST',10,'Who runs each control area (staff or supplier)?','Responsibilities','TextLong',1,NULL,NULL),
('CEF:B4','YES','FW_REVIEWDAYS',10,'Firewall rules are reviewed at least every (days)','Rule review period','Number',1,'For example 90, 180 or 365. Rules not reviewed within this are flagged.',NULL),
('CEF:B4','YES','DD_FW',20,'Data date of the firewall rule export','Firewall export date','Date',1,NULL,NULL),
('CEF:B4','YES','UP_FW',30,'Upload the firewall rule export','Firewall rules','Upload',1,'One row per rule, from each boundary firewall.',NULL),
('CEF:C6','YES','CFG_LOCKMINS',10,'Devices lock after how many idle minutes (at most)?','Screen lock minutes','Number',1,NULL,NULL),
('CEF:C6','YES','DD_CFG',20,'Data date of the device configuration report','Configuration report date','Date',1,NULL,NULL),
('CEF:C6','YES','UP_CFG',30,'Upload the device configuration report','Device configuration','Upload',1,'From Intune, Group Policy results or your management tool: screen lock, auto-run, default accounts, lockout.',NULL),
('CEF:D1','YES','DD_SW',10,'Data date of the installed software report','Software report date','Date',1,NULL,NULL),
('CEF:D1','YES','UP_SW',20,'Upload the installed software report','Installed software','Upload',1,'One row per device and product, with version and end of support where known.',NULL),
('CEF:D3','YES','UPD_DAYS',10,'Critical and high updates are installed within (days)','Update deadline','Number',1,'The scheme allows at most 14 days.',NULL),
('CEF:D3','YES','DD_UPD',20,'Data date of the update compliance report','Update report date','Date',1,NULL,NULL),
('CEF:D3','YES','UP_UPD',30,'Upload the update compliance report','Update compliance','Upload',1,'From Intune, WSUS or your patching tool: one row per device and update.',NULL),
('CEF:E1','YES','POL_ACCOUNTS',10,'Upload the account creation and removal procedure','Account procedure','Upload',1,NULL,NULL),
('CEF:E3','YES','DD_ADM',10,'Data date of the admin account list','Admin list date','Date',1,NULL,NULL),
('CEF:E3','YES','UP_ADM',20,'Upload the list of admin accounts and roles','Admin accounts','Upload',1,'Members of admin groups and roles (Domain Admins, Global Administrator, local admins).',NULL),
('CEF:E5','YES','DIR_UNUSEDDAYS',10,'Accounts unused for how many days are disabled?','Unused account days','Number',1,'For example 45.',NULL),
('CEF:E5','YES','DIR_PWDDAYS',20,'Password age allowed for accounts without MFA (days)','Password age without MFA','Number',1,'Accounts with MFA are not checked for password age (the scheme does not require forced changes).',NULL),
('CEF:E5','YES','DD_DIR',30,'Data date of the directory export','Directory export date','Date',1,NULL,NULL),
('CEF:E5','YES','UP_DIR',40,'Upload the directory user export','Directory users','Upload',1,'From Active Directory, Entra ID or Google: one row per account. Add the leave date from HR where you have it.',NULL),
('CEF:E6','YES','POL_PWD',10,'Upload the password policy','Password policy','Upload',1,NULL,NULL),
('CEF:E6','YES','PWD_MINLEN',20,'Minimum password length','Minimum length','Number',1,'At least 12, or at least 8 with MFA.',NULL),
('CEF:E6','YES','PWD_BLOCKED',30,'Are common or breached passwords blocked?','Blocked passwords','Choice',1,NULL,'Yes, automatically|Yes, by policy only|No'),
('CEF:E6','YES','PWD_GUESS',40,'How is password guessing limited?','Guessing protection','Choice',1,NULL,'Lockout after 10 or fewer attempts|Throttling|MFA|None'),
('CEF:E7','YES','PWD_CHANGE',10,'When must passwords be changed?','Password changes','Choice',1,NULL,'Only when compromise is known or suspected|On a fixed schedule as well|Never'),
('CEF:E8','YES','DD_MFA',10,'Data date of the MFA registration report','MFA report date','Date',1,NULL,NULL),
('CEF:E8','YES','UP_MFA',20,'Upload the MFA registration report','MFA registration','Upload',1,'From Entra ID, Google or your identity provider: one row per account and service.',NULL),
('CEF:F1','YES','AV_PRODUCT_Q',10,'Which anti-malware product(s) protect your devices?','Anti-malware product','Text',1,NULL,NULL),
('CEF:F1','YES','DD_AV',20,'Data date of the anti-malware report','Anti-malware report date','Date',1,NULL,NULL),
('CEF:F1','YES','UP_AV',30,'Upload the anti-malware device report','Anti-malware status','Upload',1,'From Defender, Intune or your anti-malware console: one row per device.',NULL),
('CEF:G1','SIGNED','SIGN_NAME',10,'Name and role of the person who signed off','Signed off by','Text',1,NULL,NULL),
('CEF:G1','SIGNED','SIGN_DATE',20,'Date signed off','Sign-off date','Date',1,NULL,NULL);

---------------------------------------------------------------------------------------------- the rules on the reports
-- Kind: Field | Calculation | Check | Score. Mand: a field that can never be excluded. RV: risk value of a failed row (when the check has no lines)
DECLARE @R TABLE (DK varchar(40), K varchar(40), Ord int, Kind varchar(20), Name nvarchar(100), Descr nvarchar(1000), Ref varchar(20), RType varchar(20),
                  MaxLen int, Mode varchar(20), Expr nvarchar(max), Act varchar(20), Risk varchar(20), Msg nvarchar(500), Mand bit, AllowEmpty bit);
INSERT @R VALUES
-- device inventory (A4)
('UP_DEV','DEV_NAME',1010,'Field','Device name','The device''s name or asset tag','A4','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DEV','DEV_TYPE',1020,'Field','Device type','Laptop, Desktop, Server, Phone, Tablet, Thin client','A4','Text',50,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DEV','DEV_OS',1030,'Field','Operating system','e.g. Windows 11, macOS, iOS, Android','A4','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DEV','DEV_OSVER',1040,'Field','OS version','The version or build','A4','Text',50,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DEV','DEV_EOS',1050,'Field','End of support','When the vendor stops security updates for this version (blank if unknown)','A4','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_DEV','DEV_LASTSEEN',1060,'Field','Last seen','When the device last checked in','A4','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_DEV','DEV_OWNER',1070,'Field','Owner','Who the device belongs to','A4','Text',100,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_DEV','DEV_UNSEEN',1110,'Calculation','Days since seen','Data date - Last seen','A4','WholeNumber',NULL,'Advanced','datediff(day, {R:DEV_LASTSEEN}, {A:DD_DEV})',NULL,NULL,NULL,0,0),
('UP_DEV','CHK_DEV_UNSUP',1210,'Check','Unsupported operating system','The operating system is past its end of support','A4',NULL,NULL,'Simple',NULL,'Warn','Critical','Operating system no longer supported',0,0),
('UP_DEV','CHK_DEV_UNSEEN',1220,'Check','Device not seen for 30 days','Listed but not checked in for over 30 days: lost, retired or unmanaged?','A4',NULL,NULL,'Simple',NULL,'Warn','Low','Not seen for over 30 days',0,0),
('UP_DEV','CHK_DEV_OWNER',1230,'Check','Device without an owner','Nobody is recorded as responsible for the device','A4',NULL,NULL,'Simple',NULL,'Warn','Low','No owner recorded',0,0),
('UP_DEV','RISK_DEV',1900,'Score','Device inventory risk','The highest risk value of the failed rows, in bands','A4','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- firewall rules (B4)
('UP_FW','FW_RULE',2010,'Field','Rule name','The rule''s name or number','B4','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_FW','FW_DIR',2020,'Field','Direction','Inbound or Outbound','B4','Text',20,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_FW','FW_SRC',2030,'Field','Source','Where traffic comes from (Any, an address or range)','B4','Text',200,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_FW','FW_PORT',2040,'Field','Port or service','e.g. 443, RDP, SSH','B4','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_FW','FW_ACTION',2050,'Field','Action','Allow or Deny','B4','Text',20,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_FW','FW_ADMIN',2060,'Field','Admin service','Yes when the rule reaches an admin interface (firewall, RDP, SSH, management pages)','B4','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_FW','FW_REASON',2070,'Field','Business reason','Why the rule exists','B4','Text',500,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_FW','FW_REVIEWED',2080,'Field','Last reviewed','When the rule was last reviewed','B4','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_FW','FW_FINDING',2110,'Calculation','Inbound finding','What is wrong with an inbound allow rule, if anything','B4','Text',50,'Advanced',
   'case when {R:FW_DIR} = ''Inbound'' and {R:FW_ACTION} = ''Allow'' and {R:FW_ADMIN} = 1 and {R:FW_SRC} in (''Any'', ''*'', ''0.0.0.0/0'') then ''Admin open to the internet'' when {R:FW_DIR} = ''Inbound'' and {R:FW_ACTION} = ''Allow'' and nullif({R:FW_REASON}, '''') is null then ''No business reason'' end',NULL,NULL,NULL,0,0),
('UP_FW','FW_REVIEWAGE',2120,'Calculation','Days since review','Data date - Last reviewed','B4','WholeNumber',NULL,'Advanced','datediff(day, {R:FW_REVIEWED}, {A:DD_FW})',NULL,NULL,NULL,0,0),
('UP_FW','CHK_FW_INBOUND',2210,'Check','Inbound rule opens a risk','An inbound allow rule exposes an admin interface to the internet, or has no business reason','B4',NULL,NULL,'Simple',NULL,'Warn','High','Inbound rule needs attention',0,0),
('UP_FW','CHK_FW_REVIEW',2220,'Check','Rule not reviewed in time','Not reviewed within the organisation''s review period','B4',NULL,NULL,'Simple',NULL,'Warn','Low','Rule overdue for review',0,0),
('UP_FW','RISK_FW',2900,'Score','Firewall rules risk','The highest risk value of the failed rows, in bands','B4','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- device configuration (C6)
('UP_CFG','CFG_DEV',3010,'Field','Device name','The device''s name or asset tag','C6','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_CFG','CFG_LOCK',3020,'Field','Screen lock minutes','Idle minutes before the device locks (blank: never)','C6','WholeNumber',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_CFG','CFG_AUTORUN',3030,'Field','Auto-run enabled','Yes when auto-run or auto-play is on','C6','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_CFG','CFG_DEFACC',3040,'Field','Default accounts enabled','Yes when guest or default accounts are enabled','C6','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_CFG','CFG_LOCKOUT',3050,'Field','Lockout or throttling','Yes when repeated failed sign-ins are limited','C6','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_CFG','CHK_CFG_LOCK',3210,'Check','Screen lock missing or too slow','No screen lock, or longer than the organisation''s limit','C6',NULL,NULL,'Simple',NULL,'Warn','Medium','Screen lock missing or too slow',0,0),
('UP_CFG','CHK_CFG_AUTORUN',3220,'Check','Auto-run enabled','Auto-run or auto-play is switched on','C6',NULL,NULL,'Simple',NULL,'Warn','Medium','Auto-run enabled',0,0),
('UP_CFG','CHK_CFG_DEFACC',3230,'Check','Default accounts enabled','Guest or default accounts are enabled','C6',NULL,NULL,'Simple',NULL,'Warn','Medium','Default accounts enabled',0,0),
('UP_CFG','CHK_CFG_LOCKOUT',3240,'Check','No protection against guessing','Failed sign-ins are not limited','C6',NULL,NULL,'Simple',NULL,'Warn','Medium','No lockout or throttling',0,0),
('UP_CFG','RISK_CFG',3900,'Score','Device configuration risk','The highest risk value of the failed rows, in bands','C6','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- installed software (D1)
('UP_SW','SW_DEV',4010,'Field','Device name','Where the software is installed','D1','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_SW','SW_NAME',4020,'Field','Software','The product name','D1','Text',200,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_SW','SW_VER',4030,'Field','Version','The installed version','D1','Text',50,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_SW','SW_LICENSED',4040,'Field','Licensed','Yes when the software is properly licensed','D1','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_SW','SW_EOS',4050,'Field','End of support','When security updates stop (blank if unknown)','D1','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_SW','CHK_SW_UNSUP',4210,'Check','Unsupported software','Past its end of support','D1',NULL,NULL,'Simple',NULL,'Warn','Critical','Software no longer supported',0,0),
('UP_SW','CHK_SW_LICENCE',4220,'Check','Unlicensed software','Not licensed','D1',NULL,NULL,'Simple',NULL,'Warn','Medium','Software not licensed',0,0),
('UP_SW','RISK_SW',4900,'Score','Installed software risk','The highest risk value of the failed rows, in bands','D1','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- update compliance (D3)
('UP_UPD','UPD_DEV',5010,'Field','Device name','The device the update applies to','D3','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_UPD','UPD_NAME',5020,'Field','Update','The update''s name or KB number','D3','Text',200,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_UPD','UPD_SEV',5030,'Field','Severity','Critical, High, Medium or Low (blank: treated as Critical)','D3','Text',20,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_UPD','UPD_RELEASED',5040,'Field','Released','When the vendor released the update','D3','Date',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_UPD','UPD_INSTALLED',5050,'Field','Installed','When it was installed (blank: not yet)','D3','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_UPD','UPD_DAYSOUT',5110,'Calculation','Days to install','From release to install, or to the data date if not installed','D3','WholeNumber',NULL,'Advanced','datediff(day, {R:UPD_RELEASED}, coalesce({R:UPD_INSTALLED}, {A:DD_UPD}))',NULL,NULL,NULL,0,0),
('UP_UPD','UPD_LATE',5120,'Calculation','Late update','The severity of an update installed late (critical or high past the deadline, others past 30 days)','D3','Text',20,'Advanced',
   'case when isnull(nullif({R:UPD_SEV}, ''''), ''Critical'') in (''Critical'', ''High'') and {R:UPD_DAYSOUT} > {A:UPD_DAYS} then isnull(nullif({R:UPD_SEV}, ''''), ''Critical'') when {R:UPD_DAYSOUT} > 30 then ''Other'' end',NULL,NULL,NULL,0,0),
('UP_UPD','CHK_UPD_LATE',5210,'Check','Update installed late','Not installed within the deadline','D3',NULL,NULL,'Simple',NULL,'Warn','High','Update late',0,0),
('UP_UPD','RISK_UPD',5900,'Score','Update compliance risk','The highest risk value of the failed rows, in bands','D3','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- admin accounts (E3)
('UP_ADM','ADM_USER',6010,'Field','User name','The admin account','E3','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_ADM','ADM_ROLE',6020,'Field','Admin role or group','e.g. Domain Admins, Global Administrator, local admin','E3','Text',200,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_ADM','ADM_SEPARATE',6030,'Field','Separate admin account','Yes when it is used only for admin work','E3','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_ADM','ADM_MAILBOX',6040,'Field','Email or web access','Yes when the account has a mailbox or browses the web','E3','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_ADM','ADM_MFA',6050,'Field','MFA enforced','Yes when MFA is required to sign in','E3','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_ADM','ADM_APPROVED',6060,'Field','Approved by','Who approved the admin rights','E3','Text',100,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_ADM','CHK_ADM_MAIL',6210,'Check','Admin account with email or web','An admin account can read email or browse the web','E3',NULL,NULL,'Simple',NULL,'Warn','Critical','Admin account used for email or web',0,0),
('UP_ADM','CHK_ADM_MFA',6220,'Check','Admin without MFA','MFA is not enforced on an admin account','E3',NULL,NULL,'Simple',NULL,'Warn','Critical','Admin account without MFA',0,0),
('UP_ADM','CHK_ADM_EVERYDAY',6230,'Check','Admin rights on an everyday account','Admin rights held by the account used for daily work','E3',NULL,NULL,'Simple',NULL,'Warn','High','Admin rights on an everyday account',0,0),
('UP_ADM','CHK_ADM_APPROVAL',6240,'Check','Admin rights not approved','No approval recorded','E3',NULL,NULL,'Simple',NULL,'Warn','Low','No approval recorded',0,0),
('UP_ADM','RISK_ADM',6900,'Score','Admin accounts risk','The highest risk value of the failed rows, in bands','E3','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- directory accounts (E5)
('UP_DIR','DIR_USER',7010,'Field','User name','The account''s sign-in name','E5','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DIR','DIR_TYPE',7020,'Field','Account type','User, Service or Admin','E5','Text',20,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DIR','DIR_ENABLED',7030,'Field','Enabled','Yes when the account can sign in','E5','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DIR','DIR_LASTSIGNIN',7040,'Field','Last sign-in','When the account last signed in','E5','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_DIR','DIR_PWDSET',7050,'Field','Password last changed','When the password was last set','E5','Date',NULL,NULL,NULL,NULL,NULL,NULL,1,1),
('UP_DIR','DIR_MFA',7060,'Field','MFA enforced','Yes when MFA is required to sign in','E5','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_DIR','DIR_LEFT',7070,'Field','Leave date','From HR, when the person left (blank if still here)','E5','Date',NULL,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_DIR','DIR_UNUSED',7110,'Calculation','Days unused','Data date - Last sign-in (or password change when never signed in)','E5','WholeNumber',NULL,'Advanced','datediff(day, coalesce({R:DIR_LASTSIGNIN}, {R:DIR_PWDSET}), {A:DD_DIR})',NULL,NULL,NULL,0,0),
('UP_DIR','DIR_PWDAGE',7120,'Calculation','Password age','Data date - Password last changed','E5','WholeNumber',NULL,'Advanced','datediff(day, {R:DIR_PWDSET}, {A:DD_DIR})',NULL,NULL,NULL,0,0),
('UP_DIR','DIR_STALEPWD',7130,'Calculation','Old password without MFA','The account type when an enabled account without MFA has a password older than allowed','E5','Text',20,'Advanced',
   'case when {R:DIR_ENABLED} = 1 and {R:DIR_MFA} = 0 and {R:DIR_PWDAGE} > {A:DIR_PWDDAYS} then {R:DIR_TYPE} end',NULL,NULL,NULL,0,0),
('UP_DIR','DIR_DORMANT',7140,'Calculation','Dormant account','The account type when an enabled account is unused for longer than allowed','E5','Text',20,'Advanced',
   'case when {R:DIR_ENABLED} = 1 and {R:DIR_UNUSED} > {A:DIR_UNUSEDDAYS} then {R:DIR_TYPE} end',NULL,NULL,NULL,0,0),
('UP_DIR','DIR_LEAVER',7150,'Calculation','Leaver finding','Signed in after leaving, or still enabled 2 days after leaving','E5','Text',30,'Advanced',
   'case when {R:DIR_LEFT} is null then null when {R:DIR_LASTSIGNIN} > {R:DIR_LEFT} then ''Signed in after leaving'' when {R:DIR_ENABLED} = 1 and datediff(day, {R:DIR_LEFT}, {A:DD_DIR}) > 2 then ''Still enabled'' end',NULL,NULL,NULL,0,0),
('UP_DIR','CHK_DIR_PWD',7210,'Check','Password older than allowed, no MFA','An account without MFA has a password older than the organisation allows','E5',NULL,NULL,'Simple',NULL,'Warn','High','Old password on an account without MFA',0,0),
('UP_DIR','CHK_DIR_DORMANT',7220,'Check','Unused account still enabled','Enabled but not used for longer than allowed','E5',NULL,NULL,'Simple',NULL,'Warn','Medium','Unused account still enabled',0,0),
('UP_DIR','CHK_DIR_LEAVER',7230,'Check','Leaver account','A leaver''s account is still enabled, or was used after they left','E5',NULL,NULL,'Simple',NULL,'Warn','Critical','Leaver account',0,0),
('UP_DIR','RISK_DIR',7900,'Score','Directory accounts risk','The highest risk value of the failed rows, in bands','E5','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- MFA registration (E8)
('UP_MFA','MFA_USER',8010,'Field','User name','The account','E8','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_MFA','MFA_TYPE',8020,'Field','Account type','User, Service or Admin','E8','Text',20,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_MFA','MFA_SERVICE',8030,'Field','Service','The cloud service, e.g. Microsoft 365','E8','Text',100,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_MFA','MFA_REG',8040,'Field','Registered','Yes when a second factor is registered','E8','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_MFA','MFA_ENF',8050,'Field','Enforced','Yes when MFA is required by policy','E8','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_MFA','MFA_METHOD',8060,'Field','Methods','e.g. App, Key, SMS','E8','Text',100,NULL,NULL,NULL,NULL,NULL,0,1),
('UP_MFA','MFA_GAP',8110,'Calculation','Without MFA','The account type when MFA is not registered or not enforced','E8','Text',20,'Advanced','case when {R:MFA_REG} = 0 or {R:MFA_ENF} = 0 then {R:MFA_TYPE} end',NULL,NULL,NULL,0,0),
('UP_MFA','CHK_MFA_GAP',8210,'Check','Account without MFA','MFA is not registered or not enforced','E8',NULL,NULL,'Simple',NULL,'Warn','High','Account without MFA',0,0),
('UP_MFA','CHK_MFA_SMS',8220,'Check','SMS as the only method','A text message is the weakest second factor','E8',NULL,NULL,'Simple',NULL,'Warn','Low','SMS is the only second factor',0,0),
('UP_MFA','RISK_MFA',8900,'Score','MFA risk','The highest risk value of the failed rows, in bands','E8','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0),
-- anti-malware (F1)
('UP_AV','AV_DEV',9010,'Field','Device name','The protected device','F1','Text',100,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_AV','AV_ON',9020,'Field','Protection on','Yes when anti-malware protection is running','F1','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_AV','AV_REALTIME',9030,'Field','Scans on access','Yes when files are scanned as they are opened','F1','YesNo',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_AV','AV_DEFS',9040,'Field','Definitions date','When the definitions were last updated','F1','Date',NULL,NULL,NULL,NULL,NULL,NULL,1,0),
('UP_AV','AV_DEFAGE',9110,'Calculation','Definitions age','Data date - Definitions date','F1','WholeNumber',NULL,'Advanced','datediff(day, {R:AV_DEFS}, {A:DD_AV})',NULL,NULL,NULL,0,0),
('UP_AV','CHK_AV_OFF',9210,'Check','Protection off','Anti-malware is not running','F1',NULL,NULL,'Simple',NULL,'Warn','Critical','Anti-malware off',0,0),
('UP_AV','CHK_AV_REALTIME',9220,'Check','Not scanning on access','Files are not scanned as they open','F1',NULL,NULL,'Simple',NULL,'Warn','High','Not scanning on access',0,0),
('UP_AV','CHK_AV_DEFS',9230,'Check','Definitions out of date','Definitions more than 7 days old','F1',NULL,NULL,'Simple',NULL,'Warn','Medium','Definitions out of date',0,0),
('UP_AV','RISK_AV',9900,'Score','Anti-malware risk','The highest risk value of the failed rows, in bands','F1','Text',NULL,'Simple',NULL,NULL,NULL,NULL,0,0);

-- the lines of the simple rules (first match wins). RV: the risk value of a row matching the line
DECLARE @L TABLE (K varchar(40), Ord int, FieldRef varchar(60), Op varchar(20), V1 nvarchar(500), V2 nvarchar(500), ValueRef varchar(60), Label nvarchar(100), RV int, Risk varchar(20));
INSERT @L VALUES
('CHK_DEV_UNSUP',10,'{R:DEV_EOS}','lt',NULL,NULL,'{A:DD_DEV}',NULL,100,'Critical'),
('CHK_DEV_UNSEEN',10,'{R:DEV_UNSEEN}','gt','30',NULL,NULL,NULL,40,'Low'),
('CHK_DEV_OWNER',10,'{R:DEV_OWNER}','empty',NULL,NULL,NULL,NULL,40,'Low'),
('CHK_FW_INBOUND',10,'{R:FW_FINDING}','eq','Admin open to the internet',NULL,NULL,NULL,100,'Critical'),
('CHK_FW_INBOUND',20,'{R:FW_FINDING}','eq','No business reason',NULL,NULL,NULL,80,'High'),
('CHK_FW_REVIEW',10,'{R:FW_REVIEWED}','empty',NULL,NULL,NULL,NULL,40,'Low'),
('CHK_FW_REVIEW',20,'{R:FW_REVIEWAGE}','gt',NULL,NULL,'{A:FW_REVIEWDAYS}',NULL,40,'Low'),
('CHK_CFG_LOCK',10,'{R:CFG_LOCK}','empty',NULL,NULL,NULL,NULL,60,'Medium'),
('CHK_CFG_LOCK',20,'{R:CFG_LOCK}','gt',NULL,NULL,'{A:CFG_LOCKMINS}',NULL,40,'Low'),
('CHK_CFG_AUTORUN',10,'{R:CFG_AUTORUN}','eq','1',NULL,NULL,NULL,60,'Medium'),
('CHK_CFG_DEFACC',10,'{R:CFG_DEFACC}','eq','1',NULL,NULL,NULL,60,'Medium'),
('CHK_CFG_LOCKOUT',10,'{R:CFG_LOCKOUT}','eq','0',NULL,NULL,NULL,60,'Medium'),
('CHK_SW_UNSUP',10,'{R:SW_EOS}','lt',NULL,NULL,'{A:DD_SW}',NULL,100,'Critical'),
('CHK_SW_LICENCE',10,'{R:SW_LICENSED}','eq','0',NULL,NULL,NULL,60,'Medium'),
('CHK_UPD_LATE',10,'{R:UPD_LATE}','eq','Critical',NULL,NULL,NULL,100,'Critical'),
('CHK_UPD_LATE',20,'{R:UPD_LATE}','eq','High',NULL,NULL,NULL,80,'High'),
('CHK_UPD_LATE',30,'{R:UPD_LATE}','eq','Other',NULL,NULL,NULL,40,'Low'),
('CHK_ADM_MAIL',10,'{R:ADM_MAILBOX}','eq','1',NULL,NULL,NULL,100,'Critical'),
('CHK_ADM_MFA',10,'{R:ADM_MFA}','eq','0',NULL,NULL,NULL,100,'Critical'),
('CHK_ADM_EVERYDAY',10,'{R:ADM_SEPARATE}','eq','0',NULL,NULL,NULL,80,'High'),
('CHK_ADM_APPROVAL',10,'{R:ADM_APPROVED}','empty',NULL,NULL,NULL,NULL,40,'Low'),
-- Rab, 24 Nov: admin 100, service 80, user 60 (admin first, so an admin service account scores 100)
('CHK_DIR_PWD',10,'{R:DIR_STALEPWD}','eq','Admin',NULL,NULL,NULL,100,'Critical'),
('CHK_DIR_PWD',20,'{R:DIR_STALEPWD}','eq','Service',NULL,NULL,NULL,80,'High'),
('CHK_DIR_PWD',30,'{R:DIR_STALEPWD}','eq','User',NULL,NULL,NULL,60,'Medium'),
('CHK_DIR_DORMANT',10,'{R:DIR_DORMANT}','eq','Admin',NULL,NULL,NULL,100,'Critical'),
('CHK_DIR_DORMANT',20,'{R:DIR_DORMANT}','eq','Service',NULL,NULL,NULL,80,'High'),
('CHK_DIR_DORMANT',30,'{R:DIR_DORMANT}','eq','User',NULL,NULL,NULL,50,'Medium'),
('CHK_DIR_LEAVER',10,'{R:DIR_LEAVER}','eq','Signed in after leaving',NULL,NULL,NULL,100,'Critical'),
('CHK_DIR_LEAVER',20,'{R:DIR_LEAVER}','eq','Still enabled',NULL,NULL,NULL,80,'High'),
('CHK_MFA_GAP',10,'{R:MFA_GAP}','eq','Admin',NULL,NULL,NULL,100,'Critical'),
('CHK_MFA_GAP',20,'{R:MFA_GAP}','eq','User',NULL,NULL,NULL,80,'High'),
('CHK_MFA_GAP',30,'{R:MFA_GAP}','eq','Service',NULL,NULL,NULL,60,'Medium'),
('CHK_MFA_SMS',10,'{R:MFA_METHOD}','eq','SMS',NULL,NULL,NULL,30,'Low'),
('CHK_AV_OFF',10,'{R:AV_ON}','eq','0',NULL,NULL,NULL,100,'Critical'),
('CHK_AV_REALTIME',10,'{R:AV_REALTIME}','eq','0',NULL,NULL,NULL,80,'High'),
('CHK_AV_DEFS',10,'{R:AV_DEFAGE}','gt','7',NULL,NULL,NULL,60,'Medium');
-- each report's risk: the highest risk value of its failed rows ({S:MAXRISK}), in bands
INSERT @L SELECT r.K, b.Ord, '{S:MAXRISK}', b.Op, b.V1, NULL, NULL, b.Label, NULL, b.Risk
FROM   @R r CROSS JOIN (VALUES (10, 'ge', '100', 'Critical', 'Critical'), (20, 'ge', '80', 'High', 'High'), (30, 'ge', '50', 'Medium', 'Medium'),
                               (40, 'otherwise', NULL, 'Low', 'Low')) b (Ord, Op, V1, Label, Risk)
WHERE  r.Kind = 'Score';

---------------------------------------------------------------------------------------------- build it
BEGIN TRAN;
INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
       PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
VALUES (@Active, @Org, @Lib, @Name,
        N'The full Cyber Essentials checklist: scope, the five technical controls and senior sign-off, with the evidence that proves each answer. Nine standard system reports (devices, firewall rules, configuration, software, updates, admin accounts, directory users, MFA, anti-malware) are checked row by row, each failed row carrying a risk value.',
        N'The full Cyber Essentials checklist with evidence: system reports analysed row by row for risk.',
        N'Cyber Essentials', 'Montpellier (2025)', 1, 0, ACE.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Now, @By);
SELECT TOP 1 @P = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;

INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question,
       Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ResponsibleGroup, AccountableGroup, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, q.K, q.Sec, q.Ord, q.Num, q.Title, q.Formal, q.Plain, q.Guidance, ACE.KW('RequirementBasis', q.Basis), q.Req, q.Why, 1, q.R, q.A, 1, '1.0', @Now, @By
FROM   @Q q ORDER BY q.Ord;

INSERT INTO ACE.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Score, RiskLevelID,
       RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, nq.Playbooks_QuestionsID, a.K, a.Ord, a.Formal, a.Plain, a.Score, ACE.KW('RiskLevel', a.Risk), a.Cmt, 1, '1.0', @Now, @By
FROM   @Q q JOIN ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = q.K
JOIN   @A a ON a.AnsSet = q.AnsSet
ORDER  BY q.Ord, a.Ord;

INSERT INTO ACE.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
       HelpText, Options, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, na.Playbooks_AnswersID, d.DK, d.Ord, d.Prompt, d.Name, ACE.KW('ResponseType', d.Type), d.Req, d.Help, d.Opts, 1, '1.0', @Now, @By
FROM   @D d
JOIN   ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = d.QK
JOIN   ACE.Playbooks_Answers na ON na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID AND na.AnswerKey = d.AK
ORDER  BY d.QK, d.Ord;

INSERT INTO ACE.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name, Description, SourceRef,
       RequirementID, AllowEmpty, IsMandatory, ResultTypeID, MaxLength, ModeID, Expression, ActionID, RiskLevelID, Message, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, nd.Playbooks_AnswerDataID, r.K, r.Ord, ACE.KW('RuleKind', r.Kind), r.Name, r.Descr, r.Ref,
       CASE WHEN r.Kind = 'Field' THEN ACE.KW('FieldRequirement', 'Must') END, r.AllowEmpty, r.Mand,
       ACE.KW('ResultType', r.RType), r.MaxLen, ACE.KW('RuleMode', r.Mode), r.Expr, ACE.KW('RuleAction', r.Act), ACE.KW('RiskLevel', r.Risk), r.Msg, 1, '1.0', @Now, @By
FROM   @R r JOIN ACE.Playbooks_AnswerData nd ON nd.PlaybooksID = @P AND nd.DataKey = r.DK
ORDER  BY r.Ord;

INSERT INTO ACE.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1, Value2, ValueRef,
       ResultLabel, RiskLevelID, RiskValue, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, nr.Playbooks_RulesID, l.Ord, l.FieldRef, ACE.KW('Comparison', l.Op), l.V1, l.V2, l.ValueRef, l.Label, ACE.KW('RiskLevel', l.Risk), l.RV, '1.0', @Now, @By
FROM   @L l JOIN ACE.Playbooks_Rules nr ON nr.PlaybooksID = @P AND nr.RuleKey = l.K
ORDER  BY nr.RuleOrder, l.Ord;

EXEC ACE.Notes_Log 'Playbooks', @P, N'Version 1.0 written: the full Cyber Essentials checklist with evidence reports and their rules (risk values per failed row).', NULL, @By;
DECLARE @Msg nvarchar(400) = CONCAT('Cyber Essentials: ', (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P), ' questions, ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Answers WHERE PlaybooksID = @P), ' answers, ', (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData WHERE PlaybooksID = @P), ' answer data, ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Rules WHERE PlaybooksID = @P), ' rules, ', (SELECT COUNT(*) FROM ACE.Playbooks_RuleLines WHERE PlaybooksID = @P), ' rule lines, ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Rules WHERE PlaybooksID = @P AND (RuleKindID IS NULL OR ResultTypeID IS NULL AND ModeID IS NULL AND RuleKindID <> ACE.KW('RuleKind', 'Check'))), ' rule(s) with a missing keyword.');
PRINT @Msg;
COMMIT;

---------------------------------------------------------------------------------------------- published in the Store
DECLARE @Store nvarchar(20), @Client nvarchar(20);
EXEC ACE.Playbook_Manage @inCmd = 'SUBMIT', @inPlaybookID = @P, @inType = 'Configure', @inPrice = 0, @inBy = @By;
SELECT TOP 1 @Store = PlaybooksID FROM ACE.Playbooks WHERE SourcePlaybooksID = @P AND LevelID = ACE.KW('PlaybookLevel', 'Store') ORDER BY ID DESC;
EXEC ACE.Playbook_Manage @inCmd = 'APPROVE', @inPlaybookID = @Store, @inBy = @By;
-- not downloaded by any client: TF-DemoClient has ISO and Cyber Essentials Demo only, The Firm Ltd starts empty
DECLARE cl CURSOR LOCAL FAST_FORWARD FOR SELECT OrganisationsID FROM ACE.Organisations WHERE 1 = 0;
OPEN cl; FETCH cl INTO @Client;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC sp_set_session_context N'ACE.OrgID', @Client;
    EXEC ACE.Playbook_Manage @inCmd = 'DOWNLOAD', @inPlaybookID = @Store, @inBy = @By;
    FETCH cl INTO @Client;
END
CLOSE cl; DEALLOCATE cl;
EXEC sp_set_session_context N'ACE.OrgID', NULL;
SELECT Level = ACE.KWName(LevelID), Organisation = ACE.GETOrganisationID('GETNAME', OrganisationsID), ShortName, Status = ACE.KWName(PublishStatusID),
       Questions = (SELECT COUNT(*) FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID),
       Rules = (SELECT COUNT(*) FROM ACE.Playbooks_Rules r WHERE r.PlaybooksID = p.PlaybooksID)
FROM   ACE.Playbooks p WHERE ShortName = @Name ORDER BY ID;
