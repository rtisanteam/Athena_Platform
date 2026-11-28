-- Code: Procedure  Workbook_Respond  v1.1  Answers a workbook: the answer to a question, and what the answer asks for (a date, text, a number)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Respond (
        @inCmd          varchar(20),            -- ANSWER | VALUE | FILE
        @inPlaybookID   nvarchar(20),           -- the workbook (a Playbooks row at the Workbook level)
        @inQuestionID   nvarchar(20) = null,    -- ANSWER: the question (Playbooks_Questions)
        @inAnswerID     nvarchar(20) = null,    -- ANSWER: the answer chosen (Playbooks_Answers); empty clears it
        @inDataID       nvarchar(20) = null,    -- VALUE: the item (Playbooks_AnswerData)
        @inText         nvarchar(max) = null,   -- VALUE: a Text, TextLong or Choice item
        @inDate         date = null,            -- VALUE: a Date item
        @inNumber       decimal(19,4) = null,   -- VALUE: a Number item
        @inStorageURI   nvarchar(1000) = null,  -- FILE: where the document is kept (the file name in @inText); none clears it (1.1)
        @inBy           varchar(60) = 'System'
)
as
--[Purpose : answering a workbook (the restructured engine). The first answer starts it (StartedDate): from then on its
--[          rules can no longer be included or excluded, so results never change underneath anyone.
--[    ANSWER  the answer to a question: its score comes from the answer; the question shows Answered
--[    VALUE   what the chosen answer asks for next: a date, text or a number. An Upload item is filled in by the upload
--[            itself (CFG.Data_Upload PROFILE), a Link item needs nothing.
--[    FILE    an Upload item with no kind of file (a document, e.g. a policy): the file's name and where it is kept (1.1)
--[          Every change goes to the top of the question's notes history (Notes_Log).
--[1.0              26/11/26    Rab / Claude    Initial release
--[1.1              28/11/26    Rab / Claude    FILE: a document kept on an Upload item (Athena-CE's policies)
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Completed datetime, @Now datetime = getdate(), @Text nvarchar(2000),
        @QKey nvarchar(20), @QLabel nvarchar(300), @Type varchar(20), @Prompt nvarchar(500), @DataAnswer nvarchar(20), @Chosen nvarchar(20)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('ANSWER', 'VALUE', 'FILE') BEGIN raiserror('Use ANSWER, VALUE or FILE.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @Completed = CompletedDate
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
if @Level <> 'Workbook' BEGIN raiserror('Only a workbook can be answered: this is a %s playbook.', 16, 1, @Level); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Respond', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if @Completed is not null BEGIN raiserror('This workbook was completed, so its answers can no longer change.', 16, 1); return 1; END

if @inCmd in ('VALUE', 'FILE') BEGIN
    select @inQuestionID = a.Playbooks_QuestionsID, @DataAnswer = d.Playbooks_AnswersID, @Type = {[SchemaName]}.KWName(d.ResponseTypeID), @Prompt = d.Prompt
    from   {[SchemaName]}.Playbooks_AnswerData d
    join   {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
    where  d.Playbooks_AnswerDataID = @inDataID and d.PlaybooksID = @inPlaybookID
    if @Type is null BEGIN raiserror('That item is not part of this workbook.', 16, 1); return 1; END
    if @inCmd = 'VALUE' and @Type in ('Upload', 'Link') BEGIN raiserror('%s items are not typed in: use the upload or the link.', 16, 1, @Type); return 1; END
    if @inCmd = 'FILE' and (@Type <> 'Upload' or exists (select 1 from {[SchemaName]}.Playbooks_AnswerData where Playbooks_AnswerDataID = @inDataID and DataSetKind is not null))
    BEGIN raiserror('Only a document can be kept this way: a data file is imported.', 16, 1); return 1; END
END
select @QKey = Playbooks_QuestionsID, @Chosen = AnswersID, @QLabel = concat(QuestionNumber, ' ', coalesce(Title, Question, QuestionFormal))
from   {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID and PlaybooksID = @inPlaybookID and IsIncluded = 1
if @QKey is null BEGIN raiserror('That question is not part of this workbook.', 16, 1); return 1; END

-- every check before anything changes
declare @Score decimal(8,2), @Risk nvarchar(20), @AnswerText nvarchar(500)
if @inCmd = 'ANSWER' BEGIN
    set @inAnswerID = nullif(trim(@inAnswerID), '')
    if @inAnswerID is not null BEGIN
        select @Score = Score, @Risk = RiskLevelID, @AnswerText = coalesce(Answer, AnswerFormal)
        from   {[SchemaName]}.Playbooks_Answers where Playbooks_AnswersID = @inAnswerID and Playbooks_QuestionsID = @inQuestionID and IsIncluded = 1
        if @AnswerText is null BEGIN raiserror('That answer is not one of this question''s.', 16, 1); return 1; END
    END
    if isnull(@inAnswerID, '') = isnull(@Chosen, '') BEGIN select Saved = cast(0 as bit); return 0; END
END
if @inCmd in ('VALUE', 'FILE') BEGIN
    if isnull(@Chosen, '') <> @DataAnswer BEGIN raiserror('Choose the answer that asks for this first.', 16, 1); return 1; END
    set @inText = nullif(trim(@inText), N'')
END

BEGIN TRAN
if @inCmd = 'ANSWER' BEGIN
    update {[SchemaName]}.Playbooks_Questions
    set    AnswersID = @inAnswerID, Score = @Score, RiskLevelID = @Risk,
           AnsweredBy = case when @inAnswerID is null then null else @inBy end, AnsweredDate = case when @inAnswerID is null then null else @Now end,
           ResponseStatusID = {[SchemaName]}.GETKeywordID('GETID', '/System', 'ResponseStatus', case when @inAnswerID is null then 'Not started' else 'Answered' end),
           Modified = @Now, ModifiedBy = @inBy
    where  Playbooks_QuestionsID = @inQuestionID
    set @Text = case when @inAnswerID is null then N'Answer cleared.' else concat(N'Answered: ', @AnswerText) end
END
if @inCmd = 'VALUE' BEGIN
    update {[SchemaName]}.Playbooks_AnswerData
    set    ValueDate   = case when @Type = 'Date' then @inDate end,
           ValueNumber = case when @Type = 'Number' then @inNumber end,
           ValueText   = case when @Type in ('Text', 'TextLong', 'Choice') then @inText end,
           AnsweredBy = @inBy, AnsweredDate = @Now, Modified = @Now, ModifiedBy = @inBy
    where  Playbooks_AnswerDataID = @inDataID
    set @Text = concat(@Prompt, N': ', coalesce(case @Type when 'Date' then format(@inDate, 'dd/MM/yyyy') when 'Number' then format(@inNumber, '0.####')
                                                     else left(@inText, 1500) end, N'(cleared)'))
END
if @inCmd = 'FILE' BEGIN
    set @inStorageURI = nullif(trim(@inStorageURI), N'')
    update {[SchemaName]}.Playbooks_AnswerData
    set    ValueText = case when @inStorageURI is null then null else @inText end, StorageURI = @inStorageURI,
           AnsweredBy = @inBy, AnsweredDate = @Now, Modified = @Now, ModifiedBy = @inBy
    where  Playbooks_AnswerDataID = @inDataID
    set @Text = case when @inStorageURI is null then concat(@Prompt, N': document removed') else concat(@Prompt, N': ', @inText, N' uploaded') end
END
-- the first answer starts the workbook
update {[SchemaName]}.Playbooks set StartedDate = @Now, Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID and StartedDate is null
if @@rowcount = 1 exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks', @inID = @inPlaybookID, @inText = N'Workbook started: the first answer was given.', @inBy = @inBy
exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks_Questions', @inID = @inQuestionID, @inText = @Text, @inBy = @inBy
COMMIT
select Saved = cast(1 as bit)
return 0
