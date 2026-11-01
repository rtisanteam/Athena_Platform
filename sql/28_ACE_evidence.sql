/*  AthenaCE - evidence: the documents and data reports that prove each control, with background processing.

    Settings tables:
      ACE.Evidence_Types         Document (policy, plan, report) or DataReport (rows the portal converts to JSON);
                                 DataReports list their expected fields and may name a TaskQ type that processes them
      ACE.Evidence_Requirements  which evidence each question needs, by playbook name + question reference, so every
                                 version and every organisation's collection / workbook picks them up
    Data:
      ACE.Evidence_Uploads       one row per submission: workbook, question, type, file name and storage path (the portal
                                 keeps the file), Content (JSON rows for data reports), Parameters (JSON), status, summary,
                                 overall risk. Status: Stored (no processing) / Queued / Processing / Processed / Failed
      ACE.Evidence_Findings      the processed results: category, number of accounts / rows, risk score 0-10, detail
    ACE.Evidence_Submit          record a submission; data reports with a processor are queued on the TaskQ automatically
    ACE.Task_Evidence_ADPasswordAge   processes a directory user export (AD / Entra ID):
        fields AccountName, AccountType (User / Service / Admin), Enabled, PasswordLastSet, LastLogon
        policy age = Parameters.PolicyMaxAgeDays, else setting Risk_PasswordAge / DefaultPolicyDays (90)
        enabled accounts changed within the policy age -> Compliant (risk Compliant = 0); otherwise risk by account type:
        User 6, Service 8, Admin 10 (settings, keyword category Risk_PasswordAge); never-set passwords count as not changed;
        disabled accounts and unreadable rows are reported but not scored. Overall risk = highest scored category present.
    Views: Evidence_Uploads_View, Evidence_Findings_View, Workbooks_Evidence_View (per workbook question: required evidence,
           submissions, latest status and risk - one upload of a type covers every question in the workbook that needs it) and Portal_ versions filtered to the session's organisation.
    Phase 2 (AI pre-filling answers from uploaded policies) fits as another TaskQ type on Evidence_Uploads.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF OBJECT_ID('ACE.Evidence_Types') IS NULL
CREATE TABLE ACE.Evidence_Types (
    EvidenceType        varchar(50)   NOT NULL CONSTRAINT PK_Evidence_Types PRIMARY KEY,
    etName              varchar(100)  NOT NULL,
    etKind              varchar(20)   NOT NULL CONSTRAINT CK_Evidence_Types_Kind CHECK (etKind IN ('Document', 'DataReport')),
    etDescription       varchar(400)  NULL,
    etFields            varchar(1000) NULL,         -- DataReport: expected JSON field names, comma separated
    etProcessTaskType   varchar(50)   NULL,         -- DataReport: TaskQ type that processes a submission
    Enabled             bit           NOT NULL CONSTRAINT DF_Evidence_Types_Enabled DEFAULT 1
);

IF OBJECT_ID('ACE.Evidence_Requirements') IS NULL
CREATE TABLE ACE.Evidence_Requirements (
    PlaybookName        varchar(60)   NOT NULL,
    QuestionRef         varchar(10)   NOT NULL,
    EvidenceType        varchar(50)   NOT NULL,
    Required            bit           NOT NULL CONSTRAINT DF_Evidence_Requirements_Required DEFAULT 1,
    Notes               varchar(400)  NULL,
    CONSTRAINT PK_Evidence_Requirements PRIMARY KEY CLUSTERED (PlaybookName, QuestionRef, EvidenceType)
);

IF OBJECT_ID('ACE.Evidence_Uploads') IS NULL
CREATE TABLE ACE.Evidence_Uploads (
    ID                      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Evidence_Uploads PRIMARY KEY,
    Evidence_UploadsID      nvarchar(20)  NULL,
    OrganisationsID         nvarchar(20)  NOT NULL,
    WorkbooksID             varchar(20)   NOT NULL,
    Workbooks_AssignmentsID varchar(20)   NULL,
    QuestionRef             varchar(10)   NULL,
    EvidenceType            varchar(50)   NOT NULL,
    FileName                varchar(260)  NULL,
    StoragePath             varchar(1000) NULL,
    Content                 nvarchar(max) NULL,
    Parameters              nvarchar(max) NULL,
    euStatus                varchar(20)   NOT NULL CONSTRAINT CK_Evidence_Uploads_Status CHECK (euStatus IN ('Stored','Queued','Processing','Processed','Failed')),
    Summary                 nvarchar(4000) NULL,
    OverallRisk             decimal(4,1)  NULL,
    RowsProcessed           int           NULL,
    TaskQID                 bigint        NULL,
    SubmittedBy             varchar(60)   NULL,
    Submitted               datetime      NOT NULL,
    Processed               datetime      NULL
);

IF OBJECT_ID('ACE.Evidence_Findings') IS NULL
CREATE TABLE ACE.Evidence_Findings (
    ID                  bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Evidence_Findings PRIMARY KEY,
    EvidenceUploadID    bigint        NOT NULL,
    OrganisationsID     nvarchar(20)  NOT NULL,
    SortOrder           int           NOT NULL,
    Category            varchar(150)  NOT NULL,
    ItemCount           int           NOT NULL,
    RiskScore           decimal(4,1)  NULL,         -- NULL = reported, not scored
    Detail              nvarchar(2000) NULL
);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('ACE.Evidence_Findings') AND name = 'IX_Evidence_Findings_Upload')
    CREATE INDEX IX_Evidence_Findings_Upload ON ACE.Evidence_Findings (EvidenceUploadID);
GO

---------------------------------------------------------------------------------------------- settings
DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @SysOrg, @Active, 'ACE.Evidence_Findings', 'Risk_PasswordAge', k.kName, k.kDescription, k.kOrder, k.kValue, GETDATE(), 'System'
FROM   (VALUES ('Compliant',         'Changed within the policy age',            1,  0),
               ('User',              'User account not changed in time',         2,  6),
               ('Service',           'Service account not changed in time',      3,  8),
               ('Admin',             'Admin account not changed in time',        4, 10),
               ('DefaultPolicyDays', 'Policy age when the upload gives none',    5, 90)) k (kName, kDescription, kOrder, kValue)
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = 'Risk_PasswordAge' AND x.kName = k.kName);

MERGE ACE.Evidence_Types AS t
USING (VALUES
    ('InfoSecPolicy',        'Information security policy',               'Document',   'Approved, dated top-level policy',                     NULL, NULL),
    ('TopicPolicies',        'Topic-specific policies',                   'Document',   'Acceptable use, access control, cryptography etc.',    NULL, NULL),
    ('ISMSScope',            'ISMS scope statement',                      'Document',   'Locations, assets, processes and exclusions',          NULL, NULL),
    ('RiskMethodology',      'Risk assessment methodology',               'Document',   'Criteria for likelihood, impact and acceptance',       NULL, NULL),
    ('RiskRegister',         'Risk register',                             'DataReport', 'Current risks with owners and ratings',                'RiskID, Description, Owner, Likelihood, Impact, Rating, Treatment', NULL),
    ('RiskTreatmentPlan',    'Risk treatment plan',                       'Document',   'Actions, owners, dates and residual-risk sign-off',    NULL, NULL),
    ('PasswordPolicy',       'Password / authentication policy',          'Document',   'Password length, complexity, change interval, MFA',    NULL, NULL),
    ('AccessControlPolicy',  'Access control policy',                     'Document',   'Need-to-know, least privilege, joiners / leavers',     NULL, NULL),
    ('AD_UserExport',        'Directory user export (AD / Entra ID)',     'DataReport', 'All accounts with type, status, password last set and last logon',
                             'AccountName, AccountType, Enabled, PasswordLastSet, LastLogon', 'ProcessADPasswordAge'),
    ('AssetInventory',       'Asset inventory',                           'DataReport', 'Hardware, software, information and cloud services',   'AssetID, Name, Type, Owner, Classification, Location', NULL),
    ('TrainingRecords',      'Training records',                          'DataReport', 'Who completed which training and when',                'Person, Course, CompletedDate', NULL),
    ('BackupTestReport',     'Backup restore test report',                'Document',   'Evidence that restores were tested and worked',        NULL, NULL),
    ('VulnerabilityScan',    'Vulnerability scan / patch report',         'Document',   'Latest scan results and patch status',                 NULL, NULL),
    ('IncidentLog',          'Incident log',                              'DataReport', 'Security events and incidents with outcome',           'IncidentID, Date, Description, Severity, Status', NULL),
    ('SupplierRegister',     'Supplier register',                         'DataReport', 'Suppliers, services, data access and reviews',         'Supplier, Service, DataAccess, ContractReviewed', NULL),
    ('InternalAuditReport',  'Internal audit report',                     'Document',   'Audit programme, findings and follow-up',              NULL, NULL),
    ('ManagementReview',     'Management review minutes',                 'Document',   'Inputs, decisions and actions',                        NULL, NULL),
    ('BCPlan',               'Business continuity / DR plan',             'Document',   'Plans and the latest test results',                    NULL, NULL)
) AS s (EvidenceType, etName, etKind, etDescription, etFields, etProcessTaskType)
ON t.EvidenceType = s.EvidenceType
WHEN NOT MATCHED THEN INSERT (EvidenceType, etName, etKind, etDescription, etFields, etProcessTaskType)
                      VALUES (s.EvidenceType, s.etName, s.etKind, s.etDescription, s.etFields, s.etProcessTaskType);

DECLARE @pb varchar(60) = 'ISO/IEC 27001:2022 Information Security';
MERGE ACE.Evidence_Requirements AS t
USING (VALUES
    ('4.3',     'ISMSScope',           1), ('5.2',     'InfoSecPolicy',       1),
    ('6.1.2',   'RiskMethodology',     1), ('6.1.2',   'RiskRegister',        1),
    ('6.1.3',   'RiskTreatmentPlan',   1), ('8.2',     'RiskRegister',        1), ('8.3', 'RiskTreatmentPlan', 0),
    ('7.2',     'TrainingRecords',     0), ('7.3',     'TrainingRecords',     0),
    ('9.2',     'InternalAuditReport', 1), ('9.3',     'ManagementReview',    1),
    ('A.5.1',   'InfoSecPolicy',       1), ('A.5.1',   'TopicPolicies',       1),
    ('A.5.9',   'AssetInventory',      1), ('A.5.15',  'AccessControlPolicy', 1),
    ('A.5.16',  'AD_UserExport',       0), ('A.5.17',  'PasswordPolicy',      1), ('A.5.17', 'AD_UserExport', 1),
    ('A.5.18',  'AD_UserExport',       1), ('A.5.19',  'SupplierRegister',    1), ('A.5.22', 'SupplierRegister', 0),
    ('A.5.24',  'IncidentLog',         0), ('A.5.26',  'IncidentLog',         1), ('A.5.27', 'IncidentLog', 0),
    ('A.5.29',  'BCPlan',              0), ('A.5.30',  'BCPlan',              1),
    ('A.6.3',   'TrainingRecords',     1), ('A.8.2',   'AD_UserExport',       1), ('A.8.5', 'PasswordPolicy', 0),
    ('A.8.8',   'VulnerabilityScan',   1), ('A.8.13',  'BackupTestReport',    1)
) AS s (QuestionRef, EvidenceType, Required)
ON t.PlaybookName = @pb AND t.QuestionRef = s.QuestionRef AND t.EvidenceType = s.EvidenceType
WHEN NOT MATCHED THEN INSERT (PlaybookName, QuestionRef, EvidenceType, Required) VALUES (@pb, s.QuestionRef, s.EvidenceType, s.Required);

MERGE ACE.TaskQ_Types AS t
USING (VALUES ('ProcessADPasswordAge', 'Task_Evidence_ADPasswordAge', 'Summarise password-age risk from a directory user export', 3, 5)) AS s (TaskType, ProcName, Description, MaxAttempts, RetryMinutes)
ON t.TaskType = s.TaskType
WHEN NOT MATCHED THEN INSERT (TaskType, ProcName, Description, MaxAttempts, RetryMinutes) VALUES (s.TaskType, s.ProcName, s.Description, s.MaxAttempts, s.RetryMinutes);

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Evidence_Submit', '*', 'Write', 'submit evidence for a workbook question')) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- submit
CREATE OR ALTER PROCEDURE ACE.Evidence_Submit (
        @inWorkbookID       varchar(20),
        @inReference        varchar(10)   = null,   -- the workbook question it supports (e.g. A.5.17)
        @inEvidenceType     varchar(50),
        @inFileName         varchar(260)  = null,
        @inStoragePath      varchar(1000) = null,   -- where the portal stored the file
        @inContent          nvarchar(max) = null,   -- DataReport: JSON array of rows
        @inParameters       nvarchar(max) = null,   -- JSON, e.g. {"PolicyMaxAgeDays":90}
        @inBy               varchar(60)   = 'System'
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @SecError varchar(400) = ACE.Session_Check('Evidence_Submit', '*', ACE.Session_OrgOf('Workbook', @inWorkbookID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = ACE.Session_UserID()

declare @OrgID nvarchar(20), @AssignID varchar(20), @Kind varchar(20), @Task varchar(50), @ID bigint, @TaskQID bigint, @Now datetime = getdate()

select @OrgID = OrganisationsID from ACE.Workbooks where WorkbooksID = @inWorkbookID
if @OrgID is null BEGIN raiserror('Workbook %s not found.', 16, 1, @inWorkbookID); return 1; END
if @inReference is not null BEGIN
    select @AssignID = Workbooks_AssignmentsID from ACE.Workbooks_Assignments where WorkbooksID = @inWorkbookID and pbqQReference = @inReference
    if @AssignID is null BEGIN raiserror('Question %s is not in this workbook.', 16, 1, @inReference); return 1; END
END
select @Kind = etKind, @Task = etProcessTaskType from ACE.Evidence_Types where EvidenceType = @inEvidenceType and Enabled = 1
if @Kind is null BEGIN raiserror('Evidence type %s is unknown or disabled.', 16, 1, @inEvidenceType); return 1; END
if @Kind = 'DataReport' and (isjson(@inContent) = 0 or left(ltrim(@inContent), 1) <> '[') BEGIN
    raiserror('A data report needs its rows as a JSON array in @inContent.', 16, 1); return 1;
END
if @Kind = 'Document' and @inFileName is null and @inStoragePath is null BEGIN
    raiserror('A document needs @inFileName and / or @inStoragePath.', 16, 1); return 1;
END
if @inParameters is not null and isjson(@inParameters) = 0 BEGIN raiserror('@inParameters must be JSON.', 16, 1); return 1; END
if @Task is not null and not exists (select 1 from ACE.TaskQ_Types where TaskType = @Task and Enabled = 1) set @Task = null

BEGIN TRAN
    insert into ACE.Evidence_Uploads (OrganisationsID, WorkbooksID, Workbooks_AssignmentsID, QuestionRef, EvidenceType, FileName, StoragePath,
                                      Content, Parameters, euStatus, SubmittedBy, Submitted)
    values (@OrgID, @inWorkbookID, @AssignID, @inReference, @inEvidenceType, @inFileName, @inStoragePath,
            case when @Kind = 'DataReport' then @inContent end, @inParameters,
            case when @Task is null then 'Stored' else 'Queued' end, @inBy, @Now)
    set @ID = scope_identity()
    update ACE.Evidence_Uploads set Evidence_UploadsID = concat('EV', @ID) where ID = @ID

    if @Task is not null BEGIN
        insert into ACE.TaskQ (TaskType, OrganisationsID, Payload, Priority, RunAfter, tqStatus, RequestedBy, Requested)
        values (@Task, @OrgID, concat('{"EvidenceUploadID":', @ID, '}'), 3, @Now, 'Queued', @inBy, @Now)
        set @TaskQID = scope_identity()
        update ACE.Evidence_Uploads set TaskQID = @TaskQID where ID = @ID
    END
COMMIT

select EvidenceUploadID = @ID, Evidence_UploadsID = concat('EV', @ID), EvidenceType = @inEvidenceType,
       Status = case when @Task is null then 'Stored' else 'Queued' end, TaskQID = @TaskQID
return 0
GO

---------------------------------------------------------------------------------------------- processor: directory user export -> password-age risk
CREATE OR ALTER PROCEDURE ACE.Task_Evidence_ADPasswordAge (@inTaskQID bigint)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @UploadID bigint = cast(json_value((select Payload from ACE.TaskQ where ID = @inTaskQID), '$.EvidenceUploadID') as bigint),
        @OrgID nvarchar(20), @Content nvarchar(max), @Params nvarchar(max), @Policy int, @Now datetime = getdate(),
        @RiskOk decimal(4,1), @RiskUser decimal(4,1), @RiskSvc decimal(4,1), @RiskAdmin decimal(4,1), @Summary nvarchar(4000), @Overall decimal(4,1)

select @OrgID = OrganisationsID, @Content = Content, @Params = Parameters from ACE.Evidence_Uploads where ID = @UploadID
if @OrgID is null BEGIN raiserror('Evidence upload %I64d not found.', 16, 1, @UploadID); return 1; END

BEGIN TRY
    update ACE.Evidence_Uploads set euStatus = 'Processing' where ID = @UploadID

    -- settings
    declare @Sys nvarchar(20) = ACE.GETOrganisationID('GETID', '/System')
    select @RiskOk    = kSelectedValue from ACE.Keywords where OrganisationsID = @Sys and kCategoryName = 'Risk_PasswordAge' and kName = 'Compliant'
    select @RiskUser  = kSelectedValue from ACE.Keywords where OrganisationsID = @Sys and kCategoryName = 'Risk_PasswordAge' and kName = 'User'
    select @RiskSvc   = kSelectedValue from ACE.Keywords where OrganisationsID = @Sys and kCategoryName = 'Risk_PasswordAge' and kName = 'Service'
    select @RiskAdmin = kSelectedValue from ACE.Keywords where OrganisationsID = @Sys and kCategoryName = 'Risk_PasswordAge' and kName = 'Admin'
    select @Policy    = cast(kSelectedValue as int) from ACE.Keywords where OrganisationsID = @Sys and kCategoryName = 'Risk_PasswordAge' and kName = 'DefaultPolicyDays'
    set @Policy = coalesce(try_cast(json_value(@Params, '$.PolicyMaxAgeDays') as int), @Policy, 90)

    -- rows
    declare @Rows table (AccountName nvarchar(256), AccountType varchar(10), IsEnabled bit, PwdSet datetime2, Readable bit)
    insert into @Rows
    select  j.AccountName,
            case when j.AccountType like '%admin%' then 'Admin'
                 when j.AccountType like '%service%' or j.AccountType like '%svc%' then 'Service'
                 else 'User' end,
            case when lower(trim(isnull(j.Enabled, 'true'))) in ('true', '1', 'yes', 'y', 'enabled') then 1 else 0 end,
            try_convert(datetime2, nullif(trim(j.PasswordLastSet), '')),
            case when nullif(trim(j.AccountName), '') is null then 0
                 when nullif(trim(j.PasswordLastSet), '') is not null and try_convert(datetime2, j.PasswordLastSet) is null then 0
                 else 1 end
    from    openjson(@Content) with (
                AccountName     nvarchar(256) '$.AccountName',
                AccountType     nvarchar(50)  '$.AccountType',
                Enabled         nvarchar(10)  '$.Enabled',
                PasswordLastSet nvarchar(40)  '$.PasswordLastSet') j

    delete ACE.Evidence_Findings where EvidenceUploadID = @UploadID

    ;with r as (
        select  *, Stale = case when PwdSet is null or datediff(day, PwdSet, @Now) > @Policy then 1 else 0 end
        from    @Rows where Readable = 1 and IsEnabled = 1
    ),
    cats as (
        select 1 as SortOrder, concat('Compliant: password changed within ', @Policy, ' days') as Category,
               (select count(*) from r where Stale = 0) as ItemCount, @RiskOk as RiskScore, cast(null as nvarchar(2000)) as Detail
        union all
        select 2, concat('User accounts not changed within ', @Policy, ' days'),    (select count(*) from r where Stale = 1 and AccountType = 'User'),    @RiskUser,
               (select string_agg(cast(AccountName as nvarchar(max)), ', ') from (select top 50 AccountName from r where Stale = 1 and AccountType = 'User' order by PwdSet) x)
        union all
        select 3, concat('Service accounts not changed within ', @Policy, ' days'), (select count(*) from r where Stale = 1 and AccountType = 'Service'), @RiskSvc,
               (select string_agg(cast(AccountName as nvarchar(max)), ', ') from (select top 50 AccountName from r where Stale = 1 and AccountType = 'Service' order by PwdSet) x)
        union all
        select 4, concat('Admin accounts not changed within ', @Policy, ' days'),   (select count(*) from r where Stale = 1 and AccountType = 'Admin'),   @RiskAdmin,
               (select string_agg(cast(AccountName as nvarchar(max)), ', ') from (select top 50 AccountName from r where Stale = 1 and AccountType = 'Admin' order by PwdSet) x)
        union all
        select 5, 'Disabled accounts (not scored)', (select count(*) from @Rows where Readable = 1 and IsEnabled = 0), null, null
        union all
        select 6, 'Rows that could not be read (not scored)', (select count(*) from @Rows where Readable = 0), null, null
    )
    insert into ACE.Evidence_Findings (EvidenceUploadID, OrganisationsID, SortOrder, Category, ItemCount, RiskScore, Detail)
    select @UploadID, @OrgID, SortOrder, Category, ItemCount, RiskScore, Detail from cats where ItemCount > 0

    select  @Overall = isnull(max(RiskScore), 0) from ACE.Evidence_Findings where EvidenceUploadID = @UploadID and RiskScore is not null and ItemCount > 0
    select  @Summary = concat(
                (select count(*) from @Rows where Readable = 1 and IsEnabled = 1), ' enabled accounts checked against a ', @Policy, '-day policy: ',
                string_agg(concat(ItemCount, ' ', lower(left(Category, charindex(':', Category + ':') - 1)),
                                  case when RiskScore is not null then concat(' (risk ', cast(RiskScore as int), '/10)') else '' end), '; ')
                    within group (order by SortOrder),
                '. Overall risk ', cast(@Overall as int), '/10.')
    from    ACE.Evidence_Findings where EvidenceUploadID = @UploadID

    update  ACE.Evidence_Uploads
    set     euStatus = 'Processed', Processed = @Now, Summary = @Summary, OverallRisk = @Overall, RowsProcessed = (select count(*) from @Rows)
    where   ID = @UploadID
    update ACE.TaskQ set Result = @Summary where ID = @inTaskQID
END TRY
BEGIN CATCH
    declare @err nvarchar(2000) = error_message()
    if xact_state() <> 0 rollback
    update ACE.Evidence_Uploads set euStatus = 'Failed', Summary = concat('Processing failed: ', @err) where ID = @UploadID
    ;throw
END CATCH
return 0
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW ACE.Evidence_Uploads_View
as
select      u.ID                as  EvidenceUploadID,
            u.Evidence_UploadsID,
            Organisation        =   o.oName,
            u.OrganisationsID,
            w.WorkBookName,
            u.WorkbooksID,
            u.QuestionRef,
            u.EvidenceType,
            EvidenceName        =   t.etName,
            Kind                =   t.etKind,
            u.FileName,
            u.StoragePath,
            Status              =   u.euStatus,
            u.Summary,
            u.OverallRisk,
            u.RowsProcessed,
            Findings            =   ( select count(*) from ACE.Evidence_Findings f where f.EvidenceUploadID = u.ID ),
            u.SubmittedBy,
            u.Submitted,
            u.Processed,
            u.TaskQID,
            TaskStatus          =   q.tqStatus,
            TaskError           =   q.LastError
from        ACE.Evidence_Uploads    u
join        ACE.Organisations       o   on  o.OrganisationsID = u.OrganisationsID
join        ACE.Workbooks           w   on  w.WorkbooksID = u.WorkbooksID
left join   ACE.Evidence_Types      t   on  t.EvidenceType = u.EvidenceType
left join   ACE.TaskQ               q   on  q.ID = u.TaskQID
GO

CREATE OR ALTER VIEW ACE.Evidence_Findings_View
as
select      f.EvidenceUploadID,
            u.Evidence_UploadsID,
            Organisation        =   o.oName,
            f.OrganisationsID,
            u.WorkbooksID,
            u.QuestionRef,
            u.EvidenceType,
            f.SortOrder,
            f.Category,
            f.ItemCount,
            f.RiskScore,
            f.Detail,
            u.Processed
from        ACE.Evidence_Findings   f
join        ACE.Evidence_Uploads    u   on  u.ID = f.EvidenceUploadID
join        ACE.Organisations       o   on  o.OrganisationsID = f.OrganisationsID
GO

CREATE OR ALTER VIEW ACE.Workbooks_Evidence_View
as
select      w.WorkbooksID,
            w.WorkBookName,
            Organisation        =   o.oName,
            w.OrganisationsID,
            QuestionOrder       =   a.pbqQNumber,
            Reference           =   a.pbqQReference,
            Title               =   a.pbqSubSection,
            r.EvidenceType,
            EvidenceName        =   t.etName,
            Kind                =   t.etKind,
            r.Required,
            Submissions         =   ( select count(*) from ACE.Evidence_Uploads u where u.WorkbooksID = w.WorkbooksID and u.EvidenceType = r.EvidenceType ),
            SubmittedFor        =   lu.QuestionRef,
            LatestStatus        =   lu.euStatus,
            LatestSubmitted     =   lu.Submitted,
            LatestRisk          =   lu.OverallRisk,
            LatestSummary       =   lu.Summary,
            EvidenceStatus      =   case when lu.ID is null and r.Required = 1 then 'Missing'
                                         when lu.ID is null then 'Optional - not provided'
                                         when lu.euStatus in ('Queued', 'Processing') then 'Processing'
                                         when lu.euStatus = 'Failed' then 'Processing failed'
                                         else 'Provided' end
from        ACE.Workbooks               w
join        ACE.Organisations           o   on  o.OrganisationsID = w.OrganisationsID
join        ACE.Playbooks_Collection    c   on  c.Playbooks_CollectionID = w.PlayBooks_CollectionID
left join   ACE.Playbooks_Library       lib on  lib.Playbooks_LibraryID = c.Playbooks_LibraryID
join        ACE.Workbooks_Assignments   a   on  a.WorkbooksID = w.WorkbooksID
join        ACE.Evidence_Requirements   r   on  r.PlaybookName = coalesce(lib.pbName, c.pbName) and r.QuestionRef = a.pbqQReference
left join   ACE.Evidence_Types          t   on  t.EvidenceType = r.EvidenceType
outer apply ( select top 1 u.* from ACE.Evidence_Uploads u
              where u.WorkbooksID = w.WorkbooksID and u.EvidenceType = r.EvidenceType      -- one upload covers every question needing that type
              order by u.Submitted desc, u.ID desc ) lu
where       isnull(a.ChoiceAnswer, '') <> 'Not applicable'
GO

CREATE OR ALTER VIEW ACE.Portal_Evidence_Uploads   as select * from ACE.Evidence_Uploads_View   where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Evidence_Findings  as select * from ACE.Evidence_Findings_View  where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Workbooks_Evidence as select * from ACE.Workbooks_Evidence_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO


