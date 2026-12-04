/*  69_ACE_chas_delivery.sql  (Athena-CE, 3 Dec 2026)

    Rab, 3 Dec 2026: "Is there enough in this workflow diagram to create a new playbook for ACE? ... create a playbook in
    the Library for NuadaAlliance ... be creative, data points, apps, like a Gantt chart". From "CHAS End to End Delivery
    Process v1.1 (November 2022)" (Visio): six phases (Need, Evaluation, Discovery, Delivery, Transition, Review and
    Measurement), each activity and decision gate in order, with the team the diagram's colour legend makes responsible
    (Project Board, PMO (Business Partner), Product Manager (Owner), Development, Business Team Testing (UAT), CAB and
    Release, Sales and Marketing; grey START activities: any team).

    A workbook is ONE PROJECT going through the process. Each activity is answered Done / In progress / Not started /
    Not needed for this project; each decision gate Approved / Waiting for a decision / Declined. The answers ask for the
    dates (started and completed, or planned start and finish; a gate's decision date) - the Timeline (Gantt) reads every
    item whose key starts START_ or FINISH_ (a gate: DECIDED_, drawn as a milestone) - and for the documents the diagram
    shows each step producing (business case, discovery deck, RAID log, sign-offs ...), with data points along the way:
    priority, sprints, budget, change requests, warranty end, and base value against value achieved.

    $(OrgCode): the organisation whose Library gets it (NuadaAlliance: ACENUAD). Skipped if it is there already.
    Run with UTF-8 input (it holds £):  sqlcmd ... -f 65001 -v OrgCode=ACENUAD -i 69_ACE_chas_delivery.sql
    (4 Dec 2026: run without -f 65001 the £ became Â£ in 15 prompts; corrected in the database.) The owners of each step
    are set by sql/75 (the groups a person can be in).
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Org nvarchar(20) = (SELECT OrganisationsID FROM ACE.Organisations WHERE oLoginCode = '$(OrgCode)'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active'),
        @Now datetime = GETDATE(), @By varchar(60) = 'Setup', @Name nvarchar(80) = N'CHAS End-to-End Delivery', @P nvarchar(20),
        @Lib nvarchar(20) = ACE.KW('PlaybookLevel', 'Library');
IF @Org IS NULL BEGIN RAISERROR('The organisation $(OrgCode) was not found.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks WHERE OrganisationsID = @Org AND ShortName = @Name AND LevelID = @Lib)
BEGIN PRINT 'CHAS End-to-End Delivery is already in this Library.'; RETURN; END

---------------------------------------------------------------------------------------------- the steps
-- AnsSet: STEP (an activity) | GATE (a decision) | CR (change requests) | VALUE (value against the business case)
-- Doc: the document the step produces (an upload item on Done), if any
DECLARE @Q TABLE (K varchar(40), Sec nvarchar(100), Ord int, Num varchar(20), Title nvarchar(200), Formal nvarchar(1000), Plain nvarchar(1000),
                  Guidance nvarchar(2000), R nvarchar(100), A nvarchar(100), AnsSet varchar(10), Doc nvarchar(100), W decimal(8,2));
INSERT @Q VALUES
-- 1 Need
('CHAS:N1','1 Need',110,'1.1','Business need identified','Has the business need been identified and described?','What problem or opportunity is this project for?',
 'START: any team can raise a business need.','Any team','Project Sponsor','STEP',NULL,1),
('CHAS:N2','1 Need',120,'1.2','Does the opportunity warrant a project?','Has it been decided whether the opportunity warrants a project?','Is this big enough to be a project, or is it a change request?',
 'If it does not warrant a project, raise a change request (CR) instead and stop here.','Any team','Project Sponsor','GATE',NULL,2),
('CHAS:N3','1 Need',130,'1.3','Business case created','Has the business case been created?','Is the business case written?',
 'The business case is the base the value is measured against at the end (6.1).','Any team','Project Sponsor','STEP','Business case',1),
('CHAS:N4','1 Need',140,'1.4','Business case submitted via Smartsheet','Has the business case been submitted through Smartsheet?','Is it in Smartsheet for review?',
 NULL,'Any team','Project Sponsor','STEP',NULL,1),
-- 2 Evaluation
('CHAS:E1','2 Evaluation',210,'2.1','Business case reviewed by the Project Sponsor','Has the Project Sponsor reviewed and approved the business case?','Has the Sponsor approved the business case?',
 'Declined: the business case is revised (2.2) and reviewed again.','Any team','Project Sponsor','GATE',NULL,2),
('CHAS:E2','2 Evaluation',220,'2.2','Business case revised','If the Sponsor or the Project Board declined it, has the business case been revised and resubmitted?','Has the business case been revised after a decline?',
 'Not needed when the business case was approved first time.','Any team','Project Sponsor','STEP','Revised business case',1),
('CHAS:E3','2 Evaluation',230,'2.3','Project Board: review, approve and prioritise','Has the Project Board reviewed, approved and prioritised the project?','Has the Project Board approved it and given it a priority?',
 'Declined: back to 2.2. Approved: the PMO sets the project up (2.4 to 2.6).','Project Board','Project Board','GATE',NULL,2),
('CHAS:E4','2 Evaluation',240,'2.4','Project set up','Has the project been created in Smartsheet, with its project site, Teams channel, reporting, Azure DevOps set-up and Toggl?','Is the project set up in all the tools?',
 'Smartsheet project, project site, Teams, reporting, Azure set-up, Toggl.','PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
('CHAS:E5','2 Evaluation',250,'2.5','Added to the project portfolio','Has the project been added to the project portfolio?','Is it on the portfolio?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
('CHAS:E6','2 Evaluation',260,'2.6','Business Partner and Product Owner assigned','Have the Business Partner and the Product Owner been assigned?','Who are the Business Partner and the Product Owner?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
-- 3 Discovery
('CHAS:D1','3 Discovery',310,'3.1','1st architectural, infrastructure and security review','Has the first architectural, infrastructure and security review been held, with updates to designs and dependencies captured in the discovery deck?','Has architecture, infrastructure and security reviewed it?',
 'Updates to designs and dependencies go into the discovery deck.','Development','Development','STEP','Review notes',1),
('CHAS:D2','3 Discovery',320,'3.2','Business discovery','Has business discovery been completed and confirmed ready for technical discovery?','Is business discovery done?',
 'Key stakeholders and communities identified and consulted; features reviewed and prioritised; epics and features created in Azure; UX design created; go-to-market high-level plans drafted with the business; benefits tracker and measurement strategy defined; RFI for third-party engagement (if needed); reviewed by Technology and the Business Partner to confirm ready for technical discovery.',
 'Product Manager (Owner)','Product Manager (Owner)','STEP','Discovery deck (business)',2),
('CHAS:D3','3 Discovery',330,'3.3','Technical discovery','Has technical discovery been completed, with the technical design, estimates, capacity plan and delivery plan?','Is technical discovery done?',
 'Technical project lead assigned; project governance set up; overview by the Product Manager; epics and features reviewed; technical design created; MVP confirmed; security compliance assessment; estimates created (sprints in half days); capacity plan created and risk rated; delivery plan created; user stories created (aim for 2 to 3 sprints'' worth).',
 'PMO (Business Partner)','PMO (Business Partner)','STEP','Discovery deck (technical design, estimates, plan, budget)',2),
('CHAS:D4','3 Discovery',340,'3.4','Discovery deck and delivery plan reviewed','Have the discovery deck and the delivery plan been reviewed?','Have the discovery deck and delivery plan been reviewed?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
('CHAS:D5','3 Discovery',350,'3.5','Delivery plan agreed with the Sponsor','Has the delivery plan been agreed with the Sponsor?','Has the Sponsor agreed the delivery plan?',
 'Not agreed: back to discovery (3.4).','PMO (Business Partner)','Project Sponsor','GATE',NULL,2),
('CHAS:D6','3 Discovery',360,'3.6','Project and go-to-market dashboards created','Have the project and go-to-market dashboards been created?','Are the project and GTM dashboards in place?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
-- 4 Delivery
('CHAS:V1','4 Delivery',410,'4.1','Project delivery team kick-off (per feature)','Has the delivery team kick-off been held for each feature?','Has the team kicked off?',
 'Discovery walkthrough; scope and deliverables; desired timescales and client commitments; roles and responsibilities; risks, issues and dependencies; governance and comms; actions and next steps; RFP for third-party engagement (if needed).',
 'PMO (Business Partner)','PMO (Business Partner)','STEP','Kick-off minutes',1),
('CHAS:V2','4 Delivery',420,'4.2','Project logs created (RAID)','Have the project logs been created: risks, assumptions, issues and dependencies (RAID)?','Is the RAID log set up?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP','RAID log',1),
('CHAS:V3','4 Delivery',430,'4.3','2nd architectural, infrastructure and security review','Has the second architectural, infrastructure and security review been held?','Has the second architecture and security review been held?',
 NULL,'Development','Development','STEP','Review notes',1),
('CHAS:V4','4 Delivery',440,'4.4','User stories refined and backlogs populated','Have the user stories been created or refined with the Product Owner and the backlogs populated?','Is the backlog ready?',
 NULL,'PMO (Business Partner)','Product Manager (Owner)','STEP',NULL,1),
('CHAS:V5','4 Delivery',450,'4.5','UX flows and style guides finalised','Have the UI/UX concept flows and style guides been finalised?','Are the UX flows and style guide final?',
 NULL,'Product Manager (Owner)','Product Manager (Owner)','STEP','UX flows and style guide',1),
('CHAS:V6','4 Delivery',460,'4.6','Backlog prioritised','Has the backlog been prioritised?','Is the backlog in priority order?',
 NULL,'Product Manager (Owner)','Product Manager (Owner)','STEP',NULL,1),
('CHAS:V7','4 Delivery',470,'4.7','Sprints: development and QA','Are the development sprints (two weeks each, with QA) under way or complete?','How are the sprints going?',
 'Repeat as required for the remaining sprints: each sprint is two weeks of development followed by QA.','Development','Development','STEP',NULL,2),
('CHAS:V8','4 Delivery',480,'4.8','Show and tell','Has the show and tell been held?','Has the work been shown to the business?',
 NULL,'Development','Product Manager (Owner)','STEP',NULL,1),
('CHAS:V9','4 Delivery',490,'4.9','Change requests','Have change requests been raised, their impact estimated and decided?','Have there been any change requests?',
 'START: any team can raise a change request; the PMO estimates its impact and it is approved or declined.','Any team','PMO (Business Partner)','CR',NULL,1),
('CHAS:V10','4 Delivery',500,'4.10','Project management, readiness and go-to-market planning','Are project management, go-live and operational readiness, and go-to-market planning in place?','Is the project being run and the launch planned?',
 'Project plan; RAID log; weekly project meeting minutes; project report; internal and external comms; go-to-market plan; business change showcase.',
 'PMO (Business Partner)','PMO (Business Partner)','STEP','Project report and go-to-market plan',1),
('CHAS:V11','4 Delivery',510,'4.11','Integration testing passed','Has integration testing passed?','Has integration testing passed?',
 'Failed: fix and retest, then test again.','Development','Development','GATE','Test report',2),
('CHAS:V12','4 Delivery',520,'4.12','UAT signed off','Has user acceptance testing been completed and signed off against the sign-off checklist?','Has the business signed off UAT?',
 'Not signed off: fix and retest (4.11).','Business Team Testing (UAT)','Business Team Testing (UAT)','GATE','UAT sign-off',2),
('CHAS:V13','4 Delivery',530,'4.13','Project development and planning complete','Are project development and planning complete?','Is everything ready for sign-off?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','GATE',NULL,1),
('CHAS:V14','4 Delivery',540,'4.14','Sponsor sign-off','Has the Sponsor signed the project off for release?','Has the Sponsor signed it off?',
 NULL,'Any team','Project Sponsor','GATE','Sponsor sign-off',2),
-- 5 Transition
('CHAS:T1','5 Transition',610,'5.1','CAB release approval','Has the release been through the Change Advisory Board (CAB) release process and been approved?','Has CAB approved the release?',
 NULL,'CAB & Release','CAB & Release','GATE',NULL,2),
('CHAS:T2','5 Transition',620,'5.2','Deployed to production','Has the release been deployed to production?','Is it live in production?',
 NULL,'CAB & Release','CAB & Release','STEP',NULL,1),
('CHAS:T3','5 Transition',630,'5.3','Go live and launch','Has the go-live and launch been carried out?','Has it launched?',
 'Go-to-market plan executed; development and testing sign-off; go-to-market plan sign-off; training sign-off; handover demo and documentation; go-live checklist; internal and external go-live comms issued; monitoring started; end-of-project retrospective booked.',
 'PMO (Business Partner)','PMO (Business Partner)','STEP','Go-live checklist',2),
('CHAS:T4','5 Transition',640,'5.4','Warranty period','Has the warranty period started after go-live, and when does it end?','When does the warranty period end?',
 NULL,'PMO (Business Partner)','PMO (Business Partner)','STEP',NULL,1),
('CHAS:T5','5 Transition',650,'5.5','Project closure','Has the project been closed: Smartsheet updated, closure comms sent, lessons learned recorded and project documents updated?','Is the project closed down properly?',
 'Project updated in Smartsheet; closure comms; lessons learned; project documents updated.','PMO (Business Partner)','PMO (Business Partner)','STEP','Lessons learned',1),
-- 6 Review and measurement
('CHAS:R1','6 Review and measurement',710,'6.1','Base value established','Has the base value been established from the business case?','What value did the business case promise?',
 'START: the review and measurement of the business value.','Sales & Marketing','Sales & Marketing','STEP',NULL,1),
('CHAS:R2','6 Review and measurement',720,'6.2','Value achieved against the business case','Has the value achieved been reviewed against the business case, and is it on target?','Is the project delivering the value promised?',
 'Repeat as required for the measurement phase: not on target means corrective action, then measure again.','Sales & Marketing','Project Sponsor','VALUE',NULL,2);

---------------------------------------------------------------------------------------------- the answers
DECLARE @A TABLE (AnsSet varchar(10), K varchar(40), Ord int, Formal nvarchar(200), Plain nvarchar(200), Score decimal(8,2), Risk varchar(20), Cmt bit);
INSERT @A VALUES
('STEP','DONE',10,'Done','Finished',100,'Low',0),
('STEP','PROGRESS',20,'In progress','Started, not finished yet',50,'Medium',0),
('STEP','NOTSTARTED',30,'Not started','Planned, not started',0,'Medium',0),
('STEP','NA',40,'Not needed for this project','Does not apply (say why)',NULL,NULL,1),
('GATE','APPROVED',10,'Approved','Decided: go ahead',100,'Low',0),
('GATE','WAITING',20,'Waiting for a decision','Not decided yet',0,'Medium',0),
('GATE','DECLINED',30,'Declined','Decided: not this way (say what happens next)',0,'High',1),
('GATE','NA',40,'Not needed for this project','Does not apply (say why)',NULL,NULL,1),
('CR','NONE',10,'None raised','No change requests so far',100,'Low',0),
('CR','DECIDED',20,'Raised and decided','Every change request has been decided',100,'Low',0),
('CR','OPEN',30,'Raised, waiting for a decision','At least one is still open',50,'Medium',0),
('VALUE','ONTARGET',10,'On target','Delivering the value promised',100,'Low',0),
('VALUE','BELOW',20,'Below target: corrective action applied','Not yet delivering it; action taken',50,'High',1),
('VALUE','NOTYET',30,'Not measured yet','Too early to tell',0,'Medium',0);

---------------------------------------------------------------------------------------------- what each answer asks for
DECLARE @D TABLE (QK varchar(40), AK varchar(40), DK varchar(40), Ord int, Prompt nvarchar(500), Name nvarchar(100), Type varchar(20), Req bit, Help nvarchar(1000), Opts nvarchar(1000));
-- every activity: its dates (the Timeline reads START_ and FINISH_), and the document it produces
INSERT @D
SELECT q.K, t.AK, CONCAT(t.DK, '_', REPLACE(q.Num, '.', '_')), t.Ord, t.Prompt, t.Name, t.Type, t.Req, t.Help, NULL
FROM   @Q q
CROSS JOIN (VALUES
    ('DONE',       'START',  10, 'Started on',        'Start',  'Date', 0, 'For the timeline.'),
    ('DONE',       'FINISH', 20, 'Completed on',      'Finish', 'Date', 1, 'For the timeline.'),
    ('PROGRESS',   'START',  10, 'Started on',        'Start',  'Date', 1, 'For the timeline.'),
    ('PROGRESS',   'FINISH', 20, 'Planned finish',    'Finish', 'Date', 1, 'For the timeline: a finish in the past shows it late.'),
    ('PROGRESS',   'OWNER',  30, 'Who is doing it?',  'Owner',  'Text', 0, NULL),
    ('NOTSTARTED', 'START',  10, 'Planned start',     'Start',  'Date', 0, 'For the timeline.'),
    ('NOTSTARTED', 'FINISH', 20, 'Planned finish',    'Finish', 'Date', 0, 'For the timeline.'),
    ('NA',         'WHYNA',  10, 'Why is it not needed?', 'Reason', 'TextLong', 1, NULL)
) t (AK, DK, Ord, Prompt, Name, Type, Req, Help)
WHERE  q.AnsSet = 'STEP';
INSERT @D
SELECT q.K, 'DONE', CONCAT('DOC_', REPLACE(q.Num, '.', '_')), 30, CONCAT('Upload the ', LOWER(LEFT(q.Doc, 1)), SUBSTRING(q.Doc, 2, 100)), q.Doc, 'Upload', 0, NULL, NULL
FROM   @Q q WHERE q.AnsSet = 'STEP' AND q.Doc IS NOT NULL;
-- every gate: the decision date (a milestone on the timeline), who decided, and on a decline what happens next
INSERT @D
SELECT q.K, t.AK, CONCAT(t.DK, '_', REPLACE(q.Num, '.', '_')), t.Ord, t.Prompt, t.Name, t.Type, t.Req, t.Help, NULL
FROM   @Q q
CROSS JOIN (VALUES
    ('APPROVED', 'DECIDED', 10, 'Date of the decision',       'Decided',    'Date', 1, 'A milestone on the timeline.'),
    ('APPROVED', 'WHO',     20, 'Decided by',                 'Decided by', 'Text', 0, NULL),
    ('WAITING',  'DECIDED', 10, 'When is the decision due?',  'Decided',    'Date', 0, 'A milestone on the timeline: a date in the past shows it late.'),
    ('DECLINED', 'DECIDED', 10, 'Date of the decision',       'Decided',    'Date', 1, NULL),
    ('DECLINED', 'NEXT',    20, 'Why, and what happens next?', 'Next step', 'TextLong', 1, 'e.g. the business case is revised, or a change request is raised instead.'),
    ('NA',       'WHYNA',   10, 'Why is it not needed?',      'Reason',     'TextLong', 1, NULL)
) t (AK, DK, Ord, Prompt, Name, Type, Req, Help)
WHERE  q.AnsSet = 'GATE';
INSERT @D
SELECT q.K, 'APPROVED', CONCAT('DOC_', REPLACE(q.Num, '.', '_')), 30, CONCAT('Upload the ', LOWER(LEFT(q.Doc, 1)), SUBSTRING(q.Doc, 2, 100)), q.Doc, 'Upload', 0, NULL, NULL
FROM   @Q q WHERE q.AnsSet = 'GATE' AND q.Doc IS NOT NULL;
-- the data points along the way
INSERT @D VALUES
('CHAS:N1','DONE','NEED',5,'Describe the business need','Business need','TextLong',1,NULL,NULL),
('CHAS:N4','DONE','SMARTSHEET',30,'Smartsheet reference','Smartsheet reference','Text',0,NULL,NULL),
('CHAS:E3','APPROVED','PRIORITY',25,'Priority the Project Board gave it','Priority','Choice',1,NULL,'Critical|High|Medium|Low'),
('CHAS:E4','DONE','PROJECTSITE',30,'Link to the project site','Project site','Text',0,NULL,NULL),
('CHAS:E6','DONE','BP',30,'Business Partner','Business Partner','Text',1,NULL,NULL),
('CHAS:E6','DONE','PO',40,'Product Owner','Product Owner','Text',1,NULL,NULL),
('CHAS:D3','DONE','SPRINTS',40,'Estimated sprints (two weeks each)','Estimated sprints','Number',1,'From the estimates (sprints in half days).',NULL),
('CHAS:D3','DONE','BUDGET',50,'Budget (£)','Budget','Number',1,'Budget 1 in the discovery deck.',NULL),
('CHAS:D3','DONE','MVP',60,'What is the MVP?','MVP','TextLong',0,NULL,NULL),
('CHAS:D6','DONE','DASHBOARD',30,'Link to the project dashboard','Dashboard','Text',0,NULL,NULL),
('CHAS:V7','PROGRESS','SPRINTSDONE',40,'Sprints completed so far','Sprints completed','Number',1,NULL,NULL),
('CHAS:V7','DONE','SPRINTSDONE',40,'Sprints completed','Sprints completed','Number',1,NULL,NULL),
('CHAS:V9','DECIDED','CRCOUNT',10,'How many change requests?','Change requests','Number',1,NULL,NULL),
('CHAS:V9','DECIDED','CRIMPACT',20,'Their combined impact (e.g. days or £)','Change impact','TextLong',0,NULL,NULL),
('CHAS:V9','OPEN','CRCOUNT',10,'How many change requests?','Change requests','Number',1,NULL,NULL),
('CHAS:V9','OPEN','CROPEN',20,'Which are still open, and their estimated impact?','Open change requests','TextLong',1,NULL,NULL),
('CHAS:V9','OPEN','DECIDED_4_9',30,'When are they due to be decided?','Decided','Date',0,'A milestone on the timeline.',NULL),
('CHAS:T1','APPROVED','CABREF',25,'CAB reference','CAB reference','Text',0,NULL,NULL),
('CHAS:T4','DONE','WARRANTYEND',40,'Warranty period ends on','Warranty end','Date',1,NULL,NULL),
('CHAS:T4','PROGRESS','WARRANTYEND',40,'Warranty period ends on','Warranty end','Date',1,NULL,NULL),
('CHAS:R1','DONE','BASEVALUE',30,'Base value from the business case (£ a year)','Base value','Number',1,NULL,NULL),
('CHAS:R1','DONE','MEASURE',40,'How is the value measured?','Measure','TextLong',1,'From the benefits tracker and measurement strategy (3.2).',NULL),
('CHAS:R2','ONTARGET','VALUENOW',10,'Value achieved so far (£ a year)','Value achieved','Number',1,NULL,NULL),
('CHAS:R2','ONTARGET','REVIEWED',20,'Date of this review','Reviewed','Date',1,NULL,NULL),
('CHAS:R2','BELOW','VALUENOW',10,'Value achieved so far (£ a year)','Value achieved','Number',1,NULL,NULL),
('CHAS:R2','BELOW','REVIEWED',20,'Date of this review','Reviewed','Date',1,NULL,NULL),
('CHAS:R2','BELOW','ACTION',30,'What corrective action has been applied?','Corrective action','TextLong',1,NULL,NULL),
('CHAS:R2','NOTYET','DECIDED_6_2',10,'When will it first be measured?','Decided','Date',0,'A milestone on the timeline.',NULL);

---------------------------------------------------------------------------------------------- build it
BEGIN TRAN;
INSERT INTO ACE.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
       PublishStatusID, PublisherOrganisationsID, Price, Currency, Created, CreatedBy)
VALUES (@Active, @Org, @Lib, @Name,
        N'CHAS''s end-to-end delivery process (v1.1, November 2022) as a playbook: one workbook per project, taking it from the business need through evaluation, discovery, delivery, transition to live, and the review of the value it delivers. Each activity and decision gate in order, with the team responsible, its dates and the documents it produces. The workbook''s Timeline shows the project as a Gantt chart.',
        N'A project through CHAS''s delivery process: every step, gate, owner, date and document, with a Gantt timeline.',
        N'CHAS End to End Delivery Process', 'v1.1 (November 2022)', 1, 0, ACE.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Now, @By);
SELECT TOP 1 @P = PlaybooksID FROM ACE.Playbooks WHERE OrganisationsID = @Org AND LevelID = @Lib AND ShortName = @Name ORDER BY ID DESC;
INSERT INTO ACE.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question,
       Guidance, RequirementBasisID, Weighting, ImpactID, ResponsibleGroup, AccountableGroup, IsIncluded, ChangedInVersion, Created, CreatedBy)
SELECT @Active, @Org, @P, q.K, q.Sec, q.Ord, q.Num, q.Title, q.Formal, q.Plain, q.Guidance, ACE.KW('RequirementBasis', 'Explicit'), q.W,
       ACE.KW('Impact', CASE WHEN q.AnsSet IN ('GATE', 'VALUE') THEN 'High' ELSE 'Medium' END), q.R, q.A, 1, '1.0', @Now, @By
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
EXEC ACE.Notes_Log 'Playbooks', @P, N'Version 1.0 written from the CHAS End to End Delivery Process v1.1 (November 2022) diagram: six phases, every activity and gate, the team responsible, dates for the timeline and the documents each step produces.', NULL, @By;
IF (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P) <> (SELECT COUNT(*) FROM @Q)
   OR EXISTS (SELECT 1 FROM @D d WHERE NOT EXISTS (SELECT 1 FROM ACE.Playbooks_AnswerData x WHERE x.PlaybooksID = @P AND x.DataKey = d.DK))
BEGIN ROLLBACK; RAISERROR('A question or item did not match its answer: nothing was written.', 16, 1); RETURN; END
DECLARE @Msg nvarchar(400) = CONCAT('CHAS End-to-End Delivery: ', (SELECT COUNT(*) FROM ACE.Playbooks_Questions WHERE PlaybooksID = @P), ' steps, ',
        (SELECT COUNT(*) FROM ACE.Playbooks_Answers WHERE PlaybooksID = @P), ' answers, ', (SELECT COUNT(*) FROM ACE.Playbooks_AnswerData WHERE PlaybooksID = @P), ' items.');
PRINT @Msg;
COMMIT;
