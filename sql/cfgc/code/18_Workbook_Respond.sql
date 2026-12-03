-- Code: Procedure  Workbook_Respond  v1.3  Answers a workbook: the answer to a question, and what the answer asks for (a date, text, a number)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Respond (
        @inCmd          varchar(20),            -- ANSWER | VALUE | FILE | MEASURE | CONFIRM
        @inPlaybookID   nvarchar(20),           -- the workbook (a Playbooks row at the Workbook level)
        @inQuestionID   nvarchar(20) = null,    -- ANSWER, MEASURE: the question (Playbooks_Questions)
        @inAnswerID     nvarchar(20) = null,    -- ANSWER: the answer chosen (Playbooks_Answers); empty clears it
        @inDataID       nvarchar(20) = null,    -- VALUE: the item (Playbooks_AnswerData)
        @inText         nvarchar(max) = null,   -- VALUE: a Text, TextLong or Choice item
        @inDate         date = null,            -- VALUE: a Date item
        @inNumber       decimal(19,4) = null,   -- VALUE: a Number item; MEASURE: the figure (none clears the answer)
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
--[    MEASURE a measured question (1.2): one whose answers are bands of a figure (Meets the target / Close to the target /
--[            Outside the target), each with a Number item whose Options holds its limit: "<= 5", ">= 12", "< 10", "> 0",
--[            "= 0", or "otherwise". The person gives the figure only; the first band (in answer order) whose limit it
--[            meets is the answer, and the figure is kept on that band's Number item (the other bands' figures cleared).
--[    CONFIRM a proposed answer (from another workbook, Workbook_Prefill) is confirmed: it scores from now on (1.3).
--[            Choosing the proposed answer again confirms it too; choosing another answer replaces the proposal.
--[          Every change goes to the top of the question's notes history (Notes_Log).
--[1.0              26/11/26    Rab / Claude    Initial release
--[1.1              28/11/26    Rab / Claude    FILE: a document kept on an Upload item (Athena-CE's policies)
--[1.2              01/12/26    Rab / Claude    MEASURE: "the expected answers should be a number", the band worked out from it
--[1.3              01/12/26    Rab / Claude    CONFIRM: a proposed answer (Workbook_Prefill) confirmed; answering clears the proposal
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Completed datetime, @Now datetime = getdate(), @Text nvarchar(2000),
        @QKey nvarchar(20), @QLabel nvarchar(300), @Type varchar(20), @Prompt nvarchar(500), @DataAnswer nvarchar(20), @Chosen nvarchar(20), @Proposed nvarchar(500)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('ANSWER', 'VALUE', 'FILE', 'MEASURE', 'CONFIRM') BEGIN raiserror('Use ANSWER, VALUE, FILE, MEASURE or CONFIRM.', 16, 1); return 1; END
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
select @QKey = Playbooks_QuestionsID, @Chosen = AnswersID, @Proposed = ProposedFrom, @QLabel = concat(QuestionNumber, ' ', coalesce(Title, Question, QuestionFormal))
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
    -- the proposed answer chosen again: it is confirmed (1.3)
    if isnull(@inAnswerID, '') = isnull(@Chosen, '') and @Proposed is not null and @inAnswerID is not null set @inCmd = 'CONFIRM'
    else if isnull(@inAnswerID, '') = isnull(@Chosen, '') BEGIN select Saved = cast(0 as bit); return 0; END
END
if @inCmd = 'CONFIRM' BEGIN
    if @Proposed is null or @Chosen is null BEGIN raiserror('This question has no proposed answer to confirm.', 16, 1); return 1; END
    select @inAnswerID = Playbooks_AnswersID, @Score = Score, @Risk = RiskLevelID, @AnswerText = coalesce(Answer, AnswerFormal)
    from   {[SchemaName]}.Playbooks_Answers where Playbooks_AnswersID = @Chosen
END
if @inCmd in ('VALUE', 'FILE') BEGIN
    if isnull(@Chosen, '') <> @DataAnswer BEGIN raiserror('Choose the answer that asks for this first.', 16, 1); return 1; END
    set @inText = nullif(trim(@inText), N'')
END
-- MEASURE: the bands, in answer order, and the first one the figure meets
declare @Bands table (Seq int identity, AnswerID nvarchar(20), DataID nvarchar(20), Op varchar(10), Limit decimal(19,4), Score decimal(8,2), Risk nvarchar(20), Label nvarchar(500), Prompt nvarchar(500))
if @inCmd = 'MEASURE' BEGIN
    insert @Bands (AnswerID, DataID, Op, Limit, Score, Risk, Label, Prompt)
    select a.Playbooks_AnswersID, d.Playbooks_AnswerDataID,
           case when lower(trim(d.Options)) = 'otherwise' then 'else'
                when trim(d.Options) like '<=%' then '<=' when trim(d.Options) like '>=%' then '>='
                when trim(d.Options) like '<%' then '<' when trim(d.Options) like '>%' then '>' when trim(d.Options) like '=%' then '=' end,
           try_cast(trim(replace(replace(replace(trim(d.Options), '<', ''), '>', ''), '=', '')) as decimal(19,4)),
           a.Score, a.RiskLevelID, coalesce(a.Answer, a.AnswerFormal), d.Prompt
    from   {[SchemaName]}.Playbooks_Answers a
    join   {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswersID = a.Playbooks_AnswersID and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number'
           and nullif(trim(d.Options), '') is not null
    where  a.Playbooks_QuestionsID = @inQuestionID and a.IsIncluded = 1
    order  by a.AnswerOrder, d.DataOrder
    if not exists (select 1 from @Bands where Op is not null)
    BEGIN raiserror('This question is not answered with a figure: choose its answer instead.', 16, 1); return 1; END
    if @inNumber is not null BEGIN
        select top 1 @inAnswerID = AnswerID, @inDataID = DataID, @Score = Score, @Risk = Risk, @AnswerText = Label, @Prompt = Prompt
        from   @Bands
        where  Op = 'else' or (Op = '<=' and @inNumber <= Limit) or (Op = '>=' and @inNumber >= Limit) or (Op = '<' and @inNumber < Limit)
           or  (Op = '>' and @inNumber > Limit) or (Op = '=' and @inNumber = Limit)
        order  by Seq
        if @inAnswerID is null BEGIN raiserror('The figure is outside every band of this question.', 16, 1); return 1; END
    END
END

BEGIN TRAN
if @inCmd = 'ANSWER' BEGIN
    update {[SchemaName]}.Playbooks_Questions
    set    AnswersID = @inAnswerID, Score = @Score, RiskLevelID = @Risk, ProposedFrom = null,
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
if @inCmd = 'MEASURE' BEGIN
    -- the figure is kept on its band only
    update d set ValueNumber = case when d.Playbooks_AnswerDataID = @inDataID then @inNumber end,
                 AnsweredBy = case when d.Playbooks_AnswerDataID = @inDataID then @inBy end,
                 AnsweredDate = case when d.Playbooks_AnswerDataID = @inDataID then @Now end, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_AnswerData d join @Bands b on b.DataID = d.Playbooks_AnswerDataID
    where  d.ValueNumber is not null or d.Playbooks_AnswerDataID = @inDataID
    update {[SchemaName]}.Playbooks_Questions
    set    AnswersID = @inAnswerID, Score = @Score, RiskLevelID = @Risk, ProposedFrom = null,
           AnsweredBy = case when @inAnswerID is null then null else @inBy end, AnsweredDate = case when @inAnswerID is null then null else @Now end,
           ResponseStatusID = {[SchemaName]}.GETKeywordID('GETID', '/System', 'ResponseStatus', case when @inAnswerID is null then 'Not started' else 'Answered' end),
           Modified = @Now, ModifiedBy = @inBy
    where  Playbooks_QuestionsID = @inQuestionID
    set @Text = case when @inNumber is null then N'Figure cleared: the question is not answered.'
                     else concat(@Prompt, N': ', format(@inNumber, '0.####'), N' (', @AnswerText, N')') end
END
if @inCmd = 'CONFIRM' BEGIN
    update {[SchemaName]}.Playbooks_Questions
    set    Score = @Score, RiskLevelID = @Risk, ProposedFrom = null, AnsweredBy = @inBy, AnsweredDate = @Now,
           ResponseStatusID = {[SchemaName]}.GETKeywordID('GETID', '/System', 'ResponseStatus', 'Answered'), Modified = @Now, ModifiedBy = @inBy
    where  Playbooks_QuestionsID = @inQuestionID
    set @Text = concat(N'Proposed answer confirmed: ', @AnswerText, N' (from ', @Proposed, N')')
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
