/*  36_ACE_answer_types_reports.sql  (portal release 6.11.1.002)

    1. Answer types. A question in a library playbook can now be answered with:
         Choice    a drop-down (as before)
         Number    a value checked against a target, e.g. "after how many days are unused accounts disabled?" (target 45 or fewer)
         Document  an uploaded document (e.g. the password policy), with key questions attached to it (ParentReference)
       The rules live in ACE.Playbooks_Library_Question_Rules (one row per playbook question; no row = Choice), so the
       collection and workbook copies need no change: a workbook question finds its rule through its collection's playbook.
       Number and document answers are turned into one of the question's normal answers, so scoring, progress and the
       Statement of Applicability work exactly as before:
         Number    Meets the target (100) / Close to the target (50) / Outside the target (0)       ResponseSet_Measured
         Document  Provided (100) / In draft (50) / Not available (0)                                ResponseSet_Document
       New simple set: ResponseSet_YesNo  Yes (100) / Partly (50) / No (0).
       The value itself is kept on the workbook question: AnswerNumber, AnswerResult (Pass / Warn / Fail),
       AnswerFileName, AnswerFilePath.
         EXEC ACE.Workbooks_Answer_Value 'NUMBER',   @inAssignmentID, @inNumber = 120 [, @inComment]
         EXEC ACE.Workbooks_Answer_Value 'DOCUMENT', @inAssignmentID, @inFileName, @inStoragePath [, @inDocumentStatus = 'Provided']
         EXEC ACE.Workbooks_Answer_Value 'CLEAR',    @inAssignmentID          (any answer type)

    2. Each rule also says, in plain words, what the risk is if the answer is not good (RiskStatement), and how serious
       (Impact High / Medium / Low). The executive summary uses these.

    3. Report views (+ Portal_ versions, session organisation only):
         Workbooks_Report_Items_View       one row per workbook question: status Met / Partly met / Not met / Missing /
                                           Not applicable, group, category, risk level and statement
         Workbooks_Group_Progress_View     progress and results per group (Finance, Executive, IT ...)
         Workbooks_Category_Score_View     % achieved per category (the spider chart)
         Workbooks_Report_Summary_View     the headline numbers per workbook, with a RAG rating
         Workbooks_Question_Rules_View     a workbook question's answer type, unit, target and value (for the answer screen)
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- 1. answer sets
DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @K TABLE (kFieldName varchar(50), kCategoryName varchar(50), kName varchar(50), kDescription varchar(400), kOrder int, kValue real, kRequiresDetail bit);
INSERT @K VALUES
 ('pbqrResponse', 'ResponseSet_YesNo',    'Yes',                 'Yes',                 1, 100, 0),
 ('pbqrResponse', 'ResponseSet_YesNo',    'Partly',              'Partly',              2,  50, 1),
 ('pbqrResponse', 'ResponseSet_YesNo',    'No',                  'No',                  3,   0, 0),
 ('pbqrResponse', 'ResponseSet_Measured', 'Meets the target',    'Meets the target',    1, 100, 0),
 ('pbqrResponse', 'ResponseSet_Measured', 'Close to the target', 'Close to the target', 2,  50, 1),
 ('pbqrResponse', 'ResponseSet_Measured', 'Outside the target',  'Outside the target',  3,   0, 1),
 ('pbqrResponse', 'ResponseSet_Document', 'Provided',            'Provided',            1, 100, 0),
 ('pbqrResponse', 'ResponseSet_Document', 'In draft',            'In draft',            2,  50, 1),
 ('pbqrResponse', 'ResponseSet_Document', 'Not available',       'Not available',       3,   0, 0);
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, kRequiresDetail, Created, CreatedBy)
SELECT @SysOrg, @Active, k.kFieldName, k.kCategoryName, k.kName, k.kDescription, k.kOrder, k.kValue, k.kRequiresDetail, GETDATE(), 'System'
FROM   @K k
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords x WHERE x.OrganisationsID = @SysOrg AND x.kCategoryName = k.kCategoryName AND x.kName = k.kName);
GO

---------------------------------------------------------------------------------------------- 2. rules
IF OBJECT_ID('ACE.Playbooks_Library_Question_Rules') IS NULL
CREATE TABLE ACE.Playbooks_Library_Question_Rules (
    ID                  bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Playbooks_Library_Question_Rules PRIMARY KEY,
    Playbooks_LibraryID nvarchar(20)  NOT NULL,
    Reference           varchar(10)   NOT NULL,
    AnswerType          varchar(20)   NOT NULL CONSTRAINT CK_PLQR_AnswerType CHECK (AnswerType IN ('Choice','Number','Document')),
    ParentReference     varchar(10)   NULL,         -- a key question attached to this document question
    Unit                varchar(20)   NULL,         -- Number: days, minutes, characters, rules, people ...
    Direction           varchar(10)   NULL CONSTRAINT CK_PLQR_Direction CHECK (Direction IN ('Lower','Higher')),   -- which way is better
    PassValue           decimal(18,2) NULL,         -- Number: meets the target at this value (or better)
    WarnValue           decimal(18,2) NULL,         -- Number: close to the target at this value (or better)
    MinValue            decimal(18,2) NULL,         -- Number: allowed range
    MaxValue            decimal(18,2) NULL,
    EvidenceType        varchar(50)   NULL,         -- Document: the Evidence_Types entry the upload is filed under
    Impact              varchar(10)   NOT NULL CONSTRAINT DF_PLQR_Impact DEFAULT 'Medium'
                                       CONSTRAINT CK_PLQR_Impact CHECK (Impact IN ('High','Medium','Low')),
    RiskStatement       nvarchar(400) NULL,         -- plain words: what can go wrong if this is not in place
    CONSTRAINT UQ_PLQR UNIQUE (Playbooks_LibraryID, Reference)
);
GO

---------------------------------------------------------------------------------------------- answer values on the workbook question
-- added to the table and its Transactions_ archive in the same order (the MasterTrigger archives with SELECT *)
DECLARE @cols TABLE (Ord int, Col sysname, Def nvarchar(100));
INSERT @cols VALUES (1, 'AnswerNumber', 'decimal(18,2) NULL'), (2, 'AnswerResult', 'varchar(10) NULL'),
                    (3, 'AnswerFileName', 'varchar(260) NULL'), (4, 'AnswerFilePath', 'varchar(1000) NULL');
DECLARE @c sysname, @d nvarchar(100), @sql nvarchar(400);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT Col, Def FROM @cols ORDER BY Ord;
OPEN cc; FETCH NEXT FROM cc INTO @c, @d;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF COL_LENGTH('ACE.Workbooks_Assignments', @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.Workbooks_Assignments ADD ' + QUOTENAME(@c) + N' ' + @d; EXEC (@sql);
    END
    IF COL_LENGTH('ACE.Transactions_Workbooks_Assignments', @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.Transactions_Workbooks_Assignments ADD ' + QUOTENAME(@c) + N' ' + @d; EXEC (@sql);
    END
    FETCH NEXT FROM cc INTO @c, @d;
END
CLOSE cc; DEALLOCATE cc;
IF EXISTS (SELECT 1 FROM sys.columns b WHERE b.object_id = OBJECT_ID('ACE.Workbooks_Assignments')
           AND NOT EXISTS (SELECT 1 FROM sys.columns a WHERE a.object_id = OBJECT_ID('ACE.Transactions_Workbooks_Assignments')
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_Workbooks_Assignments no longer lines up with Workbooks_Assignments.', 16, 1);
GO

---------------------------------------------------------------------------------------------- rules for a workbook question
CREATE OR ALTER VIEW ACE.Workbooks_Question_Rules_View
as
select      a.OrganisationsID,
            a.WorkbooksID,
            a.Workbooks_AssignmentsID,
            Reference           =   a.pbqQReference,
            AnswerType          =   isnull(r.AnswerType, 'Choice'),
            r.ParentReference,
            r.Unit,
            r.Direction,
            r.PassValue,
            r.WarnValue,
            r.MinValue,
            r.MaxValue,
            r.EvidenceType,
            EvidenceName        =   et.etName,
            Impact              =   isnull(r.Impact, 'Medium'),
            r.RiskStatement,
            TargetText          =   case when r.AnswerType = 'Number' and r.PassValue is not null
                                         then concat(format(r.PassValue, '0.##'), ' ', r.Unit,
                                                     case r.Direction when 'Lower' then ' or fewer' else ' or more' end) end,
            a.AnswerNumber,
            a.AnswerResult,
            a.AnswerFileName,
            a.AnswerFilePath
from        ACE.Workbooks_Assignments           a
join        ACE.PlayBooks_Collection_Questions  q   on  q.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
join        ACE.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   ACE.Playbooks_Library_Question_Rules r  on  r.Playbooks_LibraryID = c.Playbooks_LibraryID and r.Reference = a.pbqQReference
left join   ACE.Evidence_Types                  et  on  et.EvidenceType = r.EvidenceType
GO
CREATE OR ALTER VIEW ACE.Portal_Workbooks_Rules as select * from ACE.Workbooks_Question_Rules_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- answering with a number or a document
CREATE OR ALTER PROCEDURE ACE.Workbooks_Answer_Value (
        @inCmd              varchar(20),                -- NUMBER | DOCUMENT | CLEAR
        @inAssignmentID     varchar(20),
        @inNumber           decimal(18,2)  = null,      -- NUMBER
        @inFileName         varchar(260)   = null,      -- DOCUMENT: the uploaded file's name
        @inStoragePath      varchar(1000)  = null,      -- DOCUMENT: where the portal stored it
        @inDocumentStatus   varchar(20)    = 'Provided',-- DOCUMENT: Provided / In draft / Not available
        @inComment          varchar(4000)  = null,
        @inBy               varchar(60)    = 'System'
)
as
--[Purpose : answer a Number or Document question; the value is checked against the rule and recorded as one of the
--[          question's normal answers (via Workbooks_Answer_Manage), so scoring works as for any other question
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Workbooks_Answer_Value', @inCmd, ACE.Session_OrgOf('Assignment', @inAssignmentID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @WB varchar(20), @Ref varchar(10), @Type varchar(20), @Unit varchar(20), @Dir varchar(10), @Pass decimal(18,2), @Warn decimal(18,2),
        @Min decimal(18,2), @Max decimal(18,2), @EvType varchar(50), @Target varchar(100), @QID nvarchar(20),
        @Result varchar(10), @Response varchar(400), @Comment varchar(4000), @Score decimal(5,2), @n varchar(40), @rc int

select  @WB = v.WorkbooksID, @Ref = v.Reference, @Type = v.AnswerType, @Unit = v.Unit, @Dir = v.Direction, @Pass = v.PassValue,
        @Warn = v.WarnValue, @Min = v.MinValue, @Max = v.MaxValue, @EvType = v.EvidenceType, @Target = v.TargetText,
        @QID = a.PlayBooks_Collection_QuestionsID
from    ACE.Workbooks_Question_Rules_View v
join    ACE.Workbooks_Assignments a on a.Workbooks_AssignmentsID = v.Workbooks_AssignmentsID
where   v.Workbooks_AssignmentsID = @inAssignmentID
if @WB is null BEGIN raiserror('Workbook question %s not found.', 16, 1, @inAssignmentID); return 1; END
if @inCmd not in ('NUMBER', 'DOCUMENT', 'CLEAR') BEGIN raiserror('Unknown command %s - use NUMBER, DOCUMENT or CLEAR.', 16, 1, @inCmd); return 1; END

if @inCmd = 'CLEAR' BEGIN
    BEGIN TRAN
        exec @rc = ACE.Workbooks_Answer_Manage 'CLEAR', @inAssignmentID = @inAssignmentID, @inWorkbookID = @WB, @inAnsweredBy = @inBy
        update ACE.Workbooks_Assignments set AnswerNumber = null, AnswerResult = null, AnswerFileName = null, AnswerFilePath = null
        where  Workbooks_AssignmentsID = @inAssignmentID
    COMMIT
    return 0
END

if @inCmd = 'NUMBER' BEGIN
    if @Type <> 'Number' BEGIN raiserror('Question %s is not answered with a number.', 16, 1, @Ref); return 1; END
    if @inNumber is null BEGIN raiserror('Enter a number.', 16, 1); return 1; END
    if (@Min is not null and @inNumber < @Min) or (@Max is not null and @inNumber > @Max) BEGIN
        declare @MinT varchar(20) = format(@Min, '0.##'), @MaxT varchar(20) = format(@Max, '0.##')
        raiserror('The answer must be between %s and %s.', 16, 1, @MinT, @MaxT); return 1;
    END
    set @Result = case when @Dir = 'Higher' then case when @inNumber >= @Pass then 'Pass' when @inNumber >= @Warn then 'Warn' else 'Fail' end
                       else                     case when @inNumber <= @Pass then 'Pass' when @inNumber <= @Warn then 'Warn' else 'Fail' end end
    set @n = format(@inNumber, '0.##')
    set @Comment = concat(@n, ' ', @Unit, ' (target: ', @Target, ')', case when nullif(trim(@inComment), '') is not null then concat('. ', trim(@inComment)) end)
END

if @inCmd = 'DOCUMENT' BEGIN
    if @Type <> 'Document' BEGIN raiserror('Question %s is not answered with a document.', 16, 1, @Ref); return 1; END
    if isnull(@inDocumentStatus, 'Provided') not in ('Provided', 'In draft', 'Not available') BEGIN
        raiserror('@inDocumentStatus must be Provided, In draft or Not available.', 16, 1); return 1;
    END
    if isnull(@inDocumentStatus, 'Provided') = 'Provided' and nullif(trim(@inFileName), '') is null
       and not exists (select 1 from ACE.Workbooks_Assignments where Workbooks_AssignmentsID = @inAssignmentID and AnswerFileName is not null) BEGIN
        raiserror('Upload the document first.', 16, 1); return 1;
    END
    set @Response = isnull(@inDocumentStatus, 'Provided')
    set @Comment = coalesce(nullif(trim(@inComment), ''),
                            case @Response when 'Provided' then concat('Document provided: ', coalesce(@inFileName, (select AnswerFileName from ACE.Workbooks_Assignments where Workbooks_AssignmentsID = @inAssignmentID)))
                                           when 'In draft' then 'Document is in draft.' else 'No document yet.' end)
END

-- the answer the result maps to: best answer for a pass, worst for a fail, the one in between for "close"
if @inCmd = 'NUMBER'
    select top 1 @Response = pbqrResponse, @Score = pbqrScore
    from   ACE.PlayBooks_Collection_Questions_Responses
    where  PlayBooks_Collection_QuestionsID = @QID and pbqrScore is not null
    order  by case @Result when 'Pass' then -pbqrScore when 'Fail' then pbqrScore else abs(pbqrScore - 50) end, pbqrOrder
else
    select @Score = pbqrScore from ACE.PlayBooks_Collection_Questions_Responses
    where  PlayBooks_Collection_QuestionsID = @QID and pbqrResponse = @Response
if @Response is null BEGIN raiserror('Question %s has no answers to record this against.', 16, 1, @Ref); return 1; END
if @inCmd = 'DOCUMENT' set @Result = case when @Score >= 100 then 'Pass' when @Score > 0 then 'Warn' else 'Fail' end

BEGIN TRAN
    if @inCmd = 'DOCUMENT' and nullif(trim(@inFileName), '') is not null
        exec @rc = ACE.Evidence_Submit @inWorkbookID = @WB, @inReference = @Ref, @inEvidenceType = @EvType,
                                       @inFileName = @inFileName, @inStoragePath = @inStoragePath, @inBy = @inBy
    exec @rc = ACE.Workbooks_Answer_Manage 'ANSWER', @inAssignmentID = @inAssignmentID, @inWorkbookID = @WB,
                                           @inResponse = @Response, @inComment = @Comment, @inAnsweredBy = @inBy
    update  ACE.Workbooks_Assignments
    set     AnswerNumber   = case when @inCmd = 'NUMBER' then @inNumber else AnswerNumber end,
            AnswerResult   = @Result,
            AnswerFileName = case when @inCmd = 'DOCUMENT' and nullif(trim(@inFileName), '') is not null then @inFileName else AnswerFileName end,
            AnswerFilePath = case when @inCmd = 'DOCUMENT' and nullif(trim(@inFileName), '') is not null then @inStoragePath else AnswerFilePath end
    where   Workbooks_AssignmentsID = @inAssignmentID
COMMIT

select Reference = @Ref, Answer = @Response, Result = @Result, Score = @Score, Comment = @Comment
return 0
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Workbooks_Answer_Value', '*', 'Write', 'answer a number / document question')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

---------------------------------------------------------------------------------------------- 3. reports
CREATE OR ALTER VIEW ACE.Workbooks_Report_Items_View
as
select      a.OrganisationsID,
            v.Organisation,
            v.WorkbooksID,
            v.WorkBookName,
            v.Workbooks_AssignmentsID,
            v.QuestionOrder,
            v.Reference,
            v.Section,
            v.Title,
            v.QuestionPlain,
            GroupName           =   isnull(v.AssignedGroup, 'Unassigned'),
            Category            =   isnull(( select top 1 cat.pbqcCategoryName from ACE.PlayBooks_Collection_Questions_Categories cat
                                             where cat.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID order by cat.ID ), 'General'),
            v.Answer,
            v.Score,
            v.AnswerComment,
            v.AnsweredBy,
            v.AnsweredDate,
            v.ResponsibleUsers,
            v.AccountableUser,
            Status              =   s.Status,
            StatusOrder         =   case s.Status when 'Not met' then 1 when 'Missing' then 2 when 'Partly met' then 3 when 'Met' then 4 else 5 end,
            rv.AnswerType,
            rv.Unit,
            rv.TargetText,
            rv.AnswerNumber,
            rv.AnswerFileName,
            rv.ParentReference,
            rv.Impact,
            RiskLevel           =   case s.Status when 'Not met' then rv.Impact
                                                  when 'Missing' then rv.Impact
                                                  when 'Partly met' then case rv.Impact when 'High' then 'Medium' else 'Low' end end,
            RiskStatement       =   coalesce(rv.RiskStatement, concat('"', v.Title, '" is not fully in place.'))
from        ACE.Workbooks_Answers_View          v
join        ACE.Workbooks_Assignments           a   on  a.Workbooks_AssignmentsID = v.Workbooks_AssignmentsID
join        ACE.Workbooks_Question_Rules_View   rv  on  rv.Workbooks_AssignmentsID = v.Workbooks_AssignmentsID
cross apply (select Status = case when v.IsAnswered = 0                 then 'Missing'
                                  when v.Answer = 'Not applicable'      then 'Not applicable'
                                  when v.Score >= 100                   then 'Met'
                                  when v.Score > 0                      then 'Partly met'
                                  else                                       'Not met' end) s
GO

CREATE OR ALTER VIEW ACE.Workbooks_Group_Progress_View
as
select      OrganisationsID, WorkbooksID, WorkBookName, GroupName,
            Questions       =   count(*),
            Answered        =   sum(case when Status <> 'Missing' then 1 else 0 end),
            Missing         =   sum(case when Status = 'Missing' then 1 else 0 end),
            Met             =   sum(case when Status = 'Met' then 1 else 0 end),
            PartlyMet       =   sum(case when Status = 'Partly met' then 1 else 0 end),
            NotMet          =   sum(case when Status = 'Not met' then 1 else 0 end),
            NotApplicable   =   sum(case when Status = 'Not applicable' then 1 else 0 end),
            HighRisks       =   sum(case when RiskLevel = 'High' then 1 else 0 end),
            CompletePct     =   cast(100.0 * sum(case when Status <> 'Missing' then 1 else 0 end) / count(*) as decimal(5,1)),
            AchievedPct     =   cast(sum(case when Status <> 'Not applicable' then isnull(Score, 0) else 0 end)
                                     / nullif(sum(case when Status <> 'Not applicable' then 1 else 0 end), 0) as decimal(5,1))
from        ACE.Workbooks_Report_Items_View
group by    OrganisationsID, WorkbooksID, WorkBookName, GroupName
GO

CREATE OR ALTER VIEW ACE.Workbooks_Category_Score_View
as
select      OrganisationsID, WorkbooksID, WorkBookName, Category,
            CategoryOrder   =   min(QuestionOrder),
            Questions       =   count(*),
            Answered        =   sum(case when Status <> 'Missing' then 1 else 0 end),
            Met             =   sum(case when Status = 'Met' then 1 else 0 end),
            NotMet          =   sum(case when Status = 'Not met' then 1 else 0 end),
            Missing         =   sum(case when Status = 'Missing' then 1 else 0 end),
            CompletePct     =   cast(100.0 * sum(case when Status <> 'Missing' then 1 else 0 end) / count(*) as decimal(5,1)),
            AchievedPct     =   cast(isnull(sum(case when Status <> 'Not applicable' then isnull(Score, 0) else 0 end)
                                     / nullif(sum(case when Status <> 'Not applicable' then 1 else 0 end), 0), 0) as decimal(5,1))
from        ACE.Workbooks_Report_Items_View
group by    OrganisationsID, WorkbooksID, WorkBookName, Category
GO

CREATE OR ALTER VIEW ACE.Workbooks_Report_Summary_View
as
select      i.OrganisationsID, i.Organisation, i.WorkbooksID, i.WorkBookName,
            Standard        =   max(w.PlaybookName),
            CollectionTitle =   max(w.CollectionTitle),
            DueDate         =   max(w.DueDate),
            Questions       =   count(*),
            Answered        =   sum(case when i.Status <> 'Missing' then 1 else 0 end),
            Missing         =   sum(case when i.Status = 'Missing' then 1 else 0 end),
            Met             =   sum(case when i.Status = 'Met' then 1 else 0 end),
            PartlyMet       =   sum(case when i.Status = 'Partly met' then 1 else 0 end),
            NotMet          =   sum(case when i.Status = 'Not met' then 1 else 0 end),
            NotApplicable   =   sum(case when i.Status = 'Not applicable' then 1 else 0 end),
            HighRisks       =   sum(case when i.RiskLevel = 'High' then 1 else 0 end),
            MediumRisks     =   sum(case when i.RiskLevel = 'Medium' then 1 else 0 end),
            LowRisks        =   sum(case when i.RiskLevel = 'Low' then 1 else 0 end),
            CompletePct     =   cast(100.0 * sum(case when i.Status <> 'Missing' then 1 else 0 end) / count(*) as decimal(5,1)),
            AchievedPct     =   cast(isnull(sum(case when i.Status <> 'Not applicable' then isnull(i.Score, 0) else 0 end)
                                     / nullif(sum(case when i.Status <> 'Not applicable' then 1 else 0 end), 0), 0) as decimal(5,1))
from        ACE.Workbooks_Report_Items_View i
join        ACE.Workbooks_View              w   on  w.WorkbooksID = i.WorkbooksID
group by    i.OrganisationsID, i.Organisation, i.WorkbooksID, i.WorkBookName
GO

CREATE OR ALTER VIEW ACE.Portal_Report_Items      as select * from ACE.Workbooks_Report_Items_View   where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Report_Groups     as select * from ACE.Workbooks_Group_Progress_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Report_Categories as select * from ACE.Workbooks_Category_Score_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
CREATE OR ALTER VIEW ACE.Portal_Report_Summary    as select * from ACE.Workbooks_Report_Summary_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
