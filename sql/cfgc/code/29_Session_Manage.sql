-- Code: Procedure  Session_Manage  v1.4  One person's run of a course or form: start it, give answers, submit it and score it per dimension
CREATE OR ALTER PROCEDURE {[SchemaName]}.Session_Manage (
        @inCmd              varchar(10),                -- START | RESPOND | SUBMIT | RESCORE
        @inPlaybookID       nvarchar(20)   = null,      -- START: the workbook (the active course or form)
        @inSessionID        nvarchar(20)   = null,      -- RESPOND, SUBMIT, RESCORE: the session (Workbook_Sessions)
        @inQuestionID       nvarchar(20)   = null,      -- RESPOND: the question
        @inAnswers          nvarchar(max)  = null,      -- RESPOND: the answers chosen, separated by | (a Ranking: in the order given, first = ranked first)
        @inText             nvarchar(max)  = null,      -- RESPOND: Text, LongText, Email
        @inNumber           decimal(19,4)  = null,      -- RESPOND: Number, Rating
        @inDate             date           = null,      -- RESPOND: Date
        @inParentSessionID  nvarchar(20)   = null,      -- START: the course session that opens this form
        @inParentStepKey    varchar(40)    = null,      -- START: the course step that opens it
        @inConsent          bit            = 0,         -- START: the person agreed to the use of their answers
        @inUsersID          nvarchar(20)   = null,      -- START, outside the portal only (a script, the sample generator): whose session
        @inGuestName        nvarchar(200)  = null,      -- START: a guest (no account)
        @inGuestEmail       nvarchar(200)  = null,
        @inBy               varchar(60)    = 'System'
)
as
--[Purpose : QwikWins journeys (docs/qwikwins-journeys-design.md): the workbook is the active course or form, and each
--[          person who takes it has a session (Workbook_Sessions) holding their answers (Workbook_Responses) and, once
--[          submitted, their results per dimension (Workbook_Results). The process is the same for everyone; only the
--[          results differ (Rab, 2 Dec 2026).
--[    START    a new session for the signed-in person (the next attempt), optionally opened by a course session
--[    RESPOND  an answer to one question, replacing any given before: a choice or Likert (one answer), a MultiChoice (the
--[             answers ticked), a Ranking (the answers in order: the first is ranked first), or a value typed
--[    SUBMIT   every required question answered, then the results worked out once and kept, and the session Submitted
--[    RESCORE  the results worked out again (an administrator, e.g. after correcting a score in the playbook)
--[          Scoring (1.1): each included dimension (Playbooks_Dimensions) scores by its formula, ScoreFormula (none = {AVG}),
--[          because one diagnostic adds up, another averages, another weights by rank (Rab, 3 Dec 2026). A formula is
--[          arithmetic (+ - * / brackets, round, abs, iif, case, isnull ...) over these references:
--[              its questions    {SUM} {AVG} {MIN} {MAX} {COUNT} of their scores (a choice: the answer's; ticked: their total;
--[                               a Ranking: the one ranked first; a Number or Rating: the number typed)
--[                               {RANKn} the scores of the answers ranked n (John Elford's Change Blockers: {RANK1} + 0.3 * {RANK2})
--[              any question     {Q:key} its score, {Q:key#n} the score of its answer ranked n
--[              other dimensions {D:key} one's score; {DSUM:set} {DAVG:set} {DMIN:set} {DMAX:set} {DCOUNT:set} over a set
--[                               (e.g. an overall score); worked out after the dimensions without them
--[          A reference with no answer is null. Anything else in a formula is refused, so nothing but arithmetic is run.
--[          With one question, the band and texts come from the answer ranked first (or chosen); a dimension with Bands
--[          (e.g. "Emerging: <= 2 | Building: <= 4 | Thriving: otherwise") takes its band from them instead.
--[          A formula that fails leaves that score empty on SUBMIT (the person is never stopped), and stops a RESCORE.
--[1.0              02/12/26    Rab / Claude    Initial release (QwikWins stage 1)
--[1.1              03/12/26    Rab / Claude    scoring by formula (ScoreFormula) in place of ScoreMethod and RankWeights
--[1.2              03/12/26    Rab / Claude    a persona (viewing as another person) cannot start, answer or submit for them
--[1.3              03/12/26    Rab / Claude    a session belongs to the person's organisation; the workbook may be in one above it
--[1.4              05/12/26    Rab / Claude    a workbook offered as Coming soon or Closed (Public_Workbooks) cannot be started
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Workbook nvarchar(20), @Level varchar(20), @RunMode varchar(10), @Status varchar(20), @Owner nvarchar(20), @Now datetime = getdate(),
        @Me nvarchar(20) = cast(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') as nvarchar(20)),
        @Role varchar(50) = cast(SESSION_CONTEXT(N'{[SchemaName]}.Role') as varchar(50)), @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'),
        @Type varchar(20), @Msg nvarchar(400), @n int
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('START', 'RESPOND', 'SUBMIT', 'RESCORE') BEGIN raiserror('Use START, RESPOND, SUBMIT or RESCORE.', 16, 1); return 1; END

-- @Org is the session's organisation: the person's (1.3: a workbook is offered to the organisations below the one that
-- made it, e.g. John Elford's course taken in the JE-Recovery Learning System community); @WbOrg the workbook's
declare @WbOrg nvarchar(20)
if @inCmd = 'START' set @Workbook = @inPlaybookID
else select @Workbook = PlaybooksID, @Status = SessionStatus, @Owner = UsersID, @Org = OrganisationsID from {[SchemaName]}.Workbook_Sessions where Workbook_SessionsID = @inSessionID
select @WbOrg = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @RunMode = RunMode from {[SchemaName]}.Playbooks where PlaybooksID = @Workbook
if @WbOrg is null BEGIN raiserror('Course or form not found.', 16, 1); return 1; END
if @Level <> 'Workbook' or isnull(@RunMode, '') <> 'PerPerson' BEGIN raiserror('This is not a course or form that people take one by one.', 16, 1); return 1; END
if @inCmd = 'START' BEGIN
    set @Org = case when {[SchemaName]}.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)) else @WbOrg end
    if @Org is null or not exists (select 1 from {[SchemaName]}.Org_Descendants(@WbOrg) d where d.OrganisationsID = @Org)
    BEGIN raiserror('This course or form is not offered to your organisation.', 16, 1); return 1; END
    -- 1.4: offered on a public page as Coming soon or Closed (Public_Workbooks): not yet, or no longer, taken
    if exists (select 1 from {[SchemaName]}.Public_Workbooks where PlaybooksID = @Workbook and StatusID = @Active and Availability = 'ComingSoon')
    BEGIN raiserror('This is coming soon: it cannot be started yet.', 16, 1); return 1; END
    if exists (select 1 from {[SchemaName]}.Public_Workbooks where PlaybooksID = @Workbook and StatusID = @Active and Availability = 'Closed')
    BEGIN raiserror('This is closed: it can no longer be started.', 16, 1); return 1; END
END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Session_Manage', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
-- a person works on their own session only (an administrator may rescore anyone's)
if @inCmd in ('RESPOND', 'SUBMIT') and {[SchemaName]}.Session_IsPortal() = 1 and isnull(@Owner, '') <> isnull(@Me, '-')
BEGIN raiserror('That is someone else''s session.', 16, 1); return 1; END
-- viewing as another person (a persona) shows their sessions, but never answers for them (1.2)
if @inCmd in ('START', 'RESPOND', 'SUBMIT') and {[SchemaName]}.Session_IsPortal() = 1 and isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.Persona') as int), 0) = 1
BEGIN raiserror('You are viewing as another person, so you cannot answer for them.', 16, 1); return 1; END
if @inCmd = 'RESCORE' and {[SchemaName]}.Session_IsPortal() = 1 and isnull(@Role, '') not in ('OrgAdmin', 'PortalAdmin')
BEGIN raiserror('Only an administrator can work the results out again.', 16, 1); return 1; END
if @inCmd = 'RESPOND' and @Status <> 'Started' BEGIN raiserror('This session has been submitted: its answers can no longer change.', 16, 1); return 1; END
if @inCmd = 'SUBMIT' and @Status <> 'Started' BEGIN raiserror('This session has been submitted already.', 16, 1); return 1; END

BEGIN TRY
---------------------------------------------------------------------------------------------- START
if @inCmd = 'START' BEGIN
    declare @Who nvarchar(20) = case when {[SchemaName]}.Session_IsPortal() = 1 then @Me else @inUsersID end
    if @Who is null and nullif(trim(@inGuestEmail), '') is null throw 50000, N'Sign in, or give a name and email address, to start.', 1
    if @inParentSessionID is not null and not exists (select 1 from {[SchemaName]}.Workbook_Sessions where Workbook_SessionsID = @inParentSessionID
                                                      and (UsersID = @Who or (@Who is null and GuestEmail = @inGuestEmail)))
        throw 50000, N'The course session that opens this form was not found.', 1
    BEGIN TRAN
    insert into {[SchemaName]}.Workbook_Sessions (StatusID, OrganisationsID, PlaybooksID, UsersID, GuestName, GuestEmail, Attempt, SessionStatus, CurrentStepKey,
           ParentSessionID, ParentStepKey, StartedDate, ConsentGiven, Created, CreatedBy)
    select @Active, @Org, @Workbook, @Who, nullif(trim(@inGuestName), ''), nullif(trim(@inGuestEmail), ''),
           isnull((select max(Attempt) from {[SchemaName]}.Workbook_Sessions s where s.PlaybooksID = @Workbook
                   and ((@Who is not null and s.UsersID = @Who) or (@Who is null and s.GuestEmail = @inGuestEmail))), 0) + 1,
           'Started', (select top 1 QuestionKey from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @Workbook and IsIncluded = 1 order by DisplayOrder),
           @inParentSessionID, @inParentStepKey, @Now, case when @inConsent = 1 then @Now end, @Now, @inBy
    select top 1 @inSessionID = Workbook_SessionsID from {[SchemaName]}.Workbook_Sessions where PlaybooksID = @Workbook and CreatedBy = @inBy and Created = @Now order by ID desc
    update {[SchemaName]}.Playbooks set StartedDate = @Now where PlaybooksID = @Workbook and StartedDate is null
    COMMIT
    select * from {[SchemaName]}.Workbook_Sessions where Workbook_SessionsID = @inSessionID
    return 0
END

---------------------------------------------------------------------------------------------- RESPOND
if @inCmd = 'RESPOND' BEGIN
    select @Type = isnull(QuestionType, 'Choice') from {[SchemaName]}.Playbooks_Questions
    where Playbooks_QuestionsID = @inQuestionID and PlaybooksID = @Workbook and IsIncluded = 1
    if @Type is null throw 50000, N'That question is not part of this course or form.', 1
    if @Type in ('Info', 'Content', 'Form', 'Payment') throw 50000, N'This step is not answered here.', 1
    declare @Given table (Seq int identity primary key, AnswerID nvarchar(20))
    insert @Given (AnswerID) select trim(value) from string_split(isnull(@inAnswers, ''), '|') where trim(value) <> ''
    if exists (select 1 from @Given g where not exists (select 1 from {[SchemaName]}.Playbooks_Answers a where a.Playbooks_AnswersID = g.AnswerID
                                                         and a.Playbooks_QuestionsID = @inQuestionID and a.IsIncluded = 1))
        throw 50000, N'That answer is not one of this question''s.', 1
    if (select count(distinct AnswerID) from @Given) <> (select count(*) from @Given) throw 50000, N'An answer was given twice.', 1
    if @Type in ('Choice', 'Likert') and (select count(*) from @Given) > 1 throw 50000, N'Choose one answer.', 1
    if @Type = 'Ranking' and exists (select 1 from @Given)
       and (select count(*) from @Given) <> (select count(*) from {[SchemaName]}.Playbooks_Answers where Playbooks_QuestionsID = @inQuestionID and IsIncluded = 1)
        throw 50000, N'Put every option in order.', 1
    if @Type = 'Email' and nullif(trim(@inText), '') is not null and trim(@inText) not like '%_@_%._%' throw 50000, N'That is not an email address.', 1
    BEGIN TRAN
    delete {[SchemaName]}.Workbook_Responses where Workbook_SessionsID = @inSessionID and Playbooks_QuestionsID = @inQuestionID
    if exists (select 1 from @Given)
        insert into {[SchemaName]}.Workbook_Responses (StatusID, OrganisationsID, Workbook_SessionsID, Playbooks_QuestionsID, Playbooks_AnswersID, ResponseRank,
               AnsweredDate, Created, CreatedBy)
        select @Active, @Org, @inSessionID, @inQuestionID, AnswerID, case when @Type = 'Ranking' then Seq end, @Now, @Now, @inBy from @Given order by Seq
    else if nullif(trim(@inText), '') is not null or @inNumber is not null or @inDate is not null
        insert into {[SchemaName]}.Workbook_Responses (StatusID, OrganisationsID, Workbook_SessionsID, Playbooks_QuestionsID, ValueText, ValueNumber, ValueDate,
               AnsweredDate, Created, CreatedBy)
        values (@Active, @Org, @inSessionID, @inQuestionID, nullif(trim(@inText), ''), @inNumber, @inDate, @Now, @Now, @inBy)
    update {[SchemaName]}.Workbook_Sessions set CurrentStepKey = (select QuestionKey from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID),
           Modified = @Now, ModifiedBy = @inBy
    where  Workbook_SessionsID = @inSessionID
    COMMIT
    select Saved = cast(1 as bit)
    return 0
END

---------------------------------------------------------------------------------------------- SUBMIT and RESCORE: the results
if @inCmd = 'SUBMIT' BEGIN
    select @n = count(*), @Msg = string_agg(cast(coalesce(q.QuestionNumber, q.Title) as nvarchar(max)), ', ')
    from   {[SchemaName]}.Playbooks_Questions q
    where  q.PlaybooksID = @Workbook and q.IsIncluded = 1 and q.IsRequired = 1 and q.ShowWhen is null
    and    not exists (select 1 from {[SchemaName]}.Workbook_Responses r where r.Workbook_SessionsID = @inSessionID and r.Playbooks_QuestionsID = q.Playbooks_QuestionsID)
    if @n > 0 BEGIN set @Msg = left(concat(N'Answer every required question first: ', @Msg, N'.'), 400); throw 50000, @Msg, 1; END
END
-- every answer given, with its rank (1 when not ranked) and its score: the answer's, or the number typed
declare @QR table (QID nvarchar(20), QKey varchar(40), DimensionKey varchar(40), Rnk int, Score decimal(19,4), AnswerID nvarchar(20))
insert @QR (QID, QKey, DimensionKey, Rnk, Score, AnswerID)
select q.Playbooks_QuestionsID, q.QuestionKey, q.DimensionKey, isnull(r.ResponseRank, 1), coalesce(a.Score, r.ValueNumber), a.Playbooks_AnswersID
from   {[SchemaName]}.Playbooks_Questions q
join   {[SchemaName]}.Workbook_Responses r on r.Playbooks_QuestionsID = q.Playbooks_QuestionsID and r.Workbook_SessionsID = @inSessionID
left join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = r.Playbooks_AnswersID
where  q.PlaybooksID = @Workbook and q.IsIncluded = 1
-- each answered question's score: a Ranking, the answer ranked first; several ticked, their total; else the answer chosen
-- or the number typed. The answer that sets the band and texts is the one ranked first (or chosen).
declare @QS table (QID nvarchar(20) primary key, QKey varchar(40), DimensionKey varchar(40), Score decimal(19,4), AnswerID nvarchar(20))
insert @QS (QID, QKey, DimensionKey, Score, AnswerID)
select r.QID, r.QKey, r.DimensionKey,
       case when isnull(q.QuestionType, 'Choice') = 'Ranking' then max(case when r.Rnk = 1 then r.Score end)
            when isnull(q.QuestionType, 'Choice') = 'MultiChoice' then sum(r.Score)
            else max(r.Score) end,
       max(case when r.Rnk = 1 then r.AnswerID end)
from   @QR r join {[SchemaName]}.Playbooks_Questions q on q.Playbooks_QuestionsID = r.QID
group  by r.QID, r.QKey, r.DimensionKey, q.QuestionType
-- each included dimension's score, from its formula (none = {AVG}); a formula using other dimensions is worked out after
-- those that do not, so a total over the blockers sees every blocker's score
declare @R table (DimensionKey varchar(40) primary key, DimensionSet nvarchar(60), Seq int, Formula nvarchar(1000), Score decimal(19,4),
                  Band nvarchar(50), AnswerID nvarchar(20), Questions int, Bands nvarchar(500), Problem nvarchar(400))
insert @R (DimensionKey, DimensionSet, Seq, Formula, AnswerID, Questions, Bands)
select d.DimensionKey, d.DimensionSet,
       row_number() over (order by case when d.ScoreFormula like '%{D%' then 1 else 0 end, d.DisplayOrder, d.ID),
       isnull(nullif(trim(d.ScoreFormula), ''), '{AVG}'),
       (select max(s.AnswerID) from @QS s where s.DimensionKey = d.DimensionKey having count(*) = 1),
       (select count(*) from @QS s where s.DimensionKey = d.DimensionKey), d.Bands
from   {[SchemaName]}.Playbooks_Dimensions d
where  d.PlaybooksID = @Workbook and d.IsIncluded = 1
declare @Seq int = 0, @F nvarchar(max), @Chk nvarchar(max), @Tok nvarchar(200), @Val decimal(19,4), @Has bit, @Lit nvarchar(60), @Agg varchar(10),
        @Arg nvarchar(150), @Rk int, @v decimal(19,4), @sql nvarchar(max), @Dim varchar(40), @Set nvarchar(60), @Qn int, @Words varchar(400)
while 1 = 1 BEGIN
    select top 1 @Seq = Seq, @Dim = DimensionKey, @Set = DimensionSet, @F = Formula, @Qn = Questions from @R where Seq > @Seq order by Seq
    if @@rowcount = 0 break
    set @Msg = null
    -- each {reference} replaced by its value (none: null)
    while @Msg is null and charindex('{', @F) > 0 BEGIN
        set @Tok = substring(@F, charindex('{', @F) + 1, charindex('}', @F + '}', charindex('{', @F)) - charindex('{', @F) - 1)
        select @Val = null, @Has = 1, @Agg = upper(@Tok), @Arg = null, @Rk = null
        if charindex(':', @Tok) > 0 select @Agg = upper(left(@Tok, charindex(':', @Tok) - 1)), @Arg = substring(@Tok, charindex(':', @Tok) + 1, 150)
        if @Agg in ('SUM', 'AVG', 'MIN', 'MAX', 'COUNT') and @Arg is null
            select @Val = case @Agg when 'SUM' then sum(Score) when 'AVG' then avg(Score) when 'MIN' then min(Score) when 'MAX' then max(Score)
                                     else count(*) end
            from   @QS where DimensionKey = @Dim
        else if @Agg like 'RANK[0-9]%' and @Arg is null and try_cast(substring(@Agg, 5, 3) as int) is not null
            -- the scores ranked n, over its questions (0 when nothing was ranked n, once anything was answered)
            select @Val = case when @Qn > 0 then isnull(sum(Score), 0) end from @QR where DimensionKey = @Dim and Rnk = try_cast(substring(@Agg, 5, 3) as int)
        else if @Agg = 'Q' and @Arg is not null BEGIN
            if charindex('#', @Arg) > 0 select @Rk = try_cast(substring(@Arg, charindex('#', @Arg) + 1, 5) as int), @Arg = left(@Arg, charindex('#', @Arg) - 1)
            if not exists (select 1 from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @Workbook and QuestionKey = @Arg) set @Has = 0
            else if @Rk is null select @Val = max(Score) from @QS where QKey = @Arg
            else select @Val = sum(Score) from @QR where QKey = @Arg and Rnk = @Rk
        END
        else if @Agg = 'D' and @Arg is not null BEGIN
            if not exists (select 1 from @R where DimensionKey = @Arg) set @Has = 0
            else select @Val = Score from @R where DimensionKey = @Arg and Seq < @Seq
        END
        else if @Agg in ('DSUM', 'DAVG', 'DMIN', 'DMAX', 'DCOUNT') and @Arg is not null
            select @Val = case @Agg when 'DSUM' then sum(Score) when 'DAVG' then avg(Score) when 'DMIN' then min(Score) when 'DMAX' then max(Score)
                                     else count(Score) end
            from   @R where DimensionSet = @Arg and DimensionKey <> @Dim and Seq < @Seq
        else set @Has = 0
        if @Has = 0 set @Msg = concat(N'{', @Tok, N'} is not something a score formula can use.')
        else BEGIN
            set @Lit = case when @Val is null then 'null' when @Val < 0 then concat('(', cast(@Val as varchar(40)), ')') else cast(@Val as varchar(40)) end
            set @F = replace(@F, concat('{', @Tok, '}'), @Lit)
        END
    END
    -- what is left may only be numbers, + - * / ( ) , comparisons and these words: nothing else ever reaches the database
    if @Msg is null BEGIN
        -- the words taken out one at a time, longest first (so "or" is never taken out of "floor" before "floor" is)
        select @Chk = lower(@F), @Words = 'coalesce,greatest,ceiling,isnull,nullif,round,floor,power,least,sqrt,case,when,then,else,null,abs,iif,end,and,not,or,'
        while len(@Words) > 0 BEGIN
            select @Chk = replace(@Chk, left(@Words, charindex(',', @Words) - 1), ' '), @Words = substring(@Words, charindex(',', @Words) + 1, 400)
        END
        if patindex('%[^0-9.+*/()<>=, -]%', @Chk) > 0 set @Msg = N'The score formula may only use numbers, + - * / ( ), comparisons and the references in {}.'
    END
    if @Msg is null BEGIN
        set @sql = concat(N'select @v = cast((', @F, N') as decimal(19,4))')
        -- a formula that fails (e.g. a division by nought) stops only itself, never the caller's transaction
        set xact_abort off
        BEGIN TRY exec sp_executesql @sql, N'@v decimal(19,4) output', @v = @v output END TRY
        BEGIN CATCH select @v = null, @Msg = left(concat(N'The score formula failed: ', error_message()), 400) END CATCH
        set xact_abort on
    END
    update @R set Score = case when @Msg is null then @v end, Problem = @Msg where Seq = @Seq
END
if @inCmd = 'RESCORE' and exists (select 1 from @R where Problem is not null) BEGIN
    select @Msg = left(string_agg(cast(concat(DimensionKey, ': ', Problem) as nvarchar(max)), N' | '), 400) from @R where Problem is not null;
    throw 50000, @Msg, 1
END
-- only what has something to show: answered questions, or a formula over other dimensions or named questions
delete @R where Questions = 0 and Formula not like '%{D%' and Formula not like '%{Q:%'
delete @R where Questions = 0 and Score is null
-- the band: from the dimension's bands, else from the answer that set the score
declare @Bands nvarchar(500), @Score decimal(19,4), @Band nvarchar(50)
declare b cursor local fast_forward for select DimensionKey, Bands, Score from @R where nullif(trim(Bands), '') is not null
open b; fetch b into @Dim, @Bands, @Score
while @@fetch_status = 0 BEGIN
    set @Band = null
    select top 1 @Band = x.Label
    from  (select Seq = row_number() over (order by (select null)), Label = trim(left(value, charindex(':', value + ':') - 1)),
                  Cond = trim(substring(value, charindex(':', value + ':') + 1, 200))
           from string_split(@Bands, '|')) x
    cross apply (select Op = case when x.Cond = 'otherwise' then 'else' when x.Cond like '<=%' then '<=' when x.Cond like '>=%' then '>='
                                  when x.Cond like '<%' then '<' when x.Cond like '>%' then '>' else '=' end,
                        Lim = try_cast(trim(replace(replace(replace(x.Cond, '<', ''), '>', ''), '=', '')) as decimal(19,4))) c
    where  c.Op = 'else' or (c.Op = '<=' and @Score <= c.Lim) or (c.Op = '>=' and @Score >= c.Lim) or (c.Op = '<' and @Score < c.Lim)
        or (c.Op = '>' and @Score > c.Lim) or (c.Op = '=' and @Score = c.Lim)
    order  by x.Seq
    update @R set Band = @Band where DimensionKey = @Dim
    fetch b into @Dim, @Bands, @Score
END
close b; deallocate b
update r set Band = a.Band from @R r join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = r.AnswerID where r.Band is null

BEGIN TRAN
delete {[SchemaName]}.Workbook_Results where Workbook_SessionsID = @inSessionID
insert into {[SchemaName]}.Workbook_Results (StatusID, OrganisationsID, Workbook_SessionsID, DimensionKey, Score, Band, Playbooks_AnswersID, Questions, ScoredDate, Created, CreatedBy)
select @Active, @Org, @inSessionID, DimensionKey, cast(round(Score, 2) as decimal(8,2)), Band, AnswerID, Questions, @Now, @Now, @inBy from @R
if @inCmd = 'SUBMIT'
    update {[SchemaName]}.Workbook_Sessions set SessionStatus = 'Submitted', SubmittedDate = @Now, Modified = @Now, ModifiedBy = @inBy
    where  Workbook_SessionsID = @inSessionID
COMMIT
select r.DimensionKey, d.Name, r.Score, r.Band, r.Questions, a.Feedback, a.Advice
from   {[SchemaName]}.Workbook_Results r
join   {[SchemaName]}.Playbooks_Dimensions d on d.PlaybooksID = @Workbook and d.DimensionKey = r.DimensionKey
left join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = r.Playbooks_AnswersID
where  r.Workbook_SessionsID = @inSessionID
order  by d.DisplayOrder
return 0
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
