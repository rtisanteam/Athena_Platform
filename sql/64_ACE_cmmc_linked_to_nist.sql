/*  64_ACE_cmmc_linked_to_nist.sql  (Athena-CE, 1 Dec 2026)

    CMMC 2.0 rebuilt on NIST SP 800-171 (Rab, 1 Dec 2026: "a NIST book for NIST people and a CMMC book for those that need
    CMMC ... copy parts of another playbook and maintain the link"). Replaces the CMMC 2.0 of sql/61 (published earlier the
    same day, downloaded by nobody: removed only if no organisation has a copy of it).
        its own questions: S Scope and level (S1-S7) and Z Affirmation, as in sql/61
        the 110 requirements: copied from the NIST SP 800-171 Store playbook with Playbook_Sync INCLUDE (its 14 families),
            each keeping its link (LinkSource NIST SP 800-171, LinkKey NIST171:3.x.y, LinkVersion), then numbered with
            their CMMC practice IDs (AC.L1-3.1.1, IA.L2-3.5.3 ...; the 17 Level 1 practices L1)
    When NIST SP 800-171 is updated in the Store, a new CMMC version takes the changes with Playbook_Sync SOURCEUPDATE.
    Written in ACE-DemoClient's Library, published in the Store (free, Configure). Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oName = 'ACE-DemoClient'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active'), @Now datetime = GETDATE(), @By varchar(60) = 'Setup',
        @Name nvarchar(80) = N'CMMC 2.0', @P nvarchar(20), @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library'),
        @Nist nvarchar(20) = (SELECT TOP 1 PlaybooksID FROM ACE.Playbooks WHERE ShortName = N'NIST SP 800-171' AND ACE.KWName(LevelID) = 'Store' AND ACE.KWName(PublishStatusID) = 'Published' ORDER BY VersionMajor DESC, VersionMinor DESC);
IF @Org IS NULL BEGIN RAISERROR('The author organisation ACE-DemoClient was not found.', 16, 1); RETURN; END
IF @Nist IS NULL BEGIN RAISERROR('Publish NIST SP 800-171 in the Store first (sql/63).', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks p WHERE p.OrganisationsID = @Org AND p.ShortName = @Name AND p.LevelID = @Lib
           AND EXISTS (SELECT 1 FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID AND q.LinkSource IS NOT NULL))
BEGIN PRINT 'CMMC 2.0 is already linked to NIST SP 800-171.'; RETURN; END

---------------------------------------------------------------------------------------------- the CMMC 2.0 of sql/61 goes (nobody has it)
DECLARE @Old TABLE (ID nvarchar(20) PRIMARY KEY);
INSERT @Old SELECT PlaybooksID FROM ACE.Playbooks WHERE ShortName = @Name;
IF EXISTS (SELECT 1 FROM ACE.Playbooks p JOIN @Old o ON o.ID = p.PlaybooksID WHERE NOT (ACE.KWName(p.LevelID) = 'Store' OR (p.OrganisationsID = @Org AND p.LevelID = @Lib)))
BEGIN RAISERROR('An organisation has a copy of CMMC 2.0 (a download or a workbook): it was not replaced.', 16, 1); RETURN; END
BEGIN TRAN;
DELETE ACE.Playbooks_RuleLines  WHERE PlaybooksID IN (SELECT ID FROM @Old);
DELETE ACE.Playbooks_Rules      WHERE PlaybooksID IN (SELECT ID FROM @Old);
DELETE ACE.Playbooks_AnswerData WHERE PlaybooksID IN (SELECT ID FROM @Old);
DELETE ACE.Playbooks_Answers    WHERE PlaybooksID IN (SELECT ID FROM @Old);
DELETE ACE.Playbooks_Questions  WHERE PlaybooksID IN (SELECT ID FROM @Old);
UPDATE ACE.Playbooks SET SourcePlaybooksID = NULL WHERE SourcePlaybooksID IN (SELECT ID FROM @Old) AND PlaybooksID NOT IN (SELECT ID FROM @Old);
UPDATE ACE.Playbooks SET StorePlaybooksID = NULL WHERE StorePlaybooksID IN (SELECT ID FROM @Old) AND PlaybooksID NOT IN (SELECT ID FROM @Old);
DELETE ACE.Playbooks WHERE PlaybooksID IN (SELECT ID FROM @Old);
COMMIT;
DECLARE @Removed nvarchar(200) = CONCAT('Removed the earlier CMMC 2.0: ', (SELECT COUNT(*) FROM @Old), ' playbook(s).');
PRINT @Removed;

---------------------------------------------------------------------------------------------- its own questions
DECLARE @Q TABLE (K varchar(40), Sec nvarchar(100), Ord int, Num varchar(20), Title nvarchar(200), Formal nvarchar(1000), Plain nvarchar(1000),
                  Guidance nvarchar(2000), Basis varchar(20), Req nvarchar(1000), Why nvarchar(1000), R nvarchar(100), A nvarchar(100), AnsSet varchar(10));
INSERT @Q VALUES
('CMMC:S1','S Scope and level',10,'S1','The contractor','Identify the organisation seeking assessment: legal name, CAGE code, UEI, country, and its place in the DoD supply chain (prime or subcontractor, and to whom).','Who are you, and who in the US defence supply chain do you work for?','The CAGE code and UEI come from your SAM.gov registration (UK and other non-US companies register through the NCAGE process).','Explicit','Identify the contractor by its registrations and its position in the supply chain, as these tie the assessment to its contracts.','CMMC status is recorded against the CAGE code and checked before a contract is awarded.','Executive','Executive','INFO'),
('CMMC:S2','S Scope and level',20,'S2','Federal Contract Information or CUI','Does the organisation process, store or transmit Federal Contract Information only, or Controlled Unclassified Information as well?','Do you hold only basic contract information from the US government, or controlled (CUI) information too?','FCI is information not meant for the public that is provided by or produced for the government under a contract. CUI is marked as such or identified in the contract (e.g. controlled technical information, export-controlled data).','Explicit','Decide which kind of information the organisation handles: FCI only needs Level 1; CUI needs Level 2 (or Level 3 for the most sensitive programmes).','The information handled sets the CMMC level, and therefore every requirement that follows.','Executive','Security','LEVEL'),
('CMMC:S3','S Scope and level',30,'S3','Level and assessment needed','Which CMMC level and type of assessment do the organisation''s contracts or solicitations require?','Which CMMC level, and what kind of assessment, do your contracts ask for?','Level 1: annual self-assessment. Level 2: self-assessment, or certification by an authorised third-party assessor (C3PAO) every three years, as the contract states. Level 3: Level 2 certification plus a government (DIBCAC) assessment.','Explicit','Confirm the level and assessment type from the contract or solicitation (DFARS 252.204-7021), and when it is needed.','Without the right status in SPRS, the organisation cannot be awarded or keep the contract.','Executive','Executive','TARGET'),
('CMMC:S4','S Scope and level',40,'S4','Assets in scope','Describe the assessment scope: the assets that process, store or transmit FCI or CUI, the security protection assets, contractor risk managed assets, specialised assets, and what is out of scope and how it is separated.','Which systems, people and places handle the controlled information, and how are they separated from the rest?','Upload a network diagram and an asset inventory with each asset''s category. A smaller, well separated enclave is cheaper to assess.','Explicit','Define and document the scope: every asset in it, its category, and the boundary separating it from out-of-scope assets.','Every asset in scope must meet every requirement; an unclear boundary brings the whole business into scope.','IT','Security','INFO'),
('CMMC:S5','S Scope and level',50,'S5','Cloud and external service providers','List the cloud service providers and external service providers (e.g. managed IT, managed security) that handle FCI or CUI or the security of in-scope assets.','Which online services and IT suppliers touch the controlled information or protect your systems?','A cloud service storing CUI must be FedRAMP Moderate authorised or meet its equivalent, and meet the DFARS 252.204-7012 incident reporting terms. Record who is responsible for each requirement (a shared responsibility matrix).','Explicit','Identify every cloud and external service provider in scope, its authorisation (e.g. FedRAMP Moderate) and which requirements it meets for you.','Outsourced services are in scope: their gaps are your gaps.','IT','Security','INFO'),
('CMMC:S6','S Scope and level',60,'S6','UK and international considerations','For a contractor outside the US: are the export-control rules (ITAR, EAR) for the information met, and how are UK schemes and data residency handled?','If you are outside the US, have you checked export controls, and do you hold UK certifications too?','Export-controlled technical data may only be shared with authorised persons. UK Cyber Essentials or ISO/IEC 27001 do not replace CMMC, but their evidence can be reused.','Implied','Confirm export-control obligations for the information, who may access it, and which other schemes the organisation holds.','A UK contractor must meet CMMC in full; export-control breaches carry separate penalties.','Executive','Security','INFO'),
('CMMC:S7','S Scope and level',70,'S7','SPRS score','For Level 2: what is the organisation''s current NIST SP 800-171 DoD Assessment score, and has it been posted in SPRS?','What is your current self-assessment score, and is it in the DoD''s SPRS system?','The score starts at 110 and points are taken off for each requirement not met (1, 3 or 5 points each, as the DoD Assessment Methodology sets out); it can fall below zero.','Explicit','Record the current assessment score, its date and whether it is posted in the Supplier Performance Risk System.','Contracting officers check SPRS before award; a missing or stale score can stop an award. A conditional Level 2 status allows some requirements to be on a POA&M: the score must be at least 80% (88 of 110) and the POA&M closed within 180 days.','Security','Executive','INFO'),
('CMMC:Z1','Z Affirmation',20010,'Z1','Affirmation by a senior official','Has a senior official affirmed that the organisation meets, and will continue to meet, the requirements of its CMMC level, and is the affirmation posted in SPRS?','Has a senior person formally confirmed you meet the requirements, and recorded it in SPRS?','The affirming official must be a senior person responsible for ensuring compliance. Affirm after each assessment and every year; a false affirmation can lead to liability under the False Claims Act.','Explicit','A senior official affirms compliance with the applicable CMMC level after each assessment and annually, in SPRS.','The affirmation makes leadership accountable and is required to keep a CMMC status.','Executive','Executive','DECL');

DECLARE @A TABLE (AnsSet varchar(10), K varchar(40), Ord int, Formal nvarchar(200), Plain nvarchar(200), Score decimal(8,2), Risk varchar(20), Cmt bit);
INSERT @A VALUES
('INFO','GIVEN',10,'Provided','Here are the details',100,'Low',0),
('INFO','NOTYET',20,'Not yet known','We need to find out',0,'Medium',1),
('LEVEL','FCI',10,'FCI only','Federal Contract Information only (Level 1)',100,'Low',0),
('LEVEL','CUI',20,'FCI and CUI','Controlled Unclassified Information as well (Level 2 or 3)',100,'Low',0),
('LEVEL','UNSURE',30,'Not sure','We need to find out from the contract',0,'High',1),
('TARGET','L1',10,'Level 1 self-assessment','Annual self-assessment (FCI)',100,'Low',0),
('TARGET','L2S',20,'Level 2 self-assessment','Self-assessment every three years, affirmed annually',100,'Low',0),
('TARGET','L2C',30,'Level 2 certification','Third-party assessment by a C3PAO every three years',100,'Low',0),
('TARGET','L3',40,'Level 3','Level 2 certification plus a DIBCAC assessment',100,'Low',0),
('TARGET','UNSURE',50,'Not yet known','The contract does not say yet',0,'Medium',1),
('DECL','SIGNED',10,'Affirmed','A senior official has affirmed compliance in SPRS',100,'Low',0),
('DECL','NOTYET',20,'Not yet','Not affirmed yet',0,'High',1);

DECLARE @D TABLE (QK varchar(40), AK varchar(40), DK varchar(40), Ord int, Prompt nvarchar(500), Name nvarchar(100), Type varchar(20), Req bit, Help nvarchar(1000), Opts nvarchar(1000));
INSERT @D VALUES
('CMMC:S1','GIVEN','ORG_NAME',10,'Legal name','Organisation','Text',1,NULL,NULL),
('CMMC:S1','GIVEN','ORG_CAGE',20,'CAGE or NCAGE code','CAGE code','Text',1,'From SAM.gov (or NCAGE for a non-US company).',NULL),
('CMMC:S1','GIVEN','ORG_UEI',30,'Unique Entity ID (UEI)','UEI','Text',0,NULL,NULL),
('CMMC:S1','GIVEN','ORG_COUNTRY',40,'Country of the organisation','Country','Choice',1,NULL,'United States|United Kingdom|Other'),
('CMMC:S1','GIVEN','ORG_ROLE',50,'Your place in the supply chain','Supply chain role','Choice',1,NULL,'Prime contractor|Subcontractor|Both'),
('CMMC:S1','GIVEN','ORG_PRIMES',60,'Prime contractors or DoD customers you work for','Customers','TextLong',0,NULL,NULL),
('CMMC:S2','CUI','CUI_TYPES',10,'Which kinds of CUI do you handle (e.g. controlled technical information, export controlled)?','CUI categories','TextLong',1,'The contract, its DD Form 254 or the customer''s markings say which.',NULL),
('CMMC:S2','CUI','CUI_7012',20,'Does the contract include DFARS 252.204-7012?','DFARS 7012','Choice',1,NULL,'Yes|No|Not known'),
('CMMC:S2','FCI','FCI_WHAT',10,'What contract information do you receive or produce?','FCI described','TextLong',0,NULL,NULL),
('CMMC:S3','L1','DUE_L1',10,'When is the assessment needed by?','Needed by','Date',0,NULL,NULL),
('CMMC:S3','L2S','DUE_L2S',10,'When is the assessment needed by?','Needed by','Date',0,NULL,NULL),
('CMMC:S3','L2C','DUE_L2C',10,'When is the certification needed by?','Needed by','Date',0,NULL,NULL),
('CMMC:S3','L2C','C3PAO',20,'Chosen C3PAO (if any)','C3PAO','Text',0,'Listed on the Cyber AB marketplace.',NULL),
('CMMC:S3','L3','DUE_L3',10,'When is the assessment needed by?','Needed by','Date',0,NULL,NULL),
('CMMC:S4','GIVEN','SCOPE_DESC',10,'Describe the scope and how it is separated from the rest of the business','Scope','TextLong',1,NULL,NULL),
('CMMC:S4','GIVEN','SCOPE_DIAG',20,'Upload the network diagram','Network diagram','Upload',0,NULL,NULL),
('CMMC:S4','GIVEN','SCOPE_ASSETS',30,'Upload the asset inventory with each asset''s category','Asset inventory','Upload',0,'CUI assets, security protection assets, contractor risk managed assets, specialised assets, out of scope.',NULL),
('CMMC:S4','GIVEN','SCOPE_USERS',40,'How many people have access to FCI or CUI?','People in scope','Number',0,NULL,NULL),
('CMMC:S5','GIVEN','ESP_LIST',10,'List each provider, what it does and its authorisation (e.g. FedRAMP Moderate)','Providers','TextLong',1,NULL,NULL),
('CMMC:S5','GIVEN','ESP_CRM',20,'Upload the shared responsibility matrix (if you have one)','Responsibility matrix','Upload',0,NULL,NULL),
('CMMC:S6','GIVEN','EXPORT',10,'Is any of the information export controlled?','Export control','Choice',1,NULL,'ITAR|EAR|Both|Neither|Not known'),
('CMMC:S6','GIVEN','EXPORT_ACCESS',20,'Who may access export-controlled information, and how is that enforced?','Export access','TextLong',0,NULL,NULL),
('CMMC:S6','GIVEN','UK_SCHEMES',30,'Which other certifications do you hold?','Other certifications','Choice',0,NULL,'Cyber Essentials|Cyber Essentials Plus|ISO/IEC 27001|More than one|None'),
('CMMC:S6','GIVEN','RESIDENCY',40,'Where is the information stored and processed (countries, cloud regions)?','Data residency','TextLong',0,NULL,NULL),
('CMMC:S7','GIVEN','SPRS_SCORE',10,'Current assessment score (110 at most; it can be below zero)','SPRS score','Number',1,NULL,NULL),
('CMMC:S7','GIVEN','SPRS_DATE',20,'Date of the assessment','Assessment date','Date',1,NULL,NULL),
('CMMC:S7','GIVEN','SPRS_POSTED',30,'Is the score posted in SPRS?','Posted in SPRS','Choice',1,NULL,'Yes|No'),
('CMMC:Z1','SIGNED','AFF_NAME',10,'The affirming official (name and role)','Affirming official','Text',1,NULL,NULL),
('CMMC:Z1','SIGNED','AFF_DATE',20,'Date of the affirmation','Affirmation date','Date',1,NULL,NULL);

BEGIN TRAN;
INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
       PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
VALUES (@Active, @Org, @Lib, @Name,
        N'CMMC 2.0 for defence contractors and subcontractors (US, UK and other countries) handling Federal Contract Information or Controlled Unclassified Information: scope and level, the 110 NIST SP 800-171 requirements family by family (copied from the NIST SP 800-171 playbook and kept in step with it; the 17 Level 1 practices marked L1), and the annual affirmation. Each requirement is answered Met, Partly met (on the POA&M), Not met or Not applicable, with its SSP reference and evidence.',
        N'CMMC Level 1 and Level 2: scope, the 110 NIST SP 800-171 requirements (linked to the NIST playbook), POA&M and the affirmation.',
        N'CMMC', '2.0', 1, 0, ACE.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Now, @By);
SELECT TOP 1 @P = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question,
       Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ResponsibleGroup, AccountableGroup, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, q.K, q.Sec, q.Ord, q.Num, q.Title, q.Formal, q.Plain, q.Guidance, ACE.KW('RequirementBasis', q.Basis), q.Req, q.Why, 1, q.R, q.A, 1, '1.0', @Now, @By
FROM   @Q q ORDER BY q.Ord;
INSERT INTO ACE.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Score, RiskLevelID,
       RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, nq.Playbooks_QuestionsID, a.K, a.Ord, a.Formal, a.Plain, a.Score, ACE.KW('RiskLevel', a.Risk), a.Cmt, 1, '1.0', @Now, @By
FROM   @Q q JOIN ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = q.K JOIN @A a ON a.AnsSet = q.AnsSet
ORDER  BY q.Ord, a.Ord;
INSERT INTO ACE.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
       HelpText, Options, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, na.Playbooks_AnswersID, d.DK, d.Ord, d.Prompt, d.Name, ACE.KW('ResponseType', d.Type), d.Req, d.Help, d.Opts, 1, '1.0', @Now, @By
FROM   @D d
JOIN   ACE.Playbooks_Questions nq ON nq.PlaybooksID = @P AND nq.QuestionKey = d.QK
JOIN   ACE.Playbooks_Answers na ON na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID AND na.AnswerKey = d.AK
ORDER  BY d.QK, d.Ord;
EXEC ACE.Notes_Log 'Playbooks', @P, N'Version 1.0 written: CMMC 2.0 scope and level, and the annual affirmation.', NULL, @By;
COMMIT;

---------------------------------------------------------------------------------------------- the 110 requirements, copied from NIST SP 800-171 with their link
DECLARE @Families nvarchar(max) = (SELECT STRING_AGG(CAST(s.SectionName AS nvarchar(max)), '|') FROM (SELECT DISTINCT SectionName FROM ACE.Playbooks_Questions
                                   WHERE PlaybooksID = @Nist AND QuestionKey LIKE 'NIST171:3.%') s);
DECLARE @Copied TABLE (Change varchar(20), Blocking bit, SourceKey varchar(40), TargetKey varchar(40), Number varchar(20), Title nvarchar(300), Detail nvarchar(500), ToVersion varchar(10));
INSERT @Copied EXEC ACE.Playbook_Sync @inCmd = 'INCLUDE', @inPlaybookID = @P, @inSourceID = @Nist, @inSections = @Families, @inBy = @By;
-- the CMMC practice IDs: family, level (the 17 of FAR 52.204-21 are Level 1), requirement
UPDATE q SET QuestionNumber = CONCAT(f.Code, '.L', CASE WHEN n.Num IN ('3.1.1','3.1.2','3.1.20','3.1.22','3.5.1','3.5.2','3.8.3','3.10.1','3.10.3','3.10.4','3.10.5',
                                                                       '3.13.1','3.13.5','3.14.1','3.14.2','3.14.4','3.14.5') THEN '1' ELSE '2' END, '-', n.Num)
FROM   ACE.Playbooks_Questions q
CROSS APPLY (SELECT Num = SUBSTRING(q.LinkKey, CHARINDEX(':', q.LinkKey) + 1, 20)) n
JOIN  (VALUES ('3.1.','AC'),('3.2.','AT'),('3.3.','AU'),('3.4.','CM'),('3.5.','IA'),('3.6.','IR'),('3.7.','MA'),('3.8.','MP'),('3.9.','PS'),('3.10.','PE'),
              ('3.11.','RA'),('3.12.','CA'),('3.13.','SC'),('3.14.','SI')) f (Prefix, Code) ON n.Num LIKE f.Prefix + '%' AND n.Num NOT LIKE f.Prefix + '%.%'
WHERE  q.PlaybooksID = @P AND q.LinkSource = N'NIST SP 800-171';
DECLARE @Msg nvarchar(400) = CONCAT('CMMC 2.0: ', (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P), ' questions, of which ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND LinkSource IS NOT NULL), ' linked to NIST SP 800-171 (',
        (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND QuestionNumber LIKE '__.L1-%'), ' Level 1, ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND QuestionNumber LIKE '__.L2-%'), ' Level 2); ',
        (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData WHERE PlaybooksID = @P), ' items.');
PRINT @Msg;
IF (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P AND QuestionNumber LIKE '__.L_-3.%') <> 110
BEGIN RAISERROR('Expected 110 linked requirements with CMMC practice IDs: check before publishing.', 16, 1); RETURN; END

---------------------------------------------------------------------------------------------- published in the Store
DECLARE @Store nvarchar(20);
EXEC ACE.Playbook_Manage @inCmd = 'SUBMIT', @inPlaybookID = @P, @inType = 'Configure', @inPrice = 0, @inBy = @By;
SELECT TOP 1 @Store = PlaybooksID FROM ACE.Playbooks WHERE SourcePlaybooksID = @P AND LevelID = ACE.KW('PlaybookLevel', 'Store') ORDER BY ID DESC;
EXEC ACE.Playbook_Manage @inCmd = 'APPROVE', @inPlaybookID = @Store, @inBy = @By;
SELECT Level = ACE.KWName(LevelID), Organisation = ACE.GETOrganisationID('GETNAME', OrganisationsID), ShortName, Status = ACE.KWName(PublishStatusID),
       Questions = (SELECT COUNT(*) FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID),
       Linked = (SELECT COUNT(*) FROM ACE.Playbooks_Questions q WHERE q.PlaybooksID = p.PlaybooksID AND q.LinkSource IS NOT NULL)
FROM   ACE.Playbooks p WHERE ShortName = @Name ORDER BY ID;