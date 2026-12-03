-- Code: Procedure  Workbook_Prefill  v1.0  Proposes answers for a workbook from the organisation's other workbooks: the same requirement, or one mapped to it
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Prefill (
        @inCmd          varchar(10),                -- PREVIEW | APPLY
        @inPlaybookID   nvarchar(20),               -- the workbook to fill
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : answer once, reuse everywhere (Rab, 1 Dec 2026: "if someone is ISO 27001 aligned we can then create a NIST
--[          workbook answering the questions that ISO already answers"). For each question of the workbook not answered
--[          yet, the organisation's other workbooks are searched for an answered question that is
--[              the same requirement: the same key, or copied from the same source question (CMMC 3.5.3 and NIST 3.5.3)  Full
--[              mapped to it in Playbooks_Maps (either way round), e.g. ISO 27001 A.8.5 -> NIST 3.5.3               Full | Partial
--[          The best match (Full before Partial, then the latest answer) gives the proposed answer: the answer of this
--[          question with the same score (a Partial match proposes at most the half-way answer, e.g. Partly met; a Not
--[          applicable is proposed only from a Full match). Questions answered with a figure are left alone.
--[    PREVIEW  what would be proposed
--[    APPLY    the answers are set as Proposed (ProposedFrom says where from): they score nothing until someone confirms
--[             them (Workbook_Respond CONFIRM) or chooses another answer (Rab, 1 Dec 2026: proposed, to be confirmed)
--[1.0              01/12/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Completed datetime, @Now datetime = getdate(), @Log nvarchar(2000), @Title nvarchar(200), @n int
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('PREVIEW', 'APPLY') BEGIN raiserror('Use PREVIEW or APPLY.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @Completed = CompletedDate, @Title = coalesce(Title, ShortName)
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
if @Level <> 'Workbook' BEGIN raiserror('Only a workbook can be filled in.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Prefill', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if @Completed is not null BEGIN raiserror('This workbook is complete: its answers can no longer change.', 16, 1); return 1; END

-- the questions to fill: included, not answered, not answered with a figure
declare @T table (QID nvarchar(20) primary key, Ident varchar(40), Number varchar(20), Title nvarchar(300))
insert @T
select q.Playbooks_QuestionsID, coalesce(q.LinkKey, q.QuestionKey), q.QuestionNumber, coalesce(q.Title, q.Question, q.QuestionFormal)
from   {[SchemaName]}.Playbooks_Questions q
where  q.PlaybooksID = @inPlaybookID and q.IsIncluded = 1 and q.AnswersID is null
and    not exists (select 1 from {[SchemaName]}.Playbooks_Answers a join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswersID = a.Playbooks_AnswersID
                   where a.Playbooks_QuestionsID = q.Playbooks_QuestionsID and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number'
                   and (left(ltrim(d.Options), 1) in ('<', '>', '=') or ltrim(rtrim(d.Options)) = 'otherwise'))

-- the answers given elsewhere in the organisation (confirmed ones only)
declare @S table (QID nvarchar(20) primary key, Ident varchar(40), Workbook nvarchar(200), Number varchar(20), Title nvarchar(300), Answer nvarchar(200),
                  Score decimal(8,2), AnsweredDate datetime)
insert @S
select q.Playbooks_QuestionsID, coalesce(q.LinkKey, q.QuestionKey), coalesce(p.Title, p.ShortName), q.QuestionNumber, coalesce(q.Title, q.Question, q.QuestionFormal),
       a.AnswerFormal, a.Score, q.AnsweredDate
from   {[SchemaName]}.Playbooks p
join   {[SchemaName]}.Playbooks_Questions q on q.PlaybooksID = p.PlaybooksID
join   {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = q.AnswersID
where  p.OrganisationsID = @Org and p.PlaybooksID <> @inPlaybookID and {[SchemaName]}.KWName(p.LevelID) = 'Workbook'
and    q.IsIncluded = 1 and q.ProposedFrom is null

-- every match, and the best one per question
declare @M table (TQID nvarchar(20), SQID nvarchar(20), Strength varchar(10), Rnk int)
insert @M (TQID, SQID, Strength, Rnk)
select x.TQID, x.SQID, x.Strength,
       row_number() over (partition by x.TQID order by case x.Strength when 'Full' then 0 else 1 end, x.AnsweredDate desc)
from  (select t.QID TQID, s.QID SQID, 'Full' Strength, s.AnsweredDate from @T t join @S s on s.Ident = t.Ident
       union all
       select t.QID, s.QID, m.Strength, s.AnsweredDate from @T t join {[SchemaName]}.Playbooks_Maps m on m.ToKey = t.Ident join @S s on s.Ident = m.FromKey
       union all
       select t.QID, s.QID, m.Strength, s.AnsweredDate from @T t join {[SchemaName]}.Playbooks_Maps m on m.FromKey = t.Ident join @S s on s.Ident = m.ToKey) x

declare @P table (QID nvarchar(20) primary key, AnswerID nvarchar(20), Answer nvarchar(200), Number varchar(20), Title nvarchar(300), FromText nvarchar(500), Strength varchar(10))
insert @P
select t.QID, pa.Playbooks_AnswersID, pa.AnswerFormal, t.Number, t.Title,
       left(concat(s.Workbook, N' · ', s.Number, N' ', s.Title, N': ', s.Answer, case when m.Strength = 'Partial' then N' (covers part of this requirement)' end), 500),
       m.Strength
from   @M m
join   @T t on t.QID = m.TQID
join   @S s on s.QID = m.SQID
cross apply (select Want = case when s.Score is null then null when m.Strength = 'Full' then s.Score when s.Score > 50 then 50 else s.Score end) w
cross apply (select top 1 a.Playbooks_AnswersID, a.AnswerFormal from {[SchemaName]}.Playbooks_Answers a
             where a.Playbooks_QuestionsID = t.QID and a.IsIncluded = 1
             and  ((w.Want is null and a.Score is null and m.Strength = 'Full' and s.Score is null) or a.Score = w.Want)
             order by a.AnswerOrder) pa
where  m.Rnk = 1

if @inCmd = 'PREVIEW' BEGIN
    -- one result: the proposals, each with the totals (none: one empty row with the totals)
    if exists (select 1 from @P)
        select Number, Title, Answer, FromText, Strength, Questions = (select count(*) from @T), Proposed = (select count(*) from @P) from @P order by Number
    else
        select Number = cast(null as varchar(20)), Title = cast(null as nvarchar(300)), Answer = cast(null as nvarchar(200)), FromText = cast(null as nvarchar(500)),
               Strength = cast(null as varchar(10)), Questions = (select count(*) from @T), Proposed = 0
    return 0
END

BEGIN TRY
if not exists (select 1 from @P) throw 50000, N'Nothing to propose: no other workbook of yours answers these requirements yet.', 1
BEGIN TRAN
update q set AnswersID = p.AnswerID, ProposedFrom = p.FromText, Score = null, RiskLevelID = null, AnsweredBy = null, AnsweredDate = null,
             ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', 'Proposed'), Modified = @Now, ModifiedBy = @inBy
from   {[SchemaName]}.Playbooks_Questions q join @P p on p.QID = q.Playbooks_QuestionsID
where  q.AnswersID is null
set @n = @@rowcount
declare @Q nvarchar(20), @Text nvarchar(2000)
declare c cursor local fast_forward for select QID, concat(N'Proposed: ', Answer, N', from ', FromText, N'. To be confirmed.') from @P
open c; fetch c into @Q, @Text
while @@fetch_status = 0 BEGIN
    exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks_Questions', @inID = @Q, @inText = @Text, @inBy = @inBy
    fetch c into @Q, @Text
END
close c; deallocate c
set @Log = concat(@n, N' answer(s) proposed from the organisation''s other workbooks (', (select count(*) from @P where Strength = 'Full'), N' the same requirement, ',
                  (select count(*) from @P where Strength = 'Partial'), N' covering part of it): each is to be confirmed.')
exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
COMMIT
select Proposed = @n, Questions = (select count(*) from @T)
return 0
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
