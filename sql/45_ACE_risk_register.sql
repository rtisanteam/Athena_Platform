/*  45_ACE_risk_register.sql  (release 6.11.11.002 - the Risk Register playbook)

    A risk register built on the playbook engine: each risk is a WORKBOOK of the "Risk Register" playbook, so logging,
    assigning, answering, notes and history work as for any workbook. The method follows ISO/IEC 27001 6.1.2 / 8.2 and
    ISO/IEC 27005: identify the risk, assess it before controls (inherent), decide the treatment, assess what is left
    (residual), and monitor it.

      workbook name      the risk's title           workbook start   when it was identified
      workbook due date  its next review            workbook notes   the review journal

    1. The playbook "Risk Register" v1.0, published free in the library store by AthenaCE: 15 drop-down questions in
       five steps. Likelihood and impact are scored 1-5; the risk score is likelihood x impact (1-25):
           1-4 Low    5-9 Medium    10-16 High    20-25 Critical
    2. ACE.Risk_Reviews: a snapshot of the risk (scores, status, treatment) each time it is reviewed, for monitoring.
    3. Views (+ Portal_ versions, session organisation only):
           Risk_Register_View   one row per risk: category, owner, inherent and residual scores and ratings, treatment,
                                status, trend, next review and whether it is overdue
           Risk_Reviews_View    the review log
    4. ACE.Risk_Manage
           LOG        a new risk (anyone who can edit, not only Org Admins): adds the Risk Register to the organisation's
                      collections if it is not there yet, and starts the risk's workbook
           REVIEWED   records a review: snapshot to Risk_Reviews, the next review date, and a note in the journal
    5. Demo: six risks for ACE-DemoClient, with earlier reviews.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. the playbook
DECLARE @Name varchar(60) = 'Risk Register', @Version varchar(10) = '1.0',
        @Owner nvarchar(20) = ACE.GETOrganisationID('GETID', '/AthenaCE'),
        @Active nvarchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Now datetime = GETDATE(), @Lib nvarchar(20);

IF EXISTS (SELECT 1 FROM ACE.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version)
    PRINT CONCAT(@Name, ' v', @Version, ' is already in the library.');
ELSE
BEGIN
    DECLARE @Q TABLE (Ref varchar(10), Ord int, Sec varchar(60), Title varchar(60), Question varchar(400), Plain varchar(600), Guide varchar(400),
                      Cat varchar(60), Grp varchar(60), Resp varchar(20), Acc varchar(60), Informed varchar(20), Impact varchar(10), Risk nvarchar(400));
    INSERT @Q VALUES
    ('1.1',  10, '1 Identify the risk', 'Kind of risk',
     'What kind of risk is this? Describe it as cause, event and consequence.',
     'What could go wrong? Pick the closest kind and describe it in a sentence or two.',
     'For example: "Staff reuse passwords (cause), so an attacker takes over an email account (event), and sends fake invoices to customers (consequence)."',
     'Identify', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', 'A risk that is not clearly described cannot be owned or treated.'),
    ('1.2',  20, '1 Identify the risk', 'What is affected',
     'Which information, asset or service would be affected?',
     'What would be hit if this happened?',
     'Name the system, data or service in the comment, e.g. "the customer database".',
     'Identify', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Low', 'Without knowing what is affected, the impact cannot be judged.'),
    ('1.3',  30, '1 Identify the risk', 'Confidentiality, integrity or availability',
     'Would the risk affect the confidentiality, integrity or availability of the information?',
     'Would information be seen by the wrong people, changed, or not there when needed?',
     'Confidentiality: seen by people who should not. Integrity: changed or corrupted. Availability: not there when needed.',
     'Identify', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Low', NULL),
    ('1.4',  40, '1 Identify the risk', 'Risk owner',
     'Who owns this risk: who is accountable for deciding how it is treated?',
     'Who is in charge of this risk? Put their name in the comment.',
     'ISO 27001 6.1.2 c) 2): every risk has an owner with the authority to manage it.',
     'Identify', 'Executive', 'Managing Director', 'Board', 'Top Management', 'High', 'A risk without an owner is nobody''s job, so it is not managed.'),

    ('2.1',  50, '2 Assess before controls', 'Likelihood',
     'Ignoring the controls you have, how likely is this to happen?',
     'Without your current protections, how likely is it?',
     '1 Rare: less than once in 10 years. 2 Unlikely: once in 5-10 years. 3 Possible: once in 1-5 years. 4 Likely: about once a year. 5 Almost certain: more than once a year.',
     'Assess', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', NULL),
    ('2.2',  60, '2 Assess before controls', 'Impact',
     'Ignoring the controls you have, how bad would it be if it happened?',
     'Without your current protections, how bad would it be?',
     '1 Negligible: no real harm. 2 Minor: under 5k, a few hours lost. 3 Moderate: 5k-50k, a day lost, customers notice. 4 Major: 50k-250k, regulator involved. 5 Severe: over 250k, the business is threatened.',
     'Assess', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', NULL),

    ('3.1',  70, '3 Treat the risk', 'Existing controls',
     'How effective are the controls already in place? List them (e.g. ISO 27001 Annex A 5.15, 8.7).',
     'How well do your current protections work? Say which they are.',
     'Name the controls in the comment, with their Annex A references where you can.',
     'Treat', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', 'Controls that are assumed to work, but do not, leave the risk higher than it looks.'),
    ('3.2',  80, '3 Treat the risk', 'Treatment decision',
     'How will the risk be treated: reduce, accept, avoid or transfer it? Say why.',
     'What will you do about it?',
     'Reduce: add or improve controls. Accept: live with it (within appetite). Avoid: stop the activity. Transfer: share it, e.g. insurance or a supplier contract.',
     'Treat', 'Executive', 'Managing Director', 'Board', 'Top Management', 'High', 'Without a decision, the risk drifts and nobody acts.'),
    ('3.3',  90, '3 Treat the risk', 'Treatment actions',
     'How far along are the treatment actions? Say what they are, who does them and by when.',
     'Are the agreed actions done?',
     'This is the risk treatment plan (ISO 27001 6.1.3 e)).',
     'Treat', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'High', 'Agreed actions that are not done leave the risk where it was.'),

    ('4.1', 100, '4 Residual risk', 'Residual likelihood',
     'With the controls and the treatment in place, how likely is it now?',
     'With your protections, how likely is it now?',
     'Use the same scale as 2.1.',
     'Assess', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', NULL),
    ('4.2', 110, '4 Residual risk', 'Residual impact',
     'With the controls and the treatment in place, how bad would it be now?',
     'With your protections, how bad would it be now?',
     'Use the same scale as 2.2.',
     'Assess', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', NULL),
    ('4.3', 120, '4 Residual risk', 'Owner acceptance',
     'Has the risk owner accepted the residual risk?',
     'Is the risk owner happy with what is left?',
     'ISO 27001 6.1.3 f): risk owners approve the treatment plan and accept the residual risk.',
     'Assess', 'Executive', 'Managing Director', 'Board', 'Top Management', 'High', 'Residual risk that nobody has accepted is a decision nobody has made.'),

    ('5.1', 130, '5 Monitor', 'Status',
     'What is the status of this risk?',
     'Where is this risk now?',
     'Open: not yet treated. Being treated: actions under way. Monitored: treated or accepted, watched at each review. Closed: no longer applies (say why).',
     'Monitor', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Low', NULL),
    ('5.2', 140, '5 Monitor', 'Trend',
     'Since the last review, is the risk increasing, stable or decreasing?',
     'Is it getting better or worse?',
     'Consider new threats, incidents and near misses, and changes to the business.',
     'Monitor', 'Security', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', 'A rising risk that is not noticed is found out by an incident.'),
    ('5.3', 150, '5 Monitor', 'Incidents and near misses',
     'Has this risk caused an incident or near miss since the last review?',
     'Has this happened, or nearly happened, recently?',
     'Describe it in the comment, with the date and what was learned.',
     'Monitor', 'Security Operations', 'Security Lead', 'Managing Director', 'Top Management', 'Medium', NULL);

    DECLARE @C TABLE (Ref varchar(10), Ord int, Answer varchar(400), Score decimal(5,2), Req varchar(20));
    INSERT @C VALUES
    ('1.1', 1, 'Cyber attack', 100, 'Yes'), ('1.1', 2, 'Data loss or leak', 100, 'Yes'), ('1.1', 3, 'System failure or outage', 100, 'Yes'),
    ('1.1', 4, 'Supplier or third party', 100, 'Yes'), ('1.1', 5, 'People (error or misuse)', 100, 'Yes'),
    ('1.1', 6, 'Physical or environmental', 100, 'Yes'), ('1.1', 7, 'Legal, regulatory or contractual', 100, 'Yes'),
    ('1.2', 1, 'Information and data', 100, 'No'), ('1.2', 2, 'Software and services', 100, 'No'), ('1.2', 3, 'Hardware and devices', 100, 'No'),
    ('1.2', 4, 'Network', 100, 'No'), ('1.2', 5, 'People', 100, 'No'), ('1.2', 6, 'Premises', 100, 'No'), ('1.2', 7, 'Supplier service', 100, 'No'),
    ('1.3', 1, 'Confidentiality', 100, 'No'), ('1.3', 2, 'Integrity', 100, 'No'), ('1.3', 3, 'Availability', 100, 'No'), ('1.3', 4, 'More than one', 100, 'No'),
    ('1.4', 1, 'Managing Director', 100, 'Yes'), ('1.4', 2, 'Finance Manager', 100, 'Yes'), ('1.4', 3, 'IT Manager', 100, 'Yes'),
    ('1.4', 4, 'Security Lead', 100, 'Yes'), ('1.4', 5, 'HR Manager', 100, 'Yes'), ('1.4', 6, 'Operations Manager', 100, 'Yes'),
    ('2.1', 1, '1 - Rare', 100, 'No'), ('2.1', 2, '2 - Unlikely', 75, 'No'), ('2.1', 3, '3 - Possible', 50, 'No'), ('2.1', 4, '4 - Likely', 25, 'No'), ('2.1', 5, '5 - Almost certain', 0, 'No'),
    ('2.2', 1, '1 - Negligible', 100, 'No'), ('2.2', 2, '2 - Minor', 75, 'No'), ('2.2', 3, '3 - Moderate', 50, 'No'), ('2.2', 4, '4 - Major', 25, 'No'), ('2.2', 5, '5 - Severe', 0, 'No'),
    ('3.1', 1, 'Effective', 100, 'Yes'), ('3.1', 2, 'Partly effective', 50, 'Yes'), ('3.1', 3, 'None in place', 0, 'No'),
    ('3.2', 1, 'Reduce', 100, 'Yes'), ('3.2', 2, 'Accept', 100, 'Yes'), ('3.2', 3, 'Avoid', 100, 'Yes'), ('3.2', 4, 'Transfer', 100, 'Yes'),
    ('3.3', 1, 'Complete', 100, 'No'), ('3.3', 2, 'In progress', 50, 'Yes'), ('3.3', 3, 'Not started', 0, 'Yes'), ('3.3', 4, 'No action needed', 100, 'No'),
    ('4.1', 1, '1 - Rare', 100, 'No'), ('4.1', 2, '2 - Unlikely', 75, 'No'), ('4.1', 3, '3 - Possible', 50, 'No'), ('4.1', 4, '4 - Likely', 25, 'No'), ('4.1', 5, '5 - Almost certain', 0, 'No'),
    ('4.2', 1, '1 - Negligible', 100, 'No'), ('4.2', 2, '2 - Minor', 75, 'No'), ('4.2', 3, '3 - Moderate', 50, 'No'), ('4.2', 4, '4 - Major', 25, 'No'), ('4.2', 5, '5 - Severe', 0, 'No'),
    ('4.3', 1, 'Accepted by the risk owner', 100, 'No'), ('4.3', 2, 'Not yet accepted', 50, 'No'), ('4.3', 3, 'Rejected - more treatment needed', 0, 'Yes'),
    ('5.1', 1, 'Open', 100, 'No'), ('5.1', 2, 'Being treated', 100, 'No'), ('5.1', 3, 'Monitored', 100, 'No'), ('5.1', 4, 'Closed', 100, 'Yes'),
    ('5.2', 1, 'First assessment', 100, 'No'), ('5.2', 2, 'Increasing', 0, 'Yes'), ('5.2', 3, 'Stable', 100, 'No'), ('5.2', 4, 'Decreasing', 100, 'No'),
    ('5.3', 1, 'No', 100, 'No'), ('5.3', 2, 'Near miss', 50, 'Yes'), ('5.3', 3, 'Yes, an incident', 0, 'Yes');

    BEGIN TRAN;
    INSERT INTO ACE.Playbooks_Library (StatusID, OrganisationsID, pbName, pbVersion, pbDescription, Created, CreatedBy,
                                       pbListingStatus, pbSummary, pbListing, pbDownloadPrice, pbExecutionPrice, pbUpgradePrice, pbCurrency,
                                       pbPublished, pbPublishedBy)
    VALUES (@Active, @Owner, @Name, @Version,
            'A risk register for information security risks, following ISO/IEC 27001 6.1.2 / 8.2 and ISO/IEC 27005. Each risk is a workbook: identify it, score it before controls, decide the treatment, score what is left, and monitor it at each review.',
            @Now, 'Setup', 'Published',
            'Log, score and monitor your information security risks: likelihood x impact, treatment, owner sign-off and reviews.',
            'Keep your risk register in Athena-CE instead of a spreadsheet.

Each risk is logged in a minute and walked through five steps:
- identify it: what could go wrong, what is affected, and who owns it
- assess it before controls: likelihood and impact, scored 1 to 5
- treat it: reduce, accept, avoid or transfer, with the actions and who does them
- assess what is left: the residual likelihood and impact, accepted by the owner
- monitor it: status, trend, incidents and the next review date

The Risk register page shows every risk with its scores, a heat map before and after treatment, the reviews that are due, and a log of every review.

Free to use. Supports ISO/IEC 27001 clauses 6.1.2, 6.1.3 and 8.2.',
            0, 0, 0, 'GBP', @Now, 'Setup');
    SELECT @Lib = Playbooks_LibraryID FROM ACE.Playbooks_Library WHERE OrganisationsID = @Owner AND pbName = @Name AND pbVersion = @Version;

    INSERT INTO ACE.PlayBooks_Library_Questions (StatusID, Playbooks_LibraryID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber, pbqQuestion,
                                                 pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, Created, CreatedBy)
    SELECT @Active, @Lib, q.Sec, q.Title, q.Ord, q.Ref, q.Question, q.Guide, q.Plain, q.Grp, @Now, 'Setup' FROM @Q q ORDER BY q.Ord;

    DECLARE @Map TABLE (Ref varchar(10) PRIMARY KEY, QID nvarchar(20));
    INSERT @Map SELECT pbqQNumber, PlayBooks_Library_QuestionsID FROM ACE.PlayBooks_Library_Questions WHERE Playbooks_LibraryID = @Lib;
    IF (SELECT COUNT(*) FROM @Map) <> (SELECT COUNT(*) FROM @Q) RAISERROR('Not every question was loaded.', 16, 1);

    INSERT INTO ACE.PlayBooks_Library_Questions_Responses (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
    SELECT @Active, m.QID, c.Ord, c.Answer, c.Req, c.Score, NULL, @Now, 'Setup' FROM @C c JOIN @Map m ON m.Ref = c.Ref;

    INSERT INTO ACE.PlayBooks_Library_Questions_Categories (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqcCategoryName, Created, CreatedBy)
    SELECT @Active, @Owner, m.QID, q.Cat, @Now, 'Setup' FROM @Q q JOIN @Map m ON m.Ref = q.Ref;

    INSERT INTO ACE.PlayBooks_Library_Questions_Workflows (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqwResponsible, pbqwAccountable,
                                                           pbqwCommunicated, pbqwInformed, Created, CreatedBy)
    SELECT @Active, @Owner, m.QID, q.Resp, q.Acc, 'IT Manager', q.Informed, @Now, 'Setup' FROM @Q q JOIN @Map m ON m.Ref = q.Ref;

    INSERT INTO ACE.Playbooks_Library_Question_Rules (Playbooks_LibraryID, Reference, AnswerType, Impact, RiskStatement)
    SELECT @Lib, q.Ref, 'Choice', q.Impact, q.Risk FROM @Q q;
    COMMIT;
    DECLARE @Loaded int = (SELECT COUNT(*) FROM @Map);
    PRINT CONCAT(@Name, ' v', @Version, ' loaded: ', @Loaded, ' questions.');
END
GO

---------------------------------------------------------------------------------------------- 2. the review log
IF OBJECT_ID('ACE.Risk_Reviews') IS NULL
CREATE TABLE ACE.Risk_Reviews (
    ID              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Risk_Reviews PRIMARY KEY,
    OrganisationsID nvarchar(20)  NOT NULL,
    WorkbooksID     nvarchar(20)  NOT NULL,
    ReviewDate      datetime      NOT NULL,
    ReviewedBy      varchar(60)   NOT NULL,
    InherentScore   int           NULL,
    ResidualScore   int           NULL,
    ResidualRating  varchar(10)   NULL,
    Status          varchar(30)   NULL,
    Treatment       varchar(30)   NULL,
    Trend           varchar(30)   NULL,
    NextReview      date          NULL,
    Note            varchar(2000) NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Risk_Reviews_Workbook')
    CREATE INDEX IX_Risk_Reviews_Workbook ON ACE.Risk_Reviews (WorkbooksID, ReviewDate);
GO

---------------------------------------------------------------------------------------------- 3. views
CREATE OR ALTER FUNCTION ACE.Risk_Rating (@inScore int)
RETURNS varchar(10)
AS
--[Version 1.0  11/11/26  Rab / Claude  likelihood x impact (1-25): 1-4 Low, 5-9 Medium, 10-16 High, 20-25 Critical
BEGIN
    RETURN CASE WHEN @inScore IS NULL THEN NULL WHEN @inScore >= 20 THEN 'Critical' WHEN @inScore >= 10 THEN 'High'
                WHEN @inScore >= 5 THEN 'Medium' ELSE 'Low' END;
END
GO

CREATE OR ALTER VIEW ACE.Risk_Register_View AS
--[1.0  11/11/26  Rab / Claude  one row per risk (a workbook of the Risk Register playbook)]
WITH r AS (
    SELECT w.OrganisationsID, w.WorkbooksID, w.ID, Risk = w.WorkBookName, Identified = w.AssignedDate, NextReview = w.DueDate,
           w.TotalQuestions, w.CompletedQuestions, w.Created, w.Modified, Playbooks_CollectionID = w.PlayBooks_CollectionID
    FROM   ACE.Workbooks w
    JOIN   ACE.Playbooks_Collection c ON c.Playbooks_CollectionID = w.PlayBooks_CollectionID
    JOIN   ACE.Playbooks_Library    l ON l.Playbooks_LibraryID = c.Playbooks_LibraryID
    WHERE  l.pbName = 'Risk Register'
), a AS (
    SELECT v.WorkbooksID,
           Category       = MAX(CASE WHEN v.Reference = '1.1' THEN v.Answer END),
           Description    = MAX(CASE WHEN v.Reference = '1.1' THEN v.AnswerComment END),
           Affects        = MAX(CASE WHEN v.Reference = '1.2' THEN v.Answer END),
           AffectsDetail  = MAX(CASE WHEN v.Reference = '1.2' THEN v.AnswerComment END),
           CIA            = MAX(CASE WHEN v.Reference = '1.3' THEN v.Answer END),
           OwnerRole      = MAX(CASE WHEN v.Reference = '1.4' THEN v.Answer END),
           OwnerName      = MAX(CASE WHEN v.Reference = '1.4' THEN v.AnswerComment END),
           InhL           = MAX(CASE WHEN v.Reference = '2.1' THEN v.Answer END),
           InhI           = MAX(CASE WHEN v.Reference = '2.2' THEN v.Answer END),
           Controls       = MAX(CASE WHEN v.Reference = '3.1' THEN v.Answer END),
           ControlsDetail = MAX(CASE WHEN v.Reference = '3.1' THEN v.AnswerComment END),
           Treatment      = MAX(CASE WHEN v.Reference = '3.2' THEN v.Answer END),
           TreatmentWhy   = MAX(CASE WHEN v.Reference = '3.2' THEN v.AnswerComment END),
           Actions        = MAX(CASE WHEN v.Reference = '3.3' THEN v.Answer END),
           ActionsDetail  = MAX(CASE WHEN v.Reference = '3.3' THEN v.AnswerComment END),
           ResL           = MAX(CASE WHEN v.Reference = '4.1' THEN v.Answer END),
           ResI           = MAX(CASE WHEN v.Reference = '4.2' THEN v.Answer END),
           Acceptance     = MAX(CASE WHEN v.Reference = '4.3' THEN v.Answer END),
           Status         = MAX(CASE WHEN v.Reference = '5.1' THEN v.Answer END),
           Trend          = MAX(CASE WHEN v.Reference = '5.2' THEN v.Answer END),
           Incidents      = MAX(CASE WHEN v.Reference = '5.3' THEN v.Answer END),
           LastAnswered   = MAX(v.AnsweredDate)
    FROM   ACE.Workbooks_Answers_View v
    WHERE  v.WorkbooksID IN (SELECT WorkbooksID FROM r)
    GROUP  BY v.WorkbooksID
), s AS (
    SELECT r.*, a.Category, a.Description, a.Affects, a.AffectsDetail, a.CIA, a.OwnerRole, a.OwnerName, a.Controls, a.ControlsDetail,
           a.Treatment, a.TreatmentWhy, a.Actions, a.ActionsDetail, a.Acceptance, a.Status, a.Trend, a.Incidents, a.LastAnswered,
           InherentLikelihood = TRY_CAST(LEFT(a.InhL, 1) AS int), InherentImpact = TRY_CAST(LEFT(a.InhI, 1) AS int),
           ResidualLikelihood = TRY_CAST(LEFT(a.ResL, 1) AS int), ResidualImpact = TRY_CAST(LEFT(a.ResI, 1) AS int)
    FROM   r LEFT JOIN a ON a.WorkbooksID = r.WorkbooksID
)
SELECT s.OrganisationsID, s.WorkbooksID,
       RiskRef        = CONCAT('R-', RIGHT(CONCAT('000', ROW_NUMBER() OVER (PARTITION BY s.OrganisationsID ORDER BY s.ID)), 3)),
       s.Risk, s.Category, s.Description, s.Affects, s.AffectsDetail, s.CIA,
       Owner          = COALESCE(NULLIF(TRIM(s.OwnerName), ''), s.OwnerRole), s.OwnerRole,
       s.InherentLikelihood, s.InherentImpact,
       InherentScore  = s.InherentLikelihood * s.InherentImpact,
       InherentRating = ACE.Risk_Rating(s.InherentLikelihood * s.InherentImpact),
       s.Controls, s.ControlsDetail, s.Treatment, s.TreatmentWhy, s.Actions, s.ActionsDetail,
       s.ResidualLikelihood, s.ResidualImpact,
       ResidualScore  = s.ResidualLikelihood * s.ResidualImpact,
       ResidualRating = ACE.Risk_Rating(s.ResidualLikelihood * s.ResidualImpact),
       s.Acceptance,
       Status         = ISNULL(s.Status, 'Open'),
       s.Trend, s.Incidents, s.Identified, s.NextReview,
       ReviewOverdue  = CAST(CASE WHEN ISNULL(s.Status, 'Open') <> 'Closed' AND s.NextReview < CAST(GETDATE() AS date) THEN 1 ELSE 0 END AS bit),
       LastReviewed   = (SELECT MAX(x.ReviewDate) FROM ACE.Risk_Reviews x WHERE x.WorkbooksID = s.WorkbooksID),
       Reviews        = (SELECT COUNT(*) FROM ACE.Risk_Reviews x WHERE x.WorkbooksID = s.WorkbooksID),
       s.LastAnswered, s.TotalQuestions, s.CompletedQuestions,
       ProgressPct    = CASE WHEN s.TotalQuestions > 0 THEN CAST(100.0 * s.CompletedQuestions / s.TotalQuestions AS decimal(5,1)) ELSE 0 END,
       s.Playbooks_CollectionID
FROM   s;
GO
CREATE OR ALTER VIEW ACE.Portal_Risk_Register AS
SELECT * FROM ACE.Risk_Register_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20));
GO

CREATE OR ALTER VIEW ACE.Risk_Reviews_View AS
--[1.0  11/11/26  Rab / Claude  the review log, newest first by ReviewDate]
SELECT x.ID AS ReviewID, x.OrganisationsID, x.WorkbooksID, Risk = w.WorkBookName, x.ReviewDate, x.ReviewedBy,
       x.InherentScore, InherentRating = ACE.Risk_Rating(x.InherentScore), x.ResidualScore, x.ResidualRating,
       x.Status, x.Treatment, x.Trend, x.NextReview, x.Note
FROM   ACE.Risk_Reviews x JOIN ACE.Workbooks w ON w.WorkbooksID = x.WorkbooksID;
GO
CREATE OR ALTER VIEW ACE.Portal_Risk_Reviews AS
SELECT * FROM ACE.Risk_Reviews_View WHERE OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20));
GO

---------------------------------------------------------------------------------------------- 4. Risk_Manage
CREATE OR ALTER PROCEDURE ACE.Risk_Manage (
        @inCmd          varchar(20),                -- LOG | REVIEWED
        @inOrg          varchar(81)   = null,       -- LOG outside the portal: the organisation (code, ID or /Name)
        @inTitle        varchar(60)   = null,       -- LOG: the risk's title (its workbook name)
        @inIdentified   date          = null,       -- LOG: when it was identified (default today)
        @inWorkbookID   nvarchar(20)  = null,       -- REVIEWED: the risk
        @inNextReview   date          = null,       -- LOG (default in 3 months) / REVIEWED (required): the next review
        @inNote         varchar(2000) = null,       -- REVIEWED: what was reviewed and decided (goes to the journal)
        @inReviewDate   datetime      = null,       -- REVIEWED outside the portal (demo history); the portal uses now
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : the risk register: log a new risk (a workbook of the Risk Register playbook) and record its reviews
--[ChangeLog
--[1.0              11/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Lib nvarchar(20), @Owner nvarchar(20), @Col nvarchar(20), @ID bigint, @WB nvarchar(20),
        @Now datetime = getdate(), @SecError varchar(400)

if @inCmd not in ('LOG', 'REVIEWED') BEGIN raiserror('Unknown command %s - use LOG or REVIEWED.', 16, 1, @inCmd); return 1; END

set @Org = case when @inCmd = 'LOG' then coalesce(case when ACE.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) end,
                                                  ACE.GETOrganisationID('GETID', @inOrg))
                else ACE.Session_OrgOf('Workbook', @inWorkbookID) end
set @SecError = ACE.Session_Check('Risk_Manage', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)
if @Org is null BEGIN raiserror('Organisation or risk not found.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- LOG
if @inCmd = 'LOG' BEGIN
    set @inTitle = nullif(trim(@inTitle), '')
    if @inTitle is null BEGIN raiserror('Give the risk a short title.', 16, 1); return 1; END
    set @inIdentified = isnull(@inIdentified, cast(@Now as date))
    set @inNextReview = isnull(@inNextReview, dateadd(month, 3, @inIdentified))
    if @inNextReview < @inIdentified BEGIN raiserror('The next review is before the risk was identified.', 16, 1); return 1; END

    -- the newest published Risk Register, and the organisation's own copy of it (any version still in use)
    select top 1 @Lib = Playbooks_LibraryID, @Owner = OrganisationsID from ACE.Playbooks_Library
    where  pbName = 'Risk Register' and isnull(pbListingStatus, 'Published') = 'Published' order by pbPublished desc, ID desc
    if @Lib is null BEGIN raiserror('The Risk Register playbook is not in the library.', 16, 1); return 1; END
    select top 1 @Col = c.Playbooks_CollectionID from ACE.Playbooks_Collection c
    join   ACE.Playbooks_Library l on l.Playbooks_LibraryID = c.Playbooks_LibraryID
    where  c.OrganisationsID = @Org and c.pbRetired is null and l.pbName = 'Risk Register' order by c.ID desc

    if exists (select 1 from ACE.Workbooks w where w.PlayBooks_CollectionID = @Col and w.WorkBookName = @inTitle) BEGIN
        raiserror('There is already a risk called "%s".', 16, 1, @inTitle); return 1;
    END

    begin try
        -- Session_Check lets the store's copy steps through for this organisation while the risk is logged
        exec sp_set_session_context N'ACE.RiskLog', @Org
        BEGIN TRAN
            if @Col is null BEGIN
                if @Owner = @Org BEGIN
                    declare @C8 table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max))
                    insert @C8 exec ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @Lib, @Org, @inTitle = 'Risk Register'
                END
                ELSE BEGIN
                    insert into ACE.Library_Purchases (OrganisationsID, Playbooks_LibraryID, PublisherOrganisationsID, PurchaseType, Amount, Currency,
                                                       lpStatus, CollectionTitle, RequestedBy, Requested)
                    values (@Org, @Lib, @Owner, 'Download', 0, 'GBP', 'Free', 'Risk Register', @inBy, @Now)
                    set @ID = scope_identity()
                    exec ACE.Library_CompletePurchase @ID
                END
                select top 1 @Col = Playbooks_CollectionID from ACE.Playbooks_Collection
                where  OrganisationsID = @Org and Playbooks_LibraryID = @Lib and pbRetired is null order by ID desc
                if @Col is null raiserror('The Risk Register could not be added to your collections.', 16, 1)
            END

            insert into ACE.Library_Executions (OrganisationsID, Playbooks_LibraryID, PublisherOrganisationsID, Playbooks_CollectionID, Amount, Currency,
                                                leStatus, WorkbookRequest, RequestedBy, Requested)
            select @Org, c.Playbooks_LibraryID, isnull(l.OrganisationsID, @Org), @Col, 0, 'GBP', 'Free',
                   (select WorkbookName = @inTitle, StartDate = @inIdentified, DueDate = @inNextReview for json path, without_array_wrapper),
                   @inBy, @Now
            from   ACE.Playbooks_Collection c left join ACE.Playbooks_Library l on l.Playbooks_LibraryID = c.Playbooks_LibraryID
            where  c.Playbooks_CollectionID = @Col
            set @ID = scope_identity()
            exec ACE.Library_CompleteExecution @ID
            select @WB = WorkbooksID from ACE.Library_Executions where ID = @ID
            if @WB is null raiserror('The risk''s workbook could not be created.', 16, 1)
        COMMIT
        exec sp_set_session_context N'ACE.RiskLog', null
    end try
    begin catch
        if @@trancount > 0 rollback
        exec sp_set_session_context N'ACE.RiskLog', null;
        throw
    end catch

    select * from ACE.Risk_Register_View where WorkbooksID = @WB
    return 0
END

---------------------------------------------------------------------------------------------- REVIEWED
if @inCmd = 'REVIEWED' BEGIN
    if not exists (select 1 from ACE.Risk_Register_View where WorkbooksID = @inWorkbookID) BEGIN
        raiserror('That is not a risk in the register.', 16, 1); return 1;
    END
    declare @When datetime = case when ACE.Session_IsPortal() = 1 then @Now else isnull(@inReviewDate, @Now) end
    if @inNextReview is null BEGIN raiserror('Give the date of the next review.', 16, 1); return 1; END
    if @inNextReview < cast(@When as date) BEGIN raiserror('The next review must be after this one.', 16, 1); return 1; END
    set @inNote = nullif(trim(@inNote), '')

    BEGIN TRAN
        insert into ACE.Risk_Reviews (OrganisationsID, WorkbooksID, ReviewDate, ReviewedBy, InherentScore, ResidualScore, ResidualRating,
                                      Status, Treatment, Trend, NextReview, Note)
        select OrganisationsID, WorkbooksID, @When, @inBy, InherentScore, ResidualScore, ResidualRating, Status, Treatment, Trend, @inNextReview, @inNote
        from   ACE.Risk_Register_View where WorkbooksID = @inWorkbookID
        set @ID = scope_identity()
        update ACE.Workbooks set DueDate = @inNextReview, Modified = @Now, ModifiedBy = left(@inBy, 20) where WorkbooksID = @inWorkbookID
    COMMIT
    -- the note also goes into the risk's journal (its workbook notes); its result is not passed back
    declare @Saved table (Notes varchar(max), Saved bit)
    if @inNote is not null
        insert @Saved exec ACE.Notes_Save 'Workbook', @inWorkbookID, @inNote, @inBy

    select * from ACE.Risk_Reviews_View where ReviewID = @ID
    return 0
END
GO

DELETE ACE.Security_Permissions WHERE ProcName = 'Risk_Manage';
INSERT INTO ACE.Security_Permissions (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
VALUES ('Risk_Manage', 'LOG',      'Write', 'Anyone who can edit can log a risk', GETDATE(), 'System'),
       ('Risk_Manage', 'REVIEWED', 'Write', 'Anyone who can edit can record a review', GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- 5. demo: ACE-DemoClient's risks
IF ACE.GETOrganisationID('GETID', 'ACEDEMO') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM ACE.Risk_Register_View WHERE OrganisationsID = ACE.GETOrganisationID('GETID', 'ACEDEMO'))
BEGIN
    DECLARE @R TABLE (N int, Title varchar(60), Identified date, NextReview date);
    INSERT @R VALUES
    (1, 'Phishing leads to email account takeover',     '2026-06-02', '2026-12-02'),
    (2, 'Ransomware encrypts the file server',          '2026-06-02', '2026-11-04'),
    (3, 'Cloud payroll supplier suffers a breach',      '2026-07-15', '2027-01-15'),
    (4, 'Laptop with customer data lost or stolen',     '2026-08-20', '2026-11-20'),
    (5, 'Single IT administrator is unavailable',       '2026-09-10', '2026-12-10'),
    (6, 'Office flood damages the server room',         '2026-06-02', '2027-06-02');

    DECLARE @A TABLE (N int, Ref varchar(10), Answer varchar(400), Comment varchar(2000));
    INSERT @A VALUES
    (1,'1.1','Cyber attack','Staff reuse passwords and fall for phishing (cause), so an attacker takes over a mailbox (event) and sends fake invoices to our customers (consequence).'),
    (1,'1.2','Information and data','Microsoft 365 mailboxes'), (1,'1.3','Confidentiality',NULL), (1,'1.4','IT Manager','Sam Patel'),
    (1,'2.1','4 - Likely',NULL), (1,'2.2','4 - Major',NULL),
    (1,'3.1','Partly effective','Spam filtering (8.7), awareness training once a year (6.3). MFA only on admin accounts (5.17).'),
    (1,'3.2','Reduce','Above appetite: phishing is the most common attack on firms like ours.'),
    (1,'3.3','In progress','MFA for every user by 30 Nov (Sam Patel); phishing simulation each quarter (HR).'),
    (1,'4.1','2 - Unlikely',NULL), (1,'4.2','4 - Major',NULL), (1,'4.3','Not yet accepted',NULL),
    (1,'5.1','Being treated',NULL), (1,'5.2','Decreasing',NULL), (1,'5.3','Near miss','12 Oct: a finance assistant reported a fake supplier bank-change email before paying it.'),

    (2,'1.1','Cyber attack','An unpatched server or a phishing email lets ransomware in (cause), the file server is encrypted (event), and we cannot work for days (consequence).'),
    (2,'1.2','Software and services','File server and shared drives'), (2,'1.3','Availability',NULL), (2,'1.4','IT Manager','Sam Patel'),
    (2,'2.1','3 - Possible',NULL), (2,'2.2','5 - Severe',NULL),
    (2,'3.1','Effective','Daily offline backups tested monthly (8.13), endpoint protection (8.7), patching within 14 days (8.8).'),
    (2,'3.2','Reduce','Severe impact, so kept under close watch even with good backups.'),
    (2,'3.3','Complete',NULL),
    (2,'4.1','2 - Unlikely',NULL), (2,'4.2','3 - Moderate',NULL), (2,'4.3','Accepted by the risk owner',NULL),
    (2,'5.1','Monitored',NULL), (2,'5.2','Stable',NULL), (2,'5.3','No',NULL),

    (3,'1.1','Supplier or third party','Our payroll provider is breached (event), exposing staff bank details and salaries (consequence).'),
    (3,'1.2','Supplier service','PayCloud payroll'), (3,'1.3','Confidentiality',NULL), (3,'1.4','Finance Manager','Priya Shah'),
    (3,'2.1','2 - Unlikely',NULL), (3,'2.2','4 - Major',NULL),
    (3,'3.1','Partly effective','Supplier holds ISO 27001; contract has a breach notification clause (5.20). No annual supplier review yet (5.22).'),
    (3,'3.2','Transfer','Cyber insurance covers notification costs; supplier contract carries liability.'),
    (3,'3.3','In progress','Add PayCloud to the annual supplier review (Priya Shah, by Jan 2027).'),
    (3,'4.1','2 - Unlikely',NULL), (3,'4.2','3 - Moderate',NULL), (3,'4.3','Accepted by the risk owner',NULL),
    (3,'5.1','Monitored',NULL), (3,'5.2','First assessment',NULL), (3,'5.3','No',NULL),

    (4,'1.1','Data loss or leak','A laptop is left on a train or stolen (event); customer files on it are exposed (consequence).'),
    (4,'1.2','Hardware and devices','Sales team laptops'), (4,'1.3','Confidentiality',NULL), (4,'1.4','Operations Manager','Tom Briggs'),
    (4,'2.1','4 - Likely',NULL), (4,'2.2','3 - Moderate',NULL),
    (4,'3.1','None in place',NULL),
    (4,'3.2','Reduce','Laptops are not encrypted and two have been lost in the last year.'),
    (4,'3.3','Not started','Turn on BitLocker and remote wipe for all laptops (Sam Patel, by 15 Dec).'),

    (5,'1.1','People (error or misuse)','Only one person knows how our systems are set up (cause); if they are off or leave (event), nobody can fix an outage (consequence).'),
    (5,'1.2','People','IT administration'), (5,'1.3','Availability',NULL), (5,'1.4','Managing Director','Alex Morgan'),
    (5,'2.1','3 - Possible',NULL), (5,'2.2','4 - Major',NULL),
    (5,'3.1','Partly effective','Some passwords are in the password manager (5.17); no written runbooks.'),
    (5,'3.2','Reduce','Key-person dependency is above appetite.'),
    (5,'3.3','In progress','Document the top 10 admin tasks; managed IT support contract as cover (Alex Morgan, by Feb 2027).'),
    (5,'4.1','2 - Unlikely',NULL), (5,'4.2','3 - Moderate',NULL), (5,'4.3','Not yet accepted',NULL),
    (5,'5.1','Being treated',NULL), (5,'5.2','Increasing','Sam is on paternity leave from January.'), (5,'5.3','No',NULL),

    (6,'1.1','Physical or environmental','A burst pipe or flood (event) damages the server room on the ground floor (consequence).'),
    (6,'1.2','Premises','Ground-floor server room'), (6,'1.3','Availability',NULL), (6,'1.4','Operations Manager','Tom Briggs'),
    (6,'2.1','1 - Rare',NULL), (6,'2.2','4 - Major',NULL),
    (6,'3.1','Effective','Servers on raised racks, water sensor alarm (7.5), backups held off site (8.13).'),
    (6,'3.2','Accept','Rare and well protected: within appetite.'),
    (6,'3.3','No action needed',NULL),
    (6,'4.1','1 - Rare',NULL), (6,'4.2','2 - Minor',NULL), (6,'4.3','Accepted by the risk owner',NULL),
    (6,'5.1','Monitored',NULL), (6,'5.2','Stable',NULL), (6,'5.3','No',NULL);

    DECLARE @n int, @t varchar(60), @i date, @nr date, @wb nvarchar(20), @ref varchar(10), @ans varchar(400), @com varchar(2000);
    DECLARE @Logged TABLE (N int, WB nvarchar(20));
    DECLARE @X TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max));
    DECLARE rc CURSOR LOCAL FAST_FORWARD FOR SELECT N, Title, Identified, NextReview FROM @R ORDER BY N;
    OPEN rc; FETCH NEXT FROM rc INTO @n, @t, @i, @nr;
    WHILE @@FETCH_STATUS = 0 BEGIN
        EXEC ACE.Risk_Manage 'LOG', @inOrg = 'ACEDEMO', @inTitle = @t, @inIdentified = @i, @inNextReview = @nr, @inBy = 'Setup';
        INSERT @Logged SELECT @n, WorkbooksID FROM ACE.Workbooks w
        WHERE  w.OrganisationsID = ACE.GETOrganisationID('GETID', 'ACEDEMO') AND w.WorkBookName = @t;
        FETCH NEXT FROM rc INTO @n, @t, @i, @nr;
    END
    CLOSE rc; DEALLOCATE rc;

    DECLARE ac CURSOR LOCAL FAST_FORWARD FOR SELECT l.WB, a.Ref, a.Answer, a.Comment FROM @A a JOIN @Logged l ON l.N = a.N ORDER BY a.N, a.Ref;
    OPEN ac; FETCH NEXT FROM ac INTO @wb, @ref, @ans, @com;
    WHILE @@FETCH_STATUS = 0 BEGIN
        EXEC ACE.Workbooks_Answer_Manage 'ANSWER', @inWorkbookID = @wb, @inReference = @ref, @inResponse = @ans, @inComment = @com, @inAnsweredBy = 'Setup';
        FETCH NEXT FROM ac INTO @wb, @ref, @ans, @com;
    END
    CLOSE ac; DEALLOCATE ac;

    -- earlier reviews, so the log and the trend have some history
    DECLARE @w1 nvarchar(20) = (SELECT WB FROM @Logged WHERE N = 1), @w2 nvarchar(20) = (SELECT WB FROM @Logged WHERE N = 2),
            @w6 nvarchar(20) = (SELECT WB FROM @Logged WHERE N = 6);
    INSERT INTO ACE.Risk_Reviews (OrganisationsID, WorkbooksID, ReviewDate, ReviewedBy, InherentScore, ResidualScore, ResidualRating, Status, Treatment, Trend, NextReview, Note)
    VALUES (ACE.GETOrganisationID('GETID', 'ACEDEMO'), @w1, '2026-06-02 10:00', 'Setup', 16, 16, 'High',   'Open',          'Reduce', 'First assessment', '2026-09-02', 'Logged after the June phishing test: 1 in 4 staff clicked.'),
           (ACE.GETOrganisationID('GETID', 'ACEDEMO'), @w1, '2026-09-02 10:00', 'Setup', 16, 12, 'High',   'Being treated', 'Reduce', 'Decreasing',       '2026-12-02', 'MFA on admin accounts done; all-user MFA planned for November.'),
           (ACE.GETOrganisationID('GETID', 'ACEDEMO'), @w2, '2026-06-02 10:00', 'Setup', 15, 9,  'Medium', 'Being treated', 'Reduce', 'First assessment', '2026-08-04', 'Backups not yet tested.'),
           (ACE.GETOrganisationID('GETID', 'ACEDEMO'), @w2, '2026-08-04 10:00', 'Setup', 15, 6,  'Medium', 'Monitored',     'Reduce', 'Decreasing',       '2026-11-04', 'Restore test passed in 3 hours. Accepted by Sam Patel.'),
           (ACE.GETOrganisationID('GETID', 'ACEDEMO'), @w6, '2026-06-02 10:00', 'Setup', 4,  2,  'Low',    'Monitored',     'Accept', 'First assessment', '2027-06-02', 'Within appetite; review yearly.');
    PRINT 'Demo risks logged for ACE-DemoClient.';
END
GO

SELECT RiskRef, Risk, Owner, InherentScore, InherentRating, Treatment, ResidualScore, ResidualRating, Status, NextReview, ReviewOverdue, Reviews
FROM   ACE.Risk_Register_View ORDER BY OrganisationsID, RiskRef;
GO
