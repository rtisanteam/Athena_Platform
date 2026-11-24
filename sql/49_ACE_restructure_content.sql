/*  49_ACE_restructure_content.sql  (Athena-CE: its playbooks in the restructured engine, 24 Nov 2026)

    After 48_ACE_restructure_retire_v2.sql and  build_cfgc.ps1 -Schema ACE:
      1. AthenaCE's three Library playbooks of the version 2 engine (ISO/IEC 27001:2022, Cyber Essentials Readiness
         Check, Risk Register) are rebuilt in ACE-DemoClient's Library on the new tables, from the kept copies
         (Playbooks_v2, Playbooks_Questions_v2, Playbooks_Sections, Playbooks_Answer_Options, Playbooks_Question_RACI):
             a section            -> the question's SectionName ("A.5 Organizational controls")
             a question           -> a question (number, title, formal and plain wording, guidance, impact, risk, RACI groups)
             a choice option      -> an answer with its score and risk (and an Upload when it asked for evidence)
             a number question    -> its Pass / Warn / Fail answers, each asking for the figure (Number)
             a document question  -> Provided (Upload, required) / In draft (Upload) / Not available
             a risk               -> its rating answers, each asking for likelihood, impact (1-5) and the treatment
      2. Each question gets its requirement: the basis (Explicit requirement / Implied requirement / Good practice),
         what it requires and why it matters. Written in our own words: the standards are paraphrased, never quoted.
      3. Each is submitted to AthenaCE's Store (Configure only, free) and published, and downloaded into the Library of
         TF-DemoClient (ISO and Cyber Essentials Demo only; The Firm Ltd starts empty), through Playbook_Manage, so every step is in
         the notes history.
    The version 2 workbooks (and their answers) are not carried over. Skipped if ACE-DemoClient's Library already has them.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'ACE-DemoClient'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active'), @Now datetime = GETDATE(), @By varchar(60) = 'Setup';
IF @Org IS NULL BEGIN RAISERROR('The author organisation ACE-DemoClient was not found.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = ACE.KW('PlaybookLevel', 'Library'))
BEGIN PRINT 'ACE-DemoClient''s Library already has the playbooks.'; RETURN; END

---------------------------------------------------------------------------------------------- 2. the requirements (paraphrased)
DECLARE @Req TABLE (Pb varchar(10), Ref varchar(20), Basis varchar(20), Req nvarchar(1000), Why nvarchar(1000), PRIMARY KEY (Pb, Ref));
INSERT @Req VALUES
-- ISO/IEC 27001:2022, clauses 4-10: every clause is mandatory for certification
('ISO','4.1','Explicit','Work out the internal and external issues that bear on the organisation''s purpose and on what the ISMS must achieve, including climate change where it is relevant.','The ISMS has to fit the real business; issues that are never identified are never managed.'),
('ISO','4.2','Explicit','Identify the parties with an interest in information security, what they need, and which of those needs the ISMS will address.','Customers, regulators and staff set many of the rules the ISMS must meet.'),
('ISO','4.3','Explicit','Set and document the boundaries of the ISMS, taking account of the issues, the interested parties'' needs and the links with other organisations.','A clear scope says what is protected and what an auditor will examine.'),
('ISO','4.4','Explicit','Establish, run, maintain and keep improving an ISMS, including the processes it needs and how they work together.','The standard certifies a working management system, not a set of documents.'),
('ISO','5.1','Explicit','Top management shows it leads the ISMS: it sets direction, provides resources, builds security into business processes and backs the people who run it.','Without visible leadership, security work stalls and is not funded.'),
('ISO','5.2','Explicit','Top management sets an information security policy that suits the organisation, gives a framework for objectives, commits to meeting requirements and improving, and is shared with those who need it.','The policy is the reference point every other control and decision follows.'),
('ISO','5.3','Explicit','Assign and communicate the roles, responsibilities and authority for information security, including who makes sure the ISMS conforms and who reports on its performance.','Unowned tasks are not done; a named owner makes someone accountable.'),
('ISO','6.1.1','Explicit','When planning the ISMS, determine the risks and opportunities to address so it achieves its aims, and plan how to act on them and check the actions work.','Planning around risk keeps effort on what could actually go wrong.'),
('ISO','6.1.2','Explicit','Define and use a repeatable risk assessment process with criteria for accepting risk, that identifies risks, their owners, likelihood and consequences, and keeps the results.','Consistent assessment makes risks comparable and decisions defensible.'),
('ISO','6.1.3','Explicit','Define and use a risk treatment process that chooses how each risk is treated, sets the controls needed, and produces a treatment plan the risk owners approve.','Assessing risks only helps if each one gets a decided, owned response.'),
('ISO','6.1.3.d','Explicit','Produce a Statement of Applicability listing the controls needed, why each is included, whether it is in place, and why any Annex A control is left out.','Auditors use it to check every control was considered and each decision is justified.'),
('ISO','6.2','Explicit','Set measurable information security objectives consistent with the policy, and plan what will be done, by whom, with what resources and by when.','Objectives turn the policy into targets that progress can be measured against.'),
('ISO','6.3','Explicit','Make changes to the ISMS in a planned way.','Unplanned changes can quietly break controls that were working.'),
('ISO','7.1','Explicit','Determine and provide the resources needed to set up, run, maintain and improve the ISMS.','Controls without people, time or budget exist only on paper.'),
('ISO','7.2','Explicit','Decide the competence people need for their security roles, make sure they have it through education, training or experience, and keep evidence of it.','Security depends on the skills of those who run it.'),
('ISO','7.3','Explicit','Make sure people know the security policy, how they contribute, and what happens if they do not follow the requirements.','Most incidents start with someone who did not know what was expected.'),
('ISO','7.4','Explicit','Decide what to communicate about the ISMS, when, to whom and how, inside and outside the organisation.','The right people hear about changes, incidents and expectations at the right time.'),
('ISO','7.5.1','Explicit','Keep the documented information the standard calls for, and whatever else the organisation needs for the ISMS to work.','Records show the ISMS operates as described; auditors rely on them.'),
('ISO','7.5.2','Explicit','When documents are created or updated, identify them properly, use a suitable format, and review and approve them.','People need to know a document is current and approved before they act on it.'),
('ISO','7.5.3','Explicit','Control documented information so it is available where needed and protected, with managed distribution, access, storage, changes, retention and disposal.','Out-of-date or exposed documents lead to mistakes and leaks.'),
('ISO','8.1','Explicit','Plan, carry out and control the processes needed to meet security requirements and the planned actions, including processes, products or services provided by others.','Day-to-day operation is where the plans either happen or do not.'),
('ISO','8.2','Explicit','Carry out risk assessments at planned intervals and when significant changes happen, and keep the results.','Risks change with the business; a stale assessment protects against yesterday''s threats.'),
('ISO','8.3','Explicit','Put the risk treatment plan into effect and keep the results.','A treatment plan reduces risk only when its actions are carried out.'),
('ISO','9.1','Explicit','Decide what to monitor and measure, how, when and by whom, and analyse and evaluate the results to judge how the ISMS is performing.','Without measurement nobody can tell whether security is improving or slipping.'),
('ISO','9.2','Explicit','Run internal audits at planned intervals, under a programme, with objective auditors, to check the ISMS meets the organisation''s and the standard''s requirements; report the results.','Independent checking finds gaps before an external auditor or an attacker does.'),
('ISO','9.3','Explicit','Top management reviews the ISMS at planned intervals, considering set inputs, and records decisions on improvement and any changes needed.','The review keeps leadership informed and the ISMS aligned with the business.'),
('ISO','10.1','Explicit','Keep improving how suitable, adequate and effective the ISMS is.','Threats and the business move on; an ISMS that stands still falls behind.'),
('ISO','10.2','Explicit','When something does not conform, act to control and correct it, find the cause, take action so it does not recur, check the action worked, and keep records.','Fixing causes, not just symptoms, stops the same failure happening again.'),
-- ISO/IEC 27001:2022, Annex A: each control is required unless the Statement of Applicability justifies leaving it out
('ISO','A.5.1','Explicit','Maintain documented, management-approved policies for information security (overall and by topic), communicated to the relevant people and reviewed at planned intervals or when things change.','Policies set the rules everyone follows and the baseline auditors check against.'),
('ISO','A.5.2','Explicit','Define and allocate information security roles and responsibilities to suit the organisation.','People can only carry out duties they know are theirs.'),
('ISO','A.5.3','Explicit','Separate conflicting duties and areas of responsibility.','One person able to do and approve the same task can make or hide errors and fraud.'),
('ISO','A.5.4','Explicit','Management requires everyone to apply security in line with the policies and procedures.','Staff follow what their managers expect and enforce.'),
('ISO','A.5.5','Explicit','Set up and keep contact with the relevant authorities.','In an incident you need to know quickly who to tell and how.'),
('ISO','A.5.6','Explicit','Keep contact with special interest groups, security forums and professional bodies.','Peers and forums share early warnings and practical fixes.'),
('ISO','A.5.7','Explicit','Collect and analyse information about threats to produce threat intelligence.','Knowing current threats lets you defend against them before they arrive.'),
('ISO','A.5.8','Explicit','Build information security into project management.','Security added at the end of a project is costly and often skipped.'),
('ISO','A.5.9','Explicit','Keep an up-to-date inventory of information and associated assets, with owners.','You cannot protect what you do not know you have.'),
('ISO','A.5.10','Explicit','Set, document and apply rules for acceptable use and handling of information and assets.','Clear rules prevent misuse and give a basis for action when they are broken.'),
('ISO','A.5.11','Explicit','Make sure people and outside parties return the organisation''s assets when their employment, contract or agreement changes or ends.','Assets left with leavers are a ready route for data loss.'),
('ISO','A.5.12','Explicit','Classify information by its security needs (confidentiality, integrity, availability and interested parties'' requirements).','Classification tells people how carefully each piece of information must be handled.'),
('ISO','A.5.13','Explicit','Develop and apply procedures for labelling information in line with the classification scheme.','A label shows the handling rules at the point of use.'),
('ISO','A.5.14','Explicit','Have rules, procedures or agreements for transferring information, inside the organisation and with others, for every kind of transfer.','Information is most exposed while it is on the move.'),
('ISO','A.5.15','Explicit','Set and apply rules for physical and logical access to information and assets, based on business and security needs.','Access should follow need, so a mistake or compromise reaches as little as possible.'),
('ISO','A.5.16','Explicit','Manage the full life of identities, from creation to removal.','Every account must belong to someone known; orphaned identities are easy targets.'),
('ISO','A.5.17','Explicit','Control how authentication information (such as passwords) is issued and managed, and tell people how to handle it.','Weak or shared secrets undo every other access control.'),
('ISO','A.5.18','Explicit','Grant, review, change and remove access rights in line with the access control policy.','Rights that are never reviewed build up well beyond what people need.'),
('ISO','A.5.19','Explicit','Define and apply processes to manage the security risks of using suppliers'' products and services.','Suppliers often hold or reach your data, so their weaknesses become yours.'),
('ISO','A.5.20','Explicit','Agree the relevant security requirements with each supplier, by type of relationship.','Contract terms are the lever for holding suppliers to account.'),
('ISO','A.5.21','Explicit','Define and apply processes to manage security risks in the ICT products and services supply chain.','Attacks increasingly come through software and service providers.'),
('ISO','A.5.22','Explicit','Monitor, review, evaluate and manage changes in suppliers'' security practices and service delivery.','A supplier that was secure at signing may not stay so.'),
('ISO','A.5.23','Explicit','Set processes for acquiring, using, managing and leaving cloud services, in line with your security requirements.','Cloud services move responsibilities around; gaps appear where nobody owns them.'),
('ISO','A.5.24','Explicit','Plan and prepare for incident management by defining the processes, roles and responsibilities.','A rehearsed plan makes the response faster and calmer.'),
('ISO','A.5.25','Explicit','Assess security events and decide whether they are to be treated as incidents.','Consistent triage stops real incidents being missed or minor events over-escalated.'),
('ISO','A.5.26','Explicit','Respond to incidents following documented procedures.','A documented response limits damage and keeps evidence intact.'),
('ISO','A.5.27','Explicit','Use what is learned from incidents to strengthen and improve controls.','Each incident is a free lesson in where defences are weak.'),
('ISO','A.5.28','Explicit','Set procedures to identify, collect, acquire and preserve evidence about security events.','Properly kept evidence supports disciplinary, legal and insurance action.'),
('ISO','A.5.29','Explicit','Plan how to keep information security at the right level during a disruption.','Controls are often relaxed in a crisis, just when attackers strike.'),
('ISO','A.5.30','Explicit','Plan, implement, maintain and test ICT readiness to meet business continuity objectives.','The business can only recover as fast as its systems can.'),
('ISO','A.5.31','Explicit','Identify, document and keep up to date the legal, statutory, regulatory and contractual requirements for security, and how they are met.','Breaking these duties brings fines, lost contracts and reputational harm.'),
('ISO','A.5.32','Explicit','Put procedures in place to protect intellectual property rights.','Unlicensed software and misused content expose the organisation to claims.'),
('ISO','A.5.33','Explicit','Protect records from loss, destruction, falsification, unauthorised access and release.','Records must be trustworthy and available for as long as they are needed.'),
('ISO','A.5.34','Explicit','Identify and meet the requirements for privacy and the protection of personal data under the applicable laws, regulations and contracts.','Personal data breaches harm people and carry heavy penalties under data protection law.'),
('ISO','A.5.35','Explicit','Have the approach to information security, and its implementation, reviewed independently at planned intervals or after significant change.','An outside view finds blind spots the team running it cannot see.'),
('ISO','A.5.36','Explicit','Regularly check that the security policies, rules and standards are being followed.','Policies only reduce risk when people actually comply with them.'),
('ISO','A.5.37','Explicit','Document operating procedures for information processing facilities and make them available to those who need them.','Written procedures make operations consistent and recoverable when key people are away.'),
('ISO','A.6.1','Explicit','Carry out background checks on candidates before they join, and periodically where appropriate, in proportion to the role, the information they will reach and the risks.','Screening reduces the chance of trusting the wrong person with sensitive access.'),
('ISO','A.6.2','Explicit','State in employment contracts the personnel''s and the organisation''s responsibilities for information security.','Contractual duties make expectations clear and enforceable.'),
('ISO','A.6.3','Explicit','Give personnel and relevant parties appropriate security awareness, education and training, with regular updates.','People are the first line of defence against phishing and mistakes.'),
('ISO','A.6.4','Explicit','Have a formal, communicated disciplinary process for those who breach the security policy.','A known consequence deters breaches and allows fair, consistent action.'),
('ISO','A.6.5','Explicit','Define, enforce and communicate the security duties that remain after someone leaves or changes role.','Confidentiality duties do not end on the last working day.'),
('ISO','A.6.6','Explicit','Identify, document, review and sign confidentiality or non-disclosure agreements that reflect the need to protect information.','NDAs set clear legal limits on what people may share.'),
('ISO','A.6.7','Explicit','Put security measures in place for people working remotely, to protect information accessed, processed or stored outside the premises.','Homes and public places lack the protections of the office.'),
('ISO','A.6.8','Explicit','Give people a way to report observed or suspected security events promptly through the right channels.','Early reports turn small events into contained incidents rather than breaches.'),
('ISO','A.7.1','Explicit','Define and use security perimeters to protect areas holding information and other associated assets.','Physical barriers stop casual and opportunist access to systems and data.'),
('ISO','A.7.2','Explicit','Protect secure areas with appropriate entry controls and access points.','Only authorised people should be able to walk in.'),
('ISO','A.7.3','Explicit','Design and implement physical security for offices, rooms and facilities.','Sensitive work and equipment need rooms that match their risk.'),
('ISO','A.7.4','Explicit','Continuously monitor premises for unauthorised physical access.','Monitoring detects intrusions and deters them.'),
('ISO','A.7.5','Explicit','Design and implement protection against physical and environmental threats such as natural disasters and deliberate or accidental physical attacks.','Fire, flood and break-ins can destroy information as surely as a cyber attack.'),
('ISO','A.7.6','Explicit','Design and apply security measures for working in secure areas.','Rules inside secure areas stop protected information being exposed by those present.'),
('ISO','A.7.7','Explicit','Define and enforce clear desk rules for papers and removable media, and clear screen rules for information processing facilities.','Unattended papers and screens are an easy source of leaks.'),
('ISO','A.7.8','Explicit','Site equipment securely and protect it.','Well-placed equipment is harder to damage, overlook or tamper with.'),
('ISO','A.7.9','Explicit','Protect assets used off the premises.','Laptops and devices outside the office are easily lost, stolen or overlooked.'),
('ISO','A.7.10','Explicit','Manage storage media through acquisition, use, transport and disposal, in line with the classification scheme and handling rules.','Lost or badly wiped media are a common cause of data breaches.'),
('ISO','A.7.11','Explicit','Protect information processing facilities from power failures and other disruptions caused by failing utilities.','Systems that lose power or cooling lose availability and can lose data.'),
('ISO','A.7.12','Explicit','Protect power, data and supporting cables from interception, interference and damage.','Cabling is an easily overlooked point of attack and failure.'),
('ISO','A.7.13','Explicit','Maintain equipment correctly so information stays available, intact and confidential.','Neglected equipment fails, and careless maintenance can expose data.'),
('ISO','A.7.14','Explicit','Check equipment with storage media before disposal or re-use, so sensitive data and licensed software are removed or securely overwritten.','Disposed devices regularly turn up still holding readable data.'),
('ISO','A.8.1','Explicit','Protect information stored on, processed by or reachable through user endpoint devices.','Laptops and phones are where most users meet the organisation''s data.'),
('ISO','A.8.2','Explicit','Restrict and manage the allocation and use of privileged access rights.','Admin accounts are the prize attackers look for.'),
('ISO','A.8.3','Explicit','Restrict access to information and other associated assets in line with the access control policy.','Limiting access limits the damage any one account can do.'),
('ISO','A.8.4','Explicit','Manage read and write access to source code, development tools and software libraries appropriately.','Tampered code can plant weaknesses in every system built from it.'),
('ISO','A.8.5','Explicit','Implement secure authentication technologies and procedures, based on access restrictions and the access control policy.','Strong authentication stops stolen passwords from being enough.'),
('ISO','A.8.6','Explicit','Monitor and adjust the use of resources in line with current and expected capacity needs.','Running out of capacity causes outages that look like attacks, and vice versa.'),
('ISO','A.8.7','Explicit','Implement protection against malware, supported by appropriate user awareness.','Malware is one of the most common ways systems and data are compromised.'),
('ISO','A.8.8','Explicit','Obtain information on technical vulnerabilities in the systems in use, assess the exposure and take appropriate action.','Unpatched known weaknesses are the easiest way in for attackers.'),
('ISO','A.8.9','Explicit','Establish, document, implement, monitor and review secure configurations of hardware, software, services and networks.','Default and drifting configurations leave needless openings.'),
('ISO','A.8.10','Explicit','Delete information held in systems, devices or other storage once it is no longer needed.','Data kept longer than necessary is extra risk and often breaks data protection law.'),
('ISO','A.8.11','Explicit','Use data masking in line with the access control policy, other topic-specific policies, business needs and applicable law.','Masking lets people work with data without seeing what they do not need.'),
('ISO','A.8.12','Explicit','Apply data leakage prevention measures to systems, networks and devices that process, store or transmit sensitive information.','Leaks, deliberate or accidental, are hard to undo once data has left.'),
('ISO','A.8.13','Explicit','Keep backup copies of information, software and systems, and test them regularly, in line with an agreed backup policy.','Tested backups are the last defence against ransomware and failure.'),
('ISO','A.8.14','Explicit','Provide enough redundancy in information processing facilities to meet availability requirements.','Single points of failure turn small faults into outages.'),
('ISO','A.8.15','Explicit','Produce, store, protect and analyse logs recording activities, exceptions, faults and other relevant events.','Logs are how incidents are detected and investigated.'),
('ISO','A.8.16','Explicit','Monitor networks, systems and applications for unusual behaviour and act to assess possible incidents.','Most attacks leave traces; someone has to be watching for them.'),
('ISO','A.8.17','Explicit','Synchronise the clocks of the information processing systems used to approved time sources.','Consistent timestamps let events be pieced together across systems.'),
('ISO','A.8.18','Explicit','Restrict and tightly control the use of utility programs that can override system and application controls.','Powerful tools can bypass security if anyone can run them.'),
('ISO','A.8.19','Explicit','Implement procedures and measures to manage software installation on operational systems securely.','Uncontrolled installs bring in malware and unstable software.'),
('ISO','A.8.20','Explicit','Secure, manage and control networks and network devices to protect information in systems and applications.','The network connects everything, so a weak network exposes everything.'),
('ISO','A.8.21','Explicit','Identify, implement and monitor the security mechanisms, service levels and requirements of network services.','Network services, in-house or bought in, must meet agreed security levels.'),
('ISO','A.8.22','Explicit','Segregate groups of information services, users and systems in the organisation''s networks.','Segregation stops an intruder in one area from reaching the rest.'),
('ISO','A.8.23','Explicit','Manage access to external websites to reduce exposure to malicious content.','Filtering blocks known bad sites before they can deliver malware.'),
('ISO','A.8.24','Explicit','Define and implement rules for the effective use of cryptography, including key management.','Encryption protects data in transit and at rest, but only with sound key handling.'),
('ISO','A.8.25','Explicit','Set and apply rules for the secure development of software and systems.','Security designed in costs less than flaws found later.'),
('ISO','A.8.26','Explicit','Identify, specify and approve security requirements when developing or acquiring applications.','Requirements left unstated are rarely met.'),
('ISO','A.8.27','Explicit','Establish, document, maintain and apply principles for engineering secure systems in all development activities.','Consistent secure design principles prevent whole classes of weakness.'),
('ISO','A.8.28','Explicit','Apply secure coding principles to software development.','Most application vulnerabilities come from avoidable coding mistakes.'),
('ISO','A.8.29','Explicit','Define and carry out security testing during development.','Testing finds weaknesses before attackers do.'),
('ISO','A.8.30','Explicit','Direct, monitor and review the activities related to outsourced system development.','Outsourcing the work does not outsource the responsibility.'),
('ISO','A.8.31','Explicit','Separate and secure development, testing and production environments.','Mixing them risks changes to live data and exposure of real data in testing.'),
('ISO','A.8.32','Explicit','Make changes to information processing facilities and systems through change management procedures.','Uncontrolled changes are a leading cause of outages and security gaps.'),
('ISO','A.8.33','Explicit','Select, protect and manage test information appropriately.','Live personal data copied into test systems is often poorly protected.'),
('ISO','A.8.34','Explicit','Plan and agree audit tests and other assurance activities on operational systems between the tester and the appropriate management.','Uncontrolled testing can disrupt live services or expose data.'),
-- Cyber Essentials: the five technical controls are the scheme''s requirements; the governance and training items are good practice around them
('CE','1.1','GoodPractice','Leaders sign off a security policy and review it at least once a year.','Not a Cyber Essentials requirement, but leadership backing is what keeps the five controls maintained.'),
('CE','1.2','GoodPractice','Set aside a budget for keeping IT secure.','Patching, licences and support cost money; without a budget the controls lapse.'),
('CE','1.3','GoodPractice','Leadership reviews cyber risk regularly.','Regular review keeps cyber risk on the agenda alongside other business risks.'),
('CE','2.1','Explicit','Protect every device that connects to the internet with a correctly configured firewall (a boundary firewall or one on the device itself).','Firewalls block most unsolicited attempts to reach your systems.'),
('CE','2.2','Explicit','Change default administrative passwords on firewalls and routers to strong, unique ones.','Default passwords are published online and tried first by attackers.'),
('CE','2.3','Explicit','Only open inbound firewall rules that have an approved, documented business need, and remove them when no longer needed.','Every unexplained opening is a possible way in.'),
('CE','3.1','Explicit','Remove or disable software, services and user accounts that are not needed.','Each unused account or program is something an attacker can exploit.'),
('CE','3.2','Explicit','Stop software from running automatically from removable media or downloads without the user''s authorisation.','Auto-run is a classic route for malware.'),
('CE','3.3','Implied','Keep a documented standard configuration (build) for devices, so secure settings are applied consistently.','The scheme expects secure configuration on every device; a standard build is the practical way to show it.'),
('CE','3.3.a','Explicit','Lock devices when unattended, with a PIN, password or biometric needed to unlock.','An unlocked, unattended device gives anyone your access.'),
('CE','4.1','Implied','Document the password rules: length, blocking common passwords, and how accounts are protected against guessing.','The scheme sets password requirements; a written policy shows they are applied consistently.'),
('CE','4.1.a','Explicit','Do not force regular password changes; change a password when it may have been compromised.','Forced changes lead to weaker, predictable passwords.'),
('CE','4.1.b','Explicit','Remove or disable user accounts promptly when they are no longer needed.','Dormant accounts are easy to misuse without anyone noticing.'),
('CE','4.1.c','Explicit','Require passwords long enough to resist guessing (at least 8 characters with multi-factor authentication, or 12 without), with common passwords blocked.','Short and common passwords are cracked in seconds.'),
('CE','4.2','Explicit','Use multi-factor authentication for cloud services and remote access wherever it is available.','A second factor stops most account takeovers that use stolen passwords.'),
('CE','4.3','Explicit','Remove leavers'' access promptly.','Leavers who keep access are a direct risk of data loss and misuse.'),
('CE','4.4','Explicit','Give admin rights only to those who need them, and use separate admin accounts only for admin tasks, not for email or web browsing.','Malware run from an everyday admin account takes over the whole device.'),
('CE','5.1','Explicit','Protect every device against malware, with anti-malware kept up to date or by allowing only approved applications to run.','Malware protection stops known malicious software before it runs.'),
('CE','6.1','Explicit','Install critical and high-risk security updates within 14 days of release.','Attackers exploit published weaknesses within days.'),
('CE','6.2','Explicit','Use only software that is licensed and still supported with security updates; remove or isolate anything unsupported.','Unsupported software stays vulnerable forever.'),
('CE','7.1','GoodPractice','Give staff security awareness training at least once a year.','Not part of the scheme, but people are the most common way attacks get in.'),
('CE','7.2','GoodPractice','Have staff agree to an acceptable use policy for IT.','Clear rules give staff guidance and a basis for action if they are broken.'),
-- Risk register: ISO/IEC 27001 asks for risks to be identified, assessed and treated (6.1.2, 6.1.3, 8.2, 8.3); these are common risks to consider
('RISK','R1.1','Implied','Assess the risk of phishing leading to account takeover and fraud or data theft, and record its treatment.','Phishing is the most common starting point for attacks on small businesses.'),
('RISK','R1.2','Implied','Assess the risk of ransomware encrypting files and systems, and record its treatment.','Ransomware can stop the business entirely and is costly to recover from.'),
('RISK','R1.3','Implied','Assess the risk of known software weaknesses being left unpatched and exploited, and record its treatment.','Unpatched systems are among the easiest targets for attackers.'),
('RISK','R2.1','Implied','Assess the risk of a supplier that holds or processes your data being breached, and record its treatment.','A supplier''s breach can expose your data and customers.'),
('RISK','R2.2','Implied','Assess the risk of losing a key service for a long time, and record its treatment.','Dependence on one service can halt operations when it fails.'),
('RISK','R3.1','Implied','Assess the risk of depending on one person for a critical system or process, and record its treatment.','Losing that person can leave nobody able to run or fix it.'),
('RISK','R3.2','Implied','Assess the risk of someone inside misusing their access, and record its treatment.','Insiders already have access, so their misuse is harder to spot.'),
('RISK','R3.3','Implied','Assess the risk of human error with personal or confidential data, and record its treatment.','Misdirected and over-shared data are among the most reported breaches.'),
('RISK','R4.1','Implied','Assess the risk of a device holding your data being lost or stolen, and record its treatment.','Lost devices are frequent and expose whatever they hold.'),
('RISK','R4.2','Implied','Assess the risk of a cloud service or file share being misconfigured and exposing data, and record its treatment.','Misconfigured cloud storage is a common cause of large data exposures.'),
('RISK','R5.1','Implied','Assess the risk of fire, flood or long power loss making premises or equipment unusable, and record its treatment.','Physical events can take out systems and records with no warning.'),
('RISK','R6.1','Implied','Assess the risk of not meeting data protection duties, and record its treatment.','Non-compliance brings fines, complaints and loss of trust.');

---------------------------------------------------------------------------------------------- 1. the playbooks, from the kept version 2 copies
DECLARE @Src TABLE (OldID nvarchar(20), Pb varchar(10), NewID nvarchar(20));
INSERT @Src (OldID, Pb)
SELECT p.PlaybooksID, CASE WHEN p.Name LIKE 'ISO%' THEN 'ISO' WHEN p.Name LIKE 'Cyber%' THEN 'CE' ELSE 'RISK' END
FROM   ACE.Playbooks_v2 p
WHERE  p.KindID = ACE.KW('PlaybookKind', 'Library') AND p.OrganisationsID = @Org;
IF NOT EXISTS (SELECT 1 FROM @Src) BEGIN RAISERROR('No version 2 Library playbooks found for AthenaCE (ACE.Playbooks_v2).', 16, 1); RETURN; END

DECLARE @Old nvarchar(20), @Pb varchar(10), @P nvarchar(20), @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library'),
        @Choice nvarchar(20) = ACE.KW('AnswerType', 'Choice'), @Number nvarchar(20) = ACE.KW('AnswerType', 'Number'),
        @Document nvarchar(20) = ACE.KW('AnswerType', 'Document'), @Risk nvarchar(20) = ACE.KW('AnswerType', 'Risk');

BEGIN TRAN;
DECLARE pb CURSOR LOCAL FAST_FORWARD FOR SELECT OldID, Pb FROM @Src;
OPEN pb; FETCH pb INTO @Old, @Pb;
WHILE @@FETCH_STATUS = 0 BEGIN
    INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
           PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
    SELECT @Active, @Org, @Lib, LEFT(o.Name, 80), o.Description, LEFT(o.Description, 500), o.StandardName, o.StandardVersion, 1, 0,
           ACE.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Now, @By
    FROM   ACE.Playbooks_v2 o WHERE o.PlaybooksID = @Old;
    SELECT TOP 1 @P = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib ORDER BY ID DESC;
    UPDATE @Src SET NewID = @P WHERE OldID = @Old;

    -- questions (with the RACI groups and the requirement)
    INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title,
           QuestionFormal, Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID, RiskStatement, CommentRequired,
           ResponsibleGroup, AccountableGroup, ConsultedGroup, InformedGroup, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, LEFT(q.QuestionKey, 40), LEFT(CONCAT(s.Code, ' ', s.Name), 100), q.SortOrder, q.Reference, q.Title,
           COALESCE(q.Question, q.Title), q.QuestionPlain, q.Guidance, ACE.KW('RequirementBasis', r.Basis), r.Req, r.Why,
           ISNULL(q.Weighting, 1), q.ImpactID, q.RiskStatement, ISNULL(q.CommentRequired, 0),
           (SELECT LEFT(STRING_AGG(x.GroupName, ', '), 100) FROM ACE.Playbooks_Question_RACI x WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.RACIID = ACE.KW('RACI', 'R')),
           (SELECT LEFT(STRING_AGG(x.GroupName, ', '), 100) FROM ACE.Playbooks_Question_RACI x WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.RACIID = ACE.KW('RACI', 'A')),
           (SELECT LEFT(STRING_AGG(x.GroupName, ', '), 200) FROM ACE.Playbooks_Question_RACI x WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.RACIID = ACE.KW('RACI', 'C')),
           (SELECT LEFT(STRING_AGG(x.GroupName, ', '), 200) FROM ACE.Playbooks_Question_RACI x WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.RACIID = ACE.KW('RACI', 'I')),
           1, '1.0', @Now, @By
    FROM   ACE.Playbooks_Questions_v2 q
    LEFT JOIN ACE.Playbooks_Sections s ON s.Playbooks_SectionsID = q.Playbooks_SectionsID
    LEFT JOIN @Req r ON r.Pb = @Pb AND r.Ref = q.Reference
    WHERE  q.PlaybooksID = @Old AND ISNULL(q.IsIncluded, 1) = 1
    ORDER  BY q.SortOrder;

    -- answers: the options that rate the question (not the risk's likelihood / impact scales)
    INSERT INTO ACE.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Description,
           Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, nq.Playbooks_QuestionsID, LEFT(COALESCE(o.OptionKey, CONCAT('OPT', o.SortOrder)), 40), o.SortOrder * 10, LEFT(o.AnswerText, 500),
           NULL,
           CASE WHEN q.AnswerTypeID = @Number THEN CONCAT('Target: ', CASE ACE.KWName(q.DirectionID) WHEN 'Lower' THEN 'at most ' ELSE 'at least ' END,
                     FORMAT(q.PassValue, '0.##'), ISNULL(' ' + q.Unit, ''), '; close: up to ', FORMAT(q.WarnValue, '0.##'), ISNULL(' ' + q.Unit, '')) END,
           o.Score, o.RiskLevelID, ISNULL(o.RequiresComment, 0), 1, '1.0', @Now, @By
    FROM   ACE.Playbooks_Questions_v2 q
    JOIN   ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = LEFT(q.QuestionKey, 40)
    JOIN   ACE.Playbooks_Answer_Options o ON o.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND o.DimensionID IS NULL AND ISNULL(o.IsIncluded, 1) = 1
    WHERE  q.PlaybooksID = @Old
    ORDER  BY q.SortOrder, o.SortOrder;

    -- what each answer asks for next
    INSERT INTO ACE.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
           HelpText, IsIncluded, ChangedInVersion, Created, CreatedBy)
    SELECT @Active, @Org, @P, a.Playbooks_AnswersID, d.DataKey, d.Ord, d.Prompt, d.Name, ACE.KW('ResponseType', d.RType), d.Req, d.Help, 1, '1.0', @Now, @By
    FROM   ACE.Playbooks_Questions_v2 q
    JOIN   ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = LEFT(q.QuestionKey, 40)
    JOIN   ACE.Playbooks_Answers a ON a.Playbooks_QuestionsID = nq.Playbooks_QuestionsID
    JOIN   ACE.Playbooks_Answer_Options o ON o.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND o.DimensionID IS NULL
                                         AND LEFT(COALESCE(o.OptionKey, CONCAT('OPT', o.SortOrder)), 40) = a.AnswerKey
    CROSS APPLY (
        -- a number: the figure itself
        SELECT 'FIGURE', 10, CONCAT('The figure', ISNULL(' (' + q.Unit + ')', '')), LEFT(q.Title, 100), 'Number', CAST(1 AS bit), CAST(NULL AS nvarchar(1000))
        WHERE  q.AnswerTypeID = @Number
        UNION ALL
        -- a document: the file (required when it is provided, optional while in draft)
        SELECT 'DOCUMENT', 10, 'Upload the document', LEFT(q.Title, 100), 'Upload', CAST(CASE WHEN o.SortOrder = 1 THEN 1 ELSE 0 END AS bit), NULL
        WHERE  q.AnswerTypeID = @Document AND o.Score > 0
        UNION ALL
        -- a choice that asks for evidence
        SELECT 'EVIDENCE', 10, 'Upload the evidence', 'Evidence', 'Upload', CAST(1 AS bit), NULL
        WHERE  q.AnswerTypeID = @Choice AND ISNULL(o.RequiresEvidence, 0) = 1
        UNION ALL
        -- a risk: likelihood and impact (1-5) and the treatment
        SELECT 'LIKELIHOOD', 10, 'Likelihood (1 to 5)', 'Likelihood', 'Number', CAST(1 AS bit),
               (SELECT STRING_AGG(x.AnswerText, ', ') WITHIN GROUP (ORDER BY x.SortOrder) FROM ACE.Playbooks_Answer_Options x
                WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.DimensionID = ACE.KW('AnswerDimension', 'Likelihood'))
        WHERE  q.AnswerTypeID = @Risk
        UNION ALL
        SELECT 'IMPACT', 20, 'Impact (1 to 5)', 'Impact', 'Number', CAST(1 AS bit),
               (SELECT STRING_AGG(x.AnswerText, ', ') WITHIN GROUP (ORDER BY x.SortOrder) FROM ACE.Playbooks_Answer_Options x
                WHERE x.Playbooks_QuestionsID = q.Playbooks_QuestionsID AND x.DimensionID = ACE.KW('AnswerDimension', 'Impact'))
        WHERE  q.AnswerTypeID = @Risk
        UNION ALL
        SELECT 'TREATMENT', 30, 'How the risk is treated (owner, actions, due date)', 'Treatment', 'TextLong', CAST(0 AS bit), NULL
        WHERE  q.AnswerTypeID = @Risk
    ) d (DataKey, Ord, Prompt, Name, RType, Req, Help)
    WHERE  q.PlaybooksID = @Old;

    DECLARE @Msg nvarchar(400);
    SELECT @Msg = CONCAT(@Pb, ': ', (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P), ' questions, ',
                 (SELECT COUNT(*) FROM ACE.Playbooks_Answers WHERE PlaybooksID = @P), ' answers, ',
                 (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData WHERE PlaybooksID = @P), ' answer data, ',
                 (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND RequirementText IS NULL), ' without a requirement.');
    PRINT @Msg;
    EXEC ACE.Notes_Log 'Playbooks', @P, N'Version 1.0 made from the version 2 engine''s Library playbook, with each question''s requirement (basis, what it requires, why it matters).', NULL, @By;
    FETCH pb INTO @Old, @Pb;
END
CLOSE pb; DEALLOCATE pb;
COMMIT;

---------------------------------------------------------------------------------------------- 3. published, and downloaded by the demo clients
DECLARE @r TABLE (x int);
DECLARE @Store nvarchar(20), @Client nvarchar(20);
DECLARE p2 CURSOR LOCAL FAST_FORWARD FOR SELECT NewID FROM @Src;
OPEN p2; FETCH p2 INTO @P;
WHILE @@FETCH_STATUS = 0 BEGIN
    EXEC ACE.Playbook_Manage @inCmd = 'SUBMIT', @inPlaybookID = @P, @inType = 'Configure', @inPrice = 0, @inBy = @By;
    SELECT TOP 1 @Store = PlaybooksID FROM ACE.Playbooks WHERE SourcePlaybooksID = @P AND LevelID = ACE.KW('PlaybookLevel', 'Store') ORDER BY ID DESC;
    EXEC ACE.Playbook_Manage @inCmd = 'APPROVE', @inPlaybookID = @Store, @inBy = @By;
    -- TF-DemoClient downloads ISO and Cyber Essentials Demo only (a download is the client's own action: its organisation is set for the call)
    DECLARE cl CURSOR LOCAL FAST_FORWARD FOR
        SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'TF-DemoClient'   -- The Firm Ltd starts empty
        AND (SELECT ShortName FROM ACE.Playbooks WHERE PlaybooksID = @P) IN (N'ISO/IEC 27001:2022 Information Security', N'Cyber Essentials Readiness Check', N'Cyber Essentials Demo');
    OPEN cl; FETCH cl INTO @Client;
    WHILE @@FETCH_STATUS = 0 BEGIN
        EXEC sp_set_session_context N'ACE.OrgID', @Client;
        EXEC ACE.Playbook_Manage @inCmd = 'DOWNLOAD', @inPlaybookID = @Store, @inBy = @By;
        FETCH cl INTO @Client;
    END
    CLOSE cl; DEALLOCATE cl;
    EXEC sp_set_session_context N'ACE.OrgID', NULL;
    FETCH p2 INTO @P;
END
CLOSE p2; DEALLOCATE p2;
SELECT Level = ACE.KWName(LevelID), Organisation = ACE.GETOrganisationID('GETNAME', OrganisationsID), ShortName, Status = ACE.KWName(PublishStatusID),
       Questions = (SELECT COUNT(*) FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID)
FROM   ACE.Playbooks p ORDER BY ID;
