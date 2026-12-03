-- Code: Procedure  Workbook_SampleData  v1.1  Fills a workbook with generated sample answers, so its reports can be seen in context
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
--[          A PROJECT (1.1, Rab 3 Dec 2026, the CHAS End-to-End Delivery playbook: "remember to add sample data"): a workbook
--[          whose answers ask for START_ / FINISH_ / DECIDED_ dates is filled as one project part-way through, step by step
--[          in order: the first 55% done (dates one after another, in the past), then in progress (the first one late, so the
--[          timeline shows it), then not started or waiting for a decision (planned ahead); a step whose guidance says it is
--[          "Not needed ..." is not needed. Numbers by what they are (budget, sprints, change requests, value).
--[1.0              02/12/26    Rab / Claude    Initial release
--[1.1              03/12/26    Rab / Claude    a project: in order, with a believable timeline; numbers by their prompt; every
--[                                             question's items filled (1.0 filled only the first question's: the item numbers ran on)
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
declare @Q table (Seq int identity primary key, QID nvarchar(20), Roll int, Measured bit, NotNeeded bit)
insert @Q (QID, Roll, Measured, NotNeeded)
select q.Playbooks_QuestionsID, abs(checksum(q.QuestionKey, 'sample')) % 100,
       case when exists (select 1 from {[SchemaName]}.Playbooks_Answers a join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswersID = a.Playbooks_AnswersID
                         where a.Playbooks_QuestionsID = q.Playbooks_QuestionsID and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number'
                         and (left(ltrim(d.Options), 1) in ('<', '>', '=') or ltrim(rtrim(d.Options)) = 'otherwise')) then 1 else 0 end,
       case when q.Guidance like 'Not needed%' then 1 else 0 end
from   {[SchemaName]}.Playbooks_Questions q
where  q.PlaybooksID = @inPlaybookID and q.IsIncluded = 1 and q.AnswersID is null
order  by q.DisplayOrder

declare @i int = 1, @max int = (select count(*) from @Q), @QID nvarchar(20), @Roll int, @Measured bit, @A nvarchar(20), @Rank int, @Answers int,
        @D nvarchar(20), @Type varchar(20), @Prompt nvarchar(500), @Opts nvarchar(1000), @Figure decimal(19,4), @Op varchar(10), @Lim decimal(19,4)
declare @R table (Saved bit)
declare @Ans table (Rnk int, AnswerID nvarchar(20), Score decimal(8,2), High bit, Ord int)
declare @Items table (Seq int identity primary key, DataID nvarchar(20), Type varchar(20), Prompt nvarchar(500), Opts nvarchar(1000), DataKey varchar(40))
-- a project (1.1): its timeline is filled in order, from a start some weeks back
declare @Timeline bit = case when exists (select 1 from {[SchemaName]}.Playbooks_AnswerData where PlaybooksID = @inPlaybookID
                              and (DataKey like 'START[_]%' or DataKey like 'FINISH[_]%' or DataKey like 'DECIDED[_]%')) then 1 else 0 end,
        @NotNeeded bit, @Stage varchar(10), @Dur int, @LateDone bit = 0, @Today date = cast(getdate() as date)
declare @Cursor date = dateadd(day, -10 * ceiling(@max * 0.55), @Today)   -- about 9 days a step, so the done ones end before today
BEGIN TRY
while @i <= @max BEGIN
    select @QID = QID, @Roll = Roll, @Measured = Measured, @NotNeeded = NotNeeded from @Q where Seq = @i
    -- the answers from best to worst (Not applicable last, used only when there is nothing else)
    delete @Ans
    insert @Ans select row_number() over (order by case when a.Score is null then 1 else 0 end, a.Score desc, a.AnswerOrder), a.Playbooks_AnswersID, a.Score,
                       case when {[SchemaName]}.KWName(a.RiskLevelID) in ('High', 'Critical') then 1 else 0 end, a.AnswerOrder
    from   {[SchemaName]}.Playbooks_Answers a where a.Playbooks_QuestionsID = @QID and a.IsIncluded = 1
    set @Answers = (select count(*) from @Ans where Score is not null)
    if @Answers = 0 set @Answers = (select count(*) from @Ans)
    if @Timeline = 1 BEGIN
        -- a project (1.1): done, then in progress, then not started (or waiting), in the order of the steps
        set @Stage = case when @NotNeeded = 1 then 'na' when @i <= ceiling(@max * 0.55) then 'done' when @i <= ceiling(@max * 0.62) then 'progress' else 'future' end
        if @Stage = 'progress' and @Cursor < @Today set @Cursor = dateadd(day, -10, @Today)
        if @Stage = 'future' and @Cursor <= @Today set @Cursor = dateadd(day, 3, @Today)
        select top 1 @A = AnswerID from @Ans
        where (@Stage = 'na' and Score is null)
           or (@Stage = 'done' and Rnk = 1)
           or (@Stage = 'progress' and (Score > 0 and Score < 100 or Score = 0 and High = 0))
           or (@Stage = 'future' and Score = 0 and High = 0)
        order by case when @Stage = 'progress' and Score > 0 then 0 else 1 end, Ord
        if @A is null select @A = AnswerID from @Ans where Rnk = 1
        set @Dur = 4 + @Roll % 9
    END
    else BEGIN
        set @Rank = case when @Roll < 65 then 1 when @Roll < 85 then 2 when @Roll < 97 then 3 else 99 end
        if @Rank > @Answers set @Rank = @Answers
        select @A = AnswerID from @Ans where Rnk = @Rank
    END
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
        insert @Items (DataID, Type, Prompt, Opts, DataKey)
        select d.Playbooks_AnswerDataID, {[SchemaName]}.KWName(d.ResponseTypeID), d.Prompt, d.Options, d.DataKey
        from   {[SchemaName]}.Playbooks_AnswerData d
        where  d.Playbooks_AnswersID = (select AnswersID from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @QID) and d.IsIncluded = 1
        and    {[SchemaName]}.KWName(d.ResponseTypeID) in ('Text', 'TextLong', 'Date', 'Number', 'Choice')
        and    not ({[SchemaName]}.KWName(d.ResponseTypeID) = 'Number' and d.Options is not null)
        and    d.ValueText is null and d.ValueNumber is null and d.ValueDate is null
        order  by d.DataOrder
        -- the items by their own numbers: Seq keeps counting across questions (an identity is not reset by delete), so
        -- the loop runs from this question's first to its last (1.1; in 1.0 only the first question's items were filled)
        declare @j int, @jmax int, @Text nvarchar(2000), @Date date, @Key varchar(40)
        select @j = isnull(min(Seq), 1), @jmax = isnull(max(Seq), 0) from @Items
        while @j <= @jmax BEGIN
            select @D = null, @Type = null, @Prompt = null, @Opts = null, @Key = null
            select @D = DataID, @Type = Type, @Prompt = Prompt, @Opts = Opts, @Key = DataKey from @Items where Seq = @j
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
                -- a project's timeline (1.1): from the cursor; the first step in progress is late (its finish passed)
                if @Timeline = 1 and @Key like 'START[_]%' set @Date = @Cursor
                if @Timeline = 1 and @Key like 'DECIDED[_]%' set @Date = @Cursor
                if @Timeline = 1 and @Key like 'FINISH[_]%'
                    set @Date = case when @Stage = 'progress' and @LateDone = 0 then dateadd(day, -3, @Today) else dateadd(day, @Dur, @Cursor) end
                if @Timeline = 1 and @Prompt like '%warranty%' set @Date = dateadd(day, 90, @Cursor)
                insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inDate = @Date, @inBy = @inBy
            END
            if @Type = 'Number' BEGIN
                -- a believable figure by what it is (1.1)
                set @Figure = case when @Prompt like '%budget%' then 85000 when @Prompt like '%base value%' then 120000 when @Prompt like '%value achieved%' then 95000
                                   when @Prompt like '%estimated sprints%' then 6 when @Prompt like '%sprints%' then 4 when @Prompt like '%change request%' then 2
                                   when @Prompt like '%score%' then 70 else 10 end
                insert @R exec {[SchemaName]}.Workbook_Respond @inCmd = 'VALUE', @inPlaybookID = @inPlaybookID, @inDataID = @D, @inNumber = @Figure, @inBy = @inBy
            END
            set @j += 1
        END
        -- a project (1.1): the next step starts after this one (a decision takes no time)
        if @Timeline = 1 and @Stage <> 'na' BEGIN
            if @Stage = 'progress' set @LateDone = 1
            if not exists (select 1 from @Items where DataKey like 'DECIDED[_]%') or exists (select 1 from @Items where DataKey like 'FINISH[_]%')
                set @Cursor = dateadd(day, @Dur + 1, @Cursor)
            else set @Cursor = dateadd(day, 2, @Cursor)   -- decisions two days apart, so their diamonds do not sit on each other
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
