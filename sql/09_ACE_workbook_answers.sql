/*  AthenaCE - store workbook answers.

    One current answer per Workbooks_Assignments row. Every change is archived by
    Workbooks_Assignments_MasterTrigger into Transactions_Workbooks_Assignments, which gives the answer history.

    Schema (added to Workbooks_Assignments and, in the same order, Transactions_Workbooks_Assignments):
      PlayBooks_Collection_Questions_ResponsesID  nvarchar(20)   chosen response (from the question's response set)
      AnswerComment                               varchar(4000)  explanation / justification (e.g. why Not applicable)
      AnsweredBy                                  varchar(60)    user who answered (UsersID, email or name)
      AnsweredDate                                datetime       when it was answered
    Existing columns now used for answers:
      ChoiceAnswer   chosen response text (kept for readable exports)
      Fileupload     evidence reference (file path, URL or document ID)
      MultiAnswer    unused - reserved for multi-select questions

    ACE.Workbooks_Answer_Manage
      exec ACE.Workbooks_Answer_Manage 'ANSWER', @inAssignmentID = <Workbooks_AssignmentsID>,
                                       @inResponse = <ResponsesID or response text>,
                                       [@inComment = ...], [@inEvidence = ...], @inAnsweredBy = ...
      exec ACE.Workbooks_Answer_Manage 'CLEAR',  @inAssignmentID = <Workbooks_AssignmentsID>, @inAnsweredBy = ...
        - instead of @inAssignmentID you can pass @inWorkbookID + @inReference (e.g. 'A.8.5')
        - @inComment / @inEvidence: NULL keeps the current value, '' clears it
        - responses with pbqrIsRequired = 'Yes' need a comment or evidence
        - keeps Workbooks.CompletedQuestions up to date; CompletionDate is set when every question is answered

    ACE.Workbooks_Answers_View - one row per workbook question with its answer, for reporting and export.
    Safe to re-run.
*/
SET XACT_ABORT ON;
GO

BEGIN TRAN;
IF COL_LENGTH('ACE.Workbooks_Assignments', 'PlayBooks_Collection_Questions_ResponsesID') IS NULL
    ALTER TABLE ACE.Workbooks_Assignments ADD
        PlayBooks_Collection_Questions_ResponsesID  nvarchar(20)  NULL,
        AnswerComment                               varchar(4000) NULL,
        AnsweredBy                                  varchar(60)   NULL,
        AnsweredDate                                datetime      NULL;
IF COL_LENGTH('ACE.Transactions_Workbooks_Assignments', 'PlayBooks_Collection_Questions_ResponsesID') IS NULL
    ALTER TABLE ACE.Transactions_Workbooks_Assignments ADD
        PlayBooks_Collection_Questions_ResponsesID  nvarchar(20)  NULL,
        AnswerComment                               varchar(4000) NULL,
        AnsweredBy                                  varchar(60)   NULL,
        AnsweredDate                                datetime      NULL;
COMMIT;
GO

CREATE OR ALTER PROCEDURE ACE.Workbooks_Answer_Manage (
        @inCmd          varchar(20),                -- ANSWER | CLEAR
        @inAssignmentID varchar(20)   = null,       -- Workbooks_AssignmentsID
        @inWorkbookID   varchar(20)   = null,       -- or WorkbooksID + question reference
        @inReference    varchar(10)   = null,
        @inResponse     varchar(400)  = null,       -- ANSWER: PlayBooks_Collection_Questions_ResponsesID or response text
        @inComment      varchar(4000) = null,       -- NULL = keep current, '' = clear
        @inEvidence     varchar(600)  = null,       -- NULL = keep current, '' = clear
        @inAnsweredBy   varchar(60)   = null
)
as

/*----------  testing code
    exec ACE.Workbooks_Answer_Manage 'ANSWER', @inWorkbookID = 'TZJ4V020736111', @inReference = 'A.8.5',
         @inResponse = 'Partially implemented', @inComment = 'MFA on M365; not yet on VPN', @inAnsweredBy = 'demo@acedemo'

    exec ACE.Workbooks_Answer_Manage 'CLEAR',  @inWorkbookID = 'TZJ4V020736111', @inReference = 'A.8.5', @inAnsweredBy = 'demo@acedemo'

    select * from ACE.Workbooks_Answers_View where WorkbooksID = 'TZJ4V020736111'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              31/10/26    Rab / Claude    Initial release

set nocount on
set xact_abort on

declare     @AssignmentID       varchar(20),
            @WorkbookID         varchar(20),
            @QuestionID         nvarchar(20),
            @Reference          varchar(10),
            @ResponseID         nvarchar(20),
            @ResponseText       varchar(400),
            @IsRequired         varchar(20),
            @Comment            varchar(4000),
            @Evidence           varchar(600),
            @Total              int,
            @Completed          int,
            @Now                datetime        =   getdate()

---------------------------------------------------------------------------------------------------------------------- find the assignment
select      @AssignmentID   =   Workbooks_AssignmentsID,
            @WorkbookID     =   WorkbooksID,
            @QuestionID     =   PlayBooks_Collection_QuestionsID,
            @Reference      =   pbqQReference,
            @Comment        =   AnswerComment,
            @Evidence       =   Fileupload
from        ACE.Workbooks_Assignments
where       (   @inAssignmentID is not null and Workbooks_AssignmentsID = @inAssignmentID )
or          (   @inAssignmentID is null     and WorkbooksID = @inWorkbookID and pbqQReference = @inReference )

if @AssignmentID is null BEGIN
    raiserror('Workbook question not found - pass @inAssignmentID, or @inWorkbookID and @inReference.', 16, 1)
    return 1
END

if @inAnsweredBy is null or trim(@inAnsweredBy) = '' BEGIN
    raiserror('@inAnsweredBy is required.', 16, 1)
    return 1
END

---------------------------------------------------------------------------------------------------------------------- ANSWER
if  @inCmd  =   'ANSWER'  BEGIN

    select      @ResponseID     =   PlayBooks_Collection_Questions_ResponsesID,
                @ResponseText   =   pbqrResponse,
                @IsRequired     =   pbqrIsRequired
    from        ACE.PlayBooks_Collection_Questions_Responses
    where       PlayBooks_Collection_QuestionsID    =   @QuestionID
    and         (   PlayBooks_Collection_Questions_ResponsesID = @inResponse or pbqrResponse = @inResponse )

    if @ResponseID is null BEGIN
        declare @Allowed varchar(2000) = ( select string_agg(pbqrResponse, ', ') within group (order by pbqrOrder)
                                           from   ACE.PlayBooks_Collection_Questions_Responses
                                           where  PlayBooks_Collection_QuestionsID = @QuestionID )
        raiserror('"%s" is not a response for question %s. Allowed: %s.', 16, 1, @inResponse, @Reference, @Allowed)
        return 1
    END

    select  @Comment    =   nullif(trim(coalesce(@inComment,  @Comment)),  ''),
            @Evidence   =   nullif(trim(coalesce(@inEvidence, @Evidence)), '')

    if @IsRequired = 'Yes' and @Comment is null and @Evidence is null BEGIN
        raiserror('"%s" on question %s needs a comment or evidence.', 16, 1, @ResponseText, @Reference)
        return 1
    END

    BEGIN TRAN
        update  ACE.Workbooks_Assignments
        set     PlayBooks_Collection_Questions_ResponsesID  =   @ResponseID,
                ChoiceAnswer                                =   @ResponseText,
                AnswerComment                               =   @Comment,
                Fileupload                                  =   @Evidence,
                AnsweredBy                                  =   @inAnsweredBy,
                AnsweredDate                                =   @Now,
                Modified                                    =   @Now,
                ModifiedBy                                  =   left(@inAnsweredBy, 20)
        where   Workbooks_AssignmentsID                     =   @AssignmentID
END

---------------------------------------------------------------------------------------------------------------------- CLEAR
else if @inCmd  =   'CLEAR'  BEGIN

    BEGIN TRAN
        update  ACE.Workbooks_Assignments
        set     PlayBooks_Collection_Questions_ResponsesID  =   null,
                ChoiceAnswer                                =   null,
                AnswerComment                               =   null,
                Fileupload                                  =   null,
                AnsweredBy                                  =   null,
                AnsweredDate                                =   null,
                Modified                                    =   @Now,
                ModifiedBy                                  =   left(@inAnsweredBy, 20)
        where   Workbooks_AssignmentsID                     =   @AssignmentID
END

else BEGIN
    raiserror('Unknown command %s - use ANSWER or CLEAR.', 16, 1, @inCmd)
    return 1
END

---------------------------------------------------------------------------------------------------------------------- workbook progress
    select  @Total      =   count(*),
            @Completed  =   sum(case when PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end)
    from    ACE.Workbooks_Assignments
    where   WorkbooksID =   @WorkbookID

    update  ACE.Workbooks
    set     CompletedQuestions  =   @Completed,
            CompletionDate      =   case when @Completed = @Total then coalesce(CompletionDate, @Now) end,
            Modified            =   @Now,
            ModifiedBy          =   left(@inAnsweredBy, 20)
    where   WorkbooksID         =   @WorkbookID
    and     (   isnull(CompletedQuestions, -1) <> @Completed
             or ( CompletionDate is null     and @Completed =  @Total )
             or ( CompletionDate is not null and @Completed <> @Total ) )

COMMIT

select  Workbooks_AssignmentsID =   @AssignmentID,
        pbqQReference           =   @Reference,
        Answer                  =   (select ChoiceAnswer from ACE.Workbooks_Assignments where Workbooks_AssignmentsID = @AssignmentID),
        CompletedQuestions      =   @Completed,
        TotalQuestions          =   @Total

return 0
GO

CREATE OR ALTER VIEW ACE.Workbooks_Answers_View
as
select      w.WorkbooksID,
            w.WorkBookName,
            Organisation        =   o.oName,
            w.DueDate,
            w.CompletionDate,
            a.Workbooks_AssignmentsID,
            QuestionOrder       =   a.pbqQNumber,
            Reference           =   a.pbqQReference,
            Section             =   a.pbqSection,
            Title               =   a.pbqSubSection,
            Question            =   a.pbqQuestion,
            QuestionPlain       =   a.pbqQuestionPlain,
            Guidance            =   a.pbqQuestionDescription,
            Answer              =   a.ChoiceAnswer,
            AnswerOrder         =   r.pbqrOrder,
            EvidenceRequired    =   r.pbqrIsRequired,
            a.AnswerComment,
            Evidence            =   a.Fileupload,
            a.AnsweredBy,
            a.AnsweredDate,
            IsAnswered          =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end as bit),
            a.PlayBooks_Collection_Questions_ResponsesID,
            Responsible         =   wf.pbqwResponsible,
            Accountable         =   wf.pbqwAccountable
from        ACE.Workbooks                                   w
join        ACE.Workbooks_Assignments                       a   on  a.WorkbooksID = w.WorkbooksID
join        ACE.Organisations                               o   on  o.OrganisationsID = w.OrganisationsID
left join   ACE.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
left join   ACE.PlayBooks_Collection_Questions_Workflows    wf  on  wf.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
                                                                and wf.OrganisationsID = a.OrganisationsID
GO
