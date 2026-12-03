-- Code: Procedure  Workbook_SampleData  v1.0  Fills a workbook with generated sample answers, so its reports can be seen in context
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_SampleData (
        @inCmd          varchar(10),                -- FILL
        @inPlaybookID   nvarchar(20),               -- the workbook
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : sample data for a new workbook (Rab, 2 Dec 2026: "when a workbook is created ... an option to generate sample
--[          data with the reports ... to see it in context"). Every included question not answered yet is answered with a
--[          spread that is the same each time (by the question's key): about 65% the best answer (highest score), 20% the
--[          next, 12% the next, 3% the lowest; Not applicable only where a question has nothing else. Measured questions
--[          (answered with a figure, Workbook_Respond MEASURE) get a figure inside the chosen band. What each answer asks for
--[          is filled where it can be: text and long text with sample wording, dates (planned or due dates ahead, others
--[          behind), numbers, the first choice. Documents and data files are not: they cannot be made up.
--[          The workbook is marked IsSample (shown as Sample data), the notes say so, and Workbook_Delete removes it.
--[1.0              02/12/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Completed datetime, @Now datetime = getdate(), @n int = 0, @Log nvarchar(2000)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd <> 'FILL' BEGIN raiserror('Use FILL.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @Completed = CompletedDate
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
if @Level <> 'Workbook' BEGIN raiserror('Only a workbook can be filled with sample answers.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_SampleData', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if @Completed is not null BEGIN raiserror('This workbook is complete: its answers can no longer change.', 16, 1); return 1; END

-- each question to fill, with its roll (0-99, the same every time) and whether it is answered with a figure
declare @Q table (Seq int identity primary key, QID nvarchar(20), Roll int, Measured bit)
insert @Q (QID, Roll, Measured)
select q.Playbooks_QuestionsID, abs(checksum(q.QuestionKey, 'sample')) % 100,
       case when exists (select 1 from {[SchemaName]}.Playbooks_Answers a join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswersID = a.Playbooks_AnswersID
                         where a.Playbooks_QuestionsID = q.Playbooks_QuestionsID and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number'
                         and (left(ltrim(d.Options), 1) in ('<', '>', '=') or ltrim(rtrim(d.Options)) = 'otherwise')) then 1 else 0 end
from   {[SchemaName]}.Playbooks_Questions q
where  q.PlaybooksID = @inPlaybookID and q.IsIncluded = 1 and q.AnswersID is null
order  by q.DisplayOrder

declare @i int = 1, @max int = (select count(*) from @Q), @QID nvarchar(20), @Roll int, @Measured bit, @A nvarchar(20), @Rank int, @Answers int,
        @D nvarchar(20), @Type varchar(20), @Prompt nvarchar(500), @Opts nvarchar(1000), @Figure decimal(19,4), @Op varchar(10), @Lim decimal(19,4)
declare @R table (Saved bit)
declare @Ans table (Rnk int, AnswerID nvarchar(20), Score decimal(8,2))
declare @Items table (Seq int identity primary key, DataID nvarchar(20), Type varchar(20), Prompt nvarchar(500), Opts nvarchar(1000))
BEGIN TRY
while @i <= @max BEGIN
    select @QID = QID, @Roll = Roll, @Measured = Measured from @Q where Seq = @i
    -- the answers from best to worst (Not applicable last, used only when there is nothing else)
    delete @Ans
    insert @Ans select row_number() over (order by case when a.Score is null then 1 else 0 end, a.Score desc, a.AnswerOrder), a.Playbooks_AnswersID, a.Score
    from   {[SchemaName]}.Playbooks_Answers a where a.Playbooks_QuestionsID = @QID and a.IsIncluded = 1
    set @Answers = (select count(*) from @Ans where Score is not null)
    if @Answers = 0 set @Answers = (select count(*) from @Ans)
    set @Rank = case when @Roll < 65 then 1 when @Roll < 85 then 2 when @Roll < 97 then 3 else 99 end
    if @Rank > @Answers set @Rank = @Answers
    select @A = AnswerID from @Ans where Rnk = @Rank
    if @A is not null BEGIN
        if @Measured = 1 BEGIN
            -- a figure inside the chosen band: its limit, or past the last limit for the "otherwise" band
            select top 1 @Opts = ltrim(rtrim(d.Options)) from {[SchemaName]}.Playbooks_AnswerData d
            where d.Playbooks_AnswersID = @A and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number' and d.Options is not null
            set @Op = case when @Opts = 'otherwise' then 'else' when @Opts like '<=%' then '<=' when @Opts like '>=%' then '>=' when @Opts like '<%' then '<'
                           when @Opts like '>%' then '>' else '=' end
            set @Lim = try_cast(trim(replace(replace(replace(@Opts, '<', ''), '>', ''), '=', '')) as decimal(19,4))
            if @Op = 'else'
                select @Figure = case when max(case when ltrim(d.Options) like '>%' then 1 else 0 end) = 1
                                      then floor(min(try_cast(trim(replace(replace(replace(d.Options, '<', ''), '>', ''), '=', '')) as decimal(19,4))) / 2)
                                      else max(try_cast(trim(replace(replace(replace(d.Options, '<', ''), '>', ''), '=', '')) as decimal(19,4))) * 2 + 1 end
                from   {[SchemaName]}.Playbooks_Answers a join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswersID = a.Playbooks_AnswersID
                where  a.Playbooks_QuestionsID = @QID and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number' and ltrim(d.Options) <> 'otherwise'
            else set @Figure = case @Op when '<' then @Lim - 1 when '>' then @Lim + 1 else @Lim end
            insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'MEASURE', @inPlaybookID = @inPlaybookID, @inQuestionID = @QID, @inNumber = @Figure, @inBy = @inBy
        END
        else
            insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'ANSWER', @inPlaybookID = @inPlaybookID, @inQuestionID = @QID, @inAnswerID = @A, @inBy = @inBy
        -- what the answer asks for (not the measured figure, not documents, files or links)
        delete @Items
        insert @Items (DataID, Type, Prompt, Opts)
        select d.Playbooks_AnswerDataID, {[SchemaName]}.KWName(d.ResponseTypeID), d.Prompt, d.Options
        from   {[SchemaName]}.Playbooks_AnswerData d
        where  d.Playbooks_AnswersID = (select AnswersID from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @QID) and d.IsIncluded = 1
        and    {[SchemaName]}.KWName(d.ResponseTypeID) in ('Text', 'TextLong', 'Date', 'Number', 'Choice')
        and    not ({[SchemaName]}.KWName(d.ResponseTypeID) = 'Number' and d.Options is not null)
        and    d.ValueText is null and d.ValueNumber is null and d.ValueDate is null
        order  by d.DataOrder
        declare @j int = 1, @jmax int = (select count(*) from @Items), @Text nvarchar(2000), @Date date
        while @j <= @jmax BEGIN
            select @D = DataID, @Type = Type, @Prompt = Prompt, @Opts = Opts from @Items where Seq = @j
            if @Type in ('Text', 'TextLong') BEGIN
                set @Text = case when @Type = 'Text' then N'Sample answer' else concat(N'Sample answer for the demonstration: ', lower(left(@Prompt, 1)), substring(@Prompt, 2, 200)) end
                insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inText = @Text, @inBy = @inBy
            END
            if @Type = 'Choice' BEGIN
                set @Text = (select top 1 trim(value) from string_split(@Opts, '|') where trim(value) <> '')
                if @Text is not null insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inText = @Text, @inBy = @inBy
            END
            if @Type = 'Date' BEGIN
                set @Date = case when @Prompt like '%due%' or @Prompt like '%planned%' or @Prompt like '%needed%' or @Prompt like '%complet%' or @Prompt like '%review%'
                                 then dateadd(day, 30 + (@Roll % 5) * 30, cast(@Now as date)) else dateadd(day, -(7 + @Roll % 60), cast(@Now as date)) end
                insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inDate = @Date, @inBy = @inBy
            END
            if @Type = 'Number'
                insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inNumber = 10, @inBy = @inBy
            set @j += 1
        END
        set @n += 1
    END
    set @A = null
    set @i += 1
END
update {[SchemaName]}.Playbooks set IsSample = 1, Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
set @Log = concat(N'Filled with ', @n, N' generated sample answers, to show the reports in context: this is not real data. Delete the workbook to start again.')
exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
select Answered = @n, Questions = @max
return 0
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
