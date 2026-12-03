-- Code: Procedure  Playbook_Sync  v1.0  Linked playbooks: copy sections of another playbook keeping the link, update from the source, bring a started workbook up to a newer version
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Sync (
        @inCmd          varchar(20),                -- SECTIONS | INCLUDE | SOURCECHECK | SOURCEUPDATE | WORKBOOKCHECK | WORKBOOKUPDATE
        @inPlaybookID   nvarchar(20),               -- the playbook acted on (INCLUDE, SOURCE*: a Library playbook; WORKBOOK*: a workbook)
        @inSourceID     nvarchar(20)   = null,      -- SECTIONS, INCLUDE: the published Store playbook to copy from
        @inSections     nvarchar(max)  = null,      -- INCLUDE: the sections to copy, separated by | (none: every section)
        @inToPlaybookID nvarchar(20)   = null,      -- WORKBOOK*: the newer Library version (none: the newest)
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : playbooks built from other playbooks, and kept in step with them (Rab, 1 Dec 2026: "copy parts of another
--[          playbook and maintain the link ... if the requirement changes ... the workbook can sync").
--[    SECTIONS        the sections of a Store playbook, with their number of questions (to choose what to copy)
--[    INCLUDE         the questions of the chosen sections (with their answers, what they ask for and any rules) are copied
--[                    into an editable Library playbook of your own; each copy keeps its link (LinkSource: the source
--[                    playbook's name, LinkKey: the source question, LinkVersion: the source version). Its key is the
--[                    playbook's own prefix and the source number (CMMC:3.5.3); a question already copied is skipped
--[    SOURCECHECK     what has changed in the latest published version of each source since it was copied: questions
--[                    Changed (wording, or answers and what they ask for), Added (in a section already copied) or Removed
--[    SOURCEUPDATE    the same, applied to an editable Library playbook (make a new version first): changed wording copied,
--[                    changed answers copied afresh, added questions copied, removed ones excluded; links set to the version
--[    WORKBOOKCHECK   what moving a workbook to a newer version of its Library playbook would change: Wording, Added,
--[                    Removed, and what blocks it - Answers changed (a question's answers or what they ask for) or Rules
--[                    changed (checks and calculations): those need a new workbook
--[    WORKBOOKUPDATE  a workbook, started or not, takes the newer version's wording and added questions, and excludes the
--[                    removed ones; every answer given is kept (Rab, 1 Dec 2026: started workbooks may take wording and new
--[                    questions; changed answer lists or rules still need a new workbook)
--[          Changes are written to the notes history of the playbook updated.
--[1.0              01/12/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Status varchar(20), @ReadOnly bit, @Store nvarchar(20), @Customised bit, @Started datetime, @Completed datetime,
        @Ver varchar(10), @Name nvarchar(80), @Now datetime = getdate(), @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'),
        @Log nvarchar(2000), @Msg nvarchar(400), @n int, @CopyRules bit = 1, @ToVer varchar(10)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('SECTIONS', 'INCLUDE', 'SOURCECHECK', 'SOURCEUPDATE', 'WORKBOOKCHECK', 'WORKBOOKUPDATE')
BEGIN raiserror('Use SECTIONS, INCLUDE, SOURCECHECK, SOURCEUPDATE, WORKBOOKCHECK or WORKBOOKUPDATE.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @Status = {[SchemaName]}.KWName(PublishStatusID), @ReadOnly = IsReadOnly,
       @Store = StorePlaybooksID, @Customised = IsCustomised, @Started = StartedDate, @Completed = CompletedDate,
       @Ver = concat(VersionMajor, '.', VersionMinor), @Name = ShortName
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Playbook_Sync', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

-- what is compared or copied
declare @Changes table (Seq int identity primary key, Change varchar(20), Blocking bit not null default 0, SourceKey varchar(40), TargetKey varchar(40),
                        Number varchar(20), Title nvarchar(300), Detail nvarchar(500), SrcQ nvarchar(20), TgtQ nvarchar(20), Recopy bit not null default 0)
declare @Pairs table (SrcQ nvarchar(20) primary key, TgtQ nvarchar(20))
declare @Src table (Name nvarchar(80) primary key, ID nvarchar(20), Ver varchar(10))
declare @Sig table (QID nvarchar(20) primary key, Sig nvarchar(max))
declare @Sections table (Name nvarchar(100) primary key)
declare @RuleKeys table (RuleKey varchar(40) primary key)

BEGIN TRY
---------------------------------------------------------------------------------------------- SECTIONS
if @inCmd = 'SECTIONS' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inSourceID and {[SchemaName]}.KWName(LevelID) = 'Store'
                   and {[SchemaName]}.KWName(PublishStatusID) = 'Published')
        throw 50000, N'Choose a playbook published in the Store.', 1
    select SectionName = isnull(q.SectionName, N''), Questions = count(*), FirstOrder = min(q.DisplayOrder),
           AlreadyCopied = sum(case when t.Playbooks_QuestionsID is not null then 1 else 0 end)
    from   {[SchemaName]}.Playbooks_Questions q
    left join {[SchemaName]}.Playbooks_Questions t on t.PlaybooksID = @inPlaybookID and t.LinkKey = q.QuestionKey
    where  q.PlaybooksID = @inSourceID
    group  by q.SectionName order by min(q.DisplayOrder)
    return 0
END

---------------------------------------------------------------------------------------------- the checks before anything changes
if @inCmd in ('INCLUDE', 'SOURCEUPDATE') and (@Level <> 'Library' or @ReadOnly = 1 or (@Store is not null and @Customised = 0) or isnull(@Status, 'Draft') not in ('Draft', 'Rejected'))
    throw 50000, N'Copy into, or update, a playbook of your own in your Library that can still be changed (make a new version of it first).', 1
if @inCmd in ('WORKBOOKCHECK', 'WORKBOOKUPDATE') BEGIN
    if @Level <> 'Workbook' throw 50000, N'Only a workbook can be brought up to a newer version here.', 1
    if @Completed is not null throw 50000, N'This workbook is complete: it stays on its version.', 1
    if @inToPlaybookID is null
        select top 1 @inToPlaybookID = n.PlaybooksID
        from   {[SchemaName]}.Playbooks n join {[SchemaName]}.Playbooks w on w.PlaybooksID = @inPlaybookID
        where  n.OrganisationsID = w.OrganisationsID and {[SchemaName]}.KWName(n.LevelID) = 'Library' and n.ShortName = w.ShortName
        and   (n.VersionMajor > w.VersionMajor or (n.VersionMajor = w.VersionMajor and n.VersionMinor > w.VersionMinor))
        and    isnull({[SchemaName]}.KWName(n.PublishStatusID), '') not in ('Retired', 'Draft')
        order  by n.VersionMajor desc, n.VersionMinor desc
    select @ToVer = concat(n.VersionMajor, '.', n.VersionMinor)
    from   {[SchemaName]}.Playbooks n join {[SchemaName]}.Playbooks w on w.PlaybooksID = @inPlaybookID
    where  n.PlaybooksID = @inToPlaybookID and n.OrganisationsID = w.OrganisationsID and {[SchemaName]}.KWName(n.LevelID) = 'Library' and n.ShortName = w.ShortName
    and   (n.VersionMajor > w.VersionMajor or (n.VersionMajor = w.VersionMajor and n.VersionMinor > w.VersionMinor))
    if @ToVer is null throw 50000, N'There is no newer version of this workbook''s playbook in your Library.', 1
END
if @inCmd = 'INCLUDE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inSourceID and {[SchemaName]}.KWName(LevelID) = 'Store'
                   and {[SchemaName]}.KWName(PublishStatusID) = 'Published')
        throw 50000, N'Choose a playbook published in the Store to copy from.', 1
    if @inSourceID = @inPlaybookID throw 50000, N'A playbook cannot copy from itself.', 1
    insert @Src select ShortName, PlaybooksID, concat(VersionMajor, '.', VersionMinor) from {[SchemaName]}.Playbooks where PlaybooksID = @inSourceID
    if nullif(trim(@inSections), '') is null
        insert @Sections select distinct isnull(SectionName, N'') from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inSourceID
    else
        insert @Sections select distinct trim(value) from string_split(@inSections, '|') where trim(value) <> ''
END

---------------------------------------------------------------------------------------------- compare with the sources (SOURCE*)
if @inCmd in ('SOURCECHECK', 'SOURCEUPDATE') BEGIN
    -- each source: its latest published Store version
    insert @Src (Name, ID, Ver)
    select l.LinkSource, s.PlaybooksID, concat(s.VersionMajor, '.', s.VersionMinor)
    from  (select distinct LinkSource from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and LinkSource is not null) l
    cross apply (select top 1 p.PlaybooksID, p.VersionMajor, p.VersionMinor from {[SchemaName]}.Playbooks p
                 where p.ShortName = l.LinkSource and {[SchemaName]}.KWName(p.LevelID) = 'Store' and {[SchemaName]}.KWName(p.PublishStatusID) = 'Published'
                 order by p.VersionMajor desc, p.VersionMinor desc) s
    if not exists (select 1 from @Src) BEGIN select * from @Changes; return 0; END
    insert @Sig (QID, Sig)
    select q.Playbooks_QuestionsID,
          (select string_agg(cast(concat(a.AnswerKey, '|', a.AnswerFormal, '|', a.Score, '|', a.IsIncluded, '|', x.ds) as nvarchar(max)), N'^') within group (order by a.AnswerKey)
           from   {[SchemaName]}.Playbooks_Answers a
           outer apply (select ds = string_agg(cast(concat(d.DataKey, '|', d.ResponseTypeID, '|', d.Prompt, '|', d.IsRequired, '|', d.Options, '|', d.DataSetKind) as nvarchar(max)), N'~')
                                    within group (order by d.DataKey)
                        from {[SchemaName]}.Playbooks_AnswerData d where d.Playbooks_AnswersID = a.Playbooks_AnswersID) x
           where  a.Playbooks_QuestionsID = q.Playbooks_QuestionsID)
    from   {[SchemaName]}.Playbooks_Questions q
    where  q.PlaybooksID = @inPlaybookID or q.PlaybooksID in (select ID from @Src)
    -- changed: wording, or answers and what they ask for
    insert @Changes (Change, SourceKey, TargetKey, Number, Title, Detail, SrcQ, TgtQ, Recopy)
    select 'Changed', s.QuestionKey, t.QuestionKey, t.QuestionNumber, coalesce(s.Title, s.Question, s.QuestionFormal),
           concat(case when w.Diff = 1 then N'wording' end, case when w.Diff = 1 and isnull(ss.Sig, '') <> isnull(ts.Sig, '') then N' and ' end,
                  case when isnull(ss.Sig, '') <> isnull(ts.Sig, '') then N'answers or what they ask for' end, N' (', src.Name, N' ', src.Ver, N')'),
           s.Playbooks_QuestionsID, t.Playbooks_QuestionsID, case when isnull(ss.Sig, '') <> isnull(ts.Sig, '') then 1 else 0 end
    from   {[SchemaName]}.Playbooks_Questions t
    join   @Src src on src.Name = t.LinkSource
    join   {[SchemaName]}.Playbooks_Questions s on s.PlaybooksID = src.ID and s.QuestionKey = t.LinkKey
    left join @Sig ss on ss.QID = s.Playbooks_QuestionsID
    left join @Sig ts on ts.QID = t.Playbooks_QuestionsID
    cross apply (select Diff = case when exists (select s.Title, s.QuestionFormal, s.Question, s.Guidance, s.RequirementBasisID, s.RequirementText, s.WhyItMatters
                                                 except
                                                 select t.Title, t.QuestionFormal, t.Question, t.Guidance, t.RequirementBasisID, t.RequirementText, t.WhyItMatters)
                                    then 1 else 0 end) w
    where  t.PlaybooksID = @inPlaybookID and (w.Diff = 1 or isnull(ss.Sig, '') <> isnull(ts.Sig, ''))
    -- added: in a section of the source already copied, not copied yet
    insert @Changes (Change, SourceKey, Number, Title, Detail, SrcQ)
    select 'Added', s.QuestionKey, s.QuestionNumber, coalesce(s.Title, s.Question, s.QuestionFormal), concat(N'new in ', src.Name, N' ', src.Ver, N' (', s.SectionName, N')'), s.Playbooks_QuestionsID
    from   @Src src join {[SchemaName]}.Playbooks_Questions s on s.PlaybooksID = src.ID
    where  not exists (select 1 from {[SchemaName]}.Playbooks_Questions t where t.PlaybooksID = @inPlaybookID and t.LinkKey = s.QuestionKey)
    and    exists (select 1 from {[SchemaName]}.Playbooks_Questions t join {[SchemaName]}.Playbooks_Questions s2 on s2.PlaybooksID = src.ID and s2.QuestionKey = t.LinkKey
                   where t.PlaybooksID = @inPlaybookID and t.LinkSource = src.Name and isnull(s2.SectionName, '') = isnull(s.SectionName, ''))
    -- removed from the source
    insert @Changes (Change, SourceKey, TargetKey, Number, Title, Detail, TgtQ)
    select 'Removed', t.LinkKey, t.QuestionKey, t.QuestionNumber, coalesce(t.Title, t.Question, t.QuestionFormal), concat(N'no longer in ', src.Name, N' ', src.Ver), t.Playbooks_QuestionsID
    from   {[SchemaName]}.Playbooks_Questions t join @Src src on src.Name = t.LinkSource
    where  t.PlaybooksID = @inPlaybookID and t.IsIncluded = 1
    and    not exists (select 1 from {[SchemaName]}.Playbooks_Questions s where s.PlaybooksID = src.ID and s.QuestionKey = t.LinkKey)
END

---------------------------------------------------------------------------------------------- compare with the newer version (WORKBOOK*)
if @inCmd in ('WORKBOOKCHECK', 'WORKBOOKUPDATE') BEGIN
    insert @Sig (QID, Sig)
    select q.Playbooks_QuestionsID,
          (select string_agg(cast(concat(a.AnswerKey, '|', a.AnswerFormal, '|', a.Score, '|', a.RiskLevelID, '|', x.ds) as nvarchar(max)), N'^') within group (order by a.AnswerKey)
           from   {[SchemaName]}.Playbooks_Answers a
           outer apply (select ds = string_agg(cast(concat(d.DataKey, '|', d.ResponseTypeID, '|', d.Prompt, '|', d.IsRequired, '|', d.Options, '|', d.DataSetKind) as nvarchar(max)), N'~')
                                    within group (order by d.DataKey)
                        from {[SchemaName]}.Playbooks_AnswerData d where d.Playbooks_AnswersID = a.Playbooks_AnswersID) x
           where  a.Playbooks_QuestionsID = q.Playbooks_QuestionsID)
    from   {[SchemaName]}.Playbooks_Questions q where q.PlaybooksID in (@inPlaybookID, @inToPlaybookID)
    insert @Changes (Change, Blocking, SourceKey, TargetKey, Number, Title, Detail, SrcQ, TgtQ)
    select case when isnull(ls.Sig, '') <> isnull(ws.Sig, '') then 'Answers changed' else 'Wording' end,
           case when isnull(ls.Sig, '') <> isnull(ws.Sig, '') then 1 else 0 end,
           l.QuestionKey, w.QuestionKey, l.QuestionNumber, coalesce(l.Title, l.Question, l.QuestionFormal),
           case when isnull(ls.Sig, '') <> isnull(ws.Sig, '') then N'its answers or what they ask for changed: this needs a new workbook'
                else N'the wording changed; the answer given is kept' end,
           l.Playbooks_QuestionsID, w.Playbooks_QuestionsID
    from   {[SchemaName]}.Playbooks_Questions w
    join   {[SchemaName]}.Playbooks_Questions l on l.PlaybooksID = @inToPlaybookID and l.QuestionKey = w.QuestionKey
    left join @Sig ws on ws.QID = w.Playbooks_QuestionsID
    left join @Sig ls on ls.QID = l.Playbooks_QuestionsID
    where  w.PlaybooksID = @inPlaybookID
    and   (isnull(ls.Sig, '') <> isnull(ws.Sig, '')
        or exists (select l.SectionName, l.QuestionNumber, l.Title, l.QuestionFormal, l.Question, l.Guidance, l.RequirementBasisID, l.RequirementText, l.WhyItMatters,
                          l.LinkSource, l.LinkKey, l.LinkVersion
                   except
                   select w.SectionName, w.QuestionNumber, w.Title, w.QuestionFormal, w.Question, w.Guidance, w.RequirementBasisID, w.RequirementText, w.WhyItMatters,
                          w.LinkSource, w.LinkKey, w.LinkVersion))
    insert @Changes (Change, SourceKey, Number, Title, Detail, SrcQ)
    select 'Added', l.QuestionKey, l.QuestionNumber, coalesce(l.Title, l.Question, l.QuestionFormal), concat(N'new in version ', @ToVer), l.Playbooks_QuestionsID
    from   {[SchemaName]}.Playbooks_Questions l
    where  l.PlaybooksID = @inToPlaybookID and not exists (select 1 from {[SchemaName]}.Playbooks_Questions w where w.PlaybooksID = @inPlaybookID and w.QuestionKey = l.QuestionKey)
    insert @Changes (Change, TargetKey, Number, Title, Detail, TgtQ)
    select 'Removed', w.QuestionKey, w.QuestionNumber, coalesce(w.Title, w.Question, w.QuestionFormal),
           concat(N'not in version ', @ToVer, case when w.AnswersID is not null then N': excluded, its answer kept on record' else N': excluded' end), w.Playbooks_QuestionsID
    from   {[SchemaName]}.Playbooks_Questions w
    where  w.PlaybooksID = @inPlaybookID and w.IsIncluded = 1
    and    not exists (select 1 from {[SchemaName]}.Playbooks_Questions l where l.PlaybooksID = @inToPlaybookID and l.QuestionKey = w.QuestionKey)
    -- the checks and calculations: any difference (other than a rule being included or excluded) needs a new workbook
    if exists (select r.RuleKey, r.RuleKindID, r.ResultTypeID, r.ModeID, r.Expression, r.KeyFields, r.ActionID, r.Score, r.RiskLevelID, r.RiskValue, r.AllowEmpty, r.MaxLength
               from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inToPlaybookID
               except
               select r.RuleKey, r.RuleKindID, r.ResultTypeID, r.ModeID, r.Expression, r.KeyFields, r.ActionID, r.Score, r.RiskLevelID, r.RiskValue, r.AllowEmpty, r.MaxLength
               from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inPlaybookID)
    or exists (select r.RuleKey from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inPlaybookID
               except select r.RuleKey from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inToPlaybookID)
    or exists (select r.RuleKey, l.LineOrder, l.FieldRef, l.OperatorID, l.Value1, l.Value2, l.ValueRef, l.ResultLabel, l.Score, l.RiskLevelID, l.RiskValue
               from {[SchemaName]}.Playbooks_RuleLines l join {[SchemaName]}.Playbooks_Rules r on r.Playbooks_RulesID = l.Playbooks_RulesID where l.PlaybooksID = @inToPlaybookID
               except
               select r.RuleKey, l.LineOrder, l.FieldRef, l.OperatorID, l.Value1, l.Value2, l.ValueRef, l.ResultLabel, l.Score, l.RiskLevelID, l.RiskValue
               from {[SchemaName]}.Playbooks_RuleLines l join {[SchemaName]}.Playbooks_Rules r on r.Playbooks_RulesID = l.Playbooks_RulesID where l.PlaybooksID = @inPlaybookID)
        insert @Changes (Change, Blocking, Title, Detail)
        values ('Rules changed', 1, N'Checks and calculations', concat(N'version ', @ToVer, N' checks or works out the data differently: this needs a new workbook'))
END

---------------------------------------------------------------------------------------------- the checks only
if @inCmd in ('SOURCECHECK', 'WORKBOOKCHECK') BEGIN
    select Change, Blocking, SourceKey, TargetKey, Number, Title, Detail, ToVersion = @ToVer from @Changes order by Blocking desc, Seq
    return 0
END
if @inCmd = 'WORKBOOKUPDATE' and exists (select 1 from @Changes where Blocking = 1) BEGIN
    set @Msg = concat(N'Version ', @ToVer, N' changes answers or rules that this workbook already uses: create a new workbook from it instead.');
    throw 50000, @Msg, 1
END
if @inCmd = 'SOURCEUPDATE' and not exists (select 1 from @Changes) and not exists (select 1 from {[SchemaName]}.Playbooks_Questions t join @Src s on s.Name = t.LinkSource
                                                                                    where t.PlaybooksID = @inPlaybookID and isnull(t.LinkVersion, '') <> s.Ver)
    throw 50000, N'Already up to date with its sources.', 1

BEGIN TRAN
---------------------------------------------------------------------------------------------- INCLUDE
if @inCmd = 'INCLUDE' BEGIN
    declare @Prefix varchar(30) = (select top 1 left(QuestionKey, charindex(':', QuestionKey) - 1) from {[SchemaName]}.Playbooks_Questions
                                   where PlaybooksID = @inPlaybookID and charindex(':', QuestionKey) > 1 group by left(QuestionKey, charindex(':', QuestionKey) - 1) order by count(*) desc)
    set @Prefix = coalesce(@Prefix, left(upper(translate(@Name, ' -./&()', '_______')), 20))
    insert @Changes (Change, SourceKey, TargetKey, Number, Title, SrcQ)
    select 'Added', s.QuestionKey, left(concat(@Prefix, ':', coalesce(s.QuestionNumber, s.QuestionKey)), 40), s.QuestionNumber, coalesce(s.Title, s.Question, s.QuestionFormal), s.Playbooks_QuestionsID
    from   {[SchemaName]}.Playbooks_Questions s join @Sections x on x.Name = isnull(s.SectionName, N'')
    where  s.PlaybooksID = @inSourceID
    and    not exists (select 1 from {[SchemaName]}.Playbooks_Questions t where t.PlaybooksID = @inPlaybookID
                       and (t.LinkKey = s.QuestionKey or t.QuestionKey = left(concat(@Prefix, ':', coalesce(s.QuestionNumber, s.QuestionKey)), 40)))
    if not exists (select 1 from @Changes) throw 50000, N'Every question of those sections is in this playbook already.', 1
END

---------------------------------------------------------------------------------------------- the questions added (INCLUDE, SOURCEUPDATE, WORKBOOKUPDATE)
insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title,
       QuestionFormal, Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID, RiskStatement, CommentRequired, ResponsibleGroup,
       AccountableGroup, ConsultedGroup, InformedGroup, IsIncluded, ExclusionReason, ChangedInVersion, LinkSource, LinkKey, LinkVersion, Created, CreatedBy)
select @Active, @Org, @inPlaybookID,
       case when @inCmd = 'WORKBOOKUPDATE' then s.QuestionKey
            when @inCmd = 'INCLUDE' then c.TargetKey
            else left(concat(coalesce((select top 1 left(QuestionKey, charindex(':', QuestionKey) - 1) from {[SchemaName]}.Playbooks_Questions
                                       where PlaybooksID = @inPlaybookID and LinkSource = src.Name and charindex(':', QuestionKey) > 1), 'Q'),
                             ':', coalesce(s.QuestionNumber, s.QuestionKey)), 40) end,
       s.SectionName, s.DisplayOrder, s.QuestionNumber, s.Title, s.QuestionFormal, s.Question, s.Guidance, s.RequirementBasisID, s.RequirementText, s.WhyItMatters,
       s.Weighting, s.ImpactID, s.RiskStatement, s.CommentRequired, s.ResponsibleGroup, s.AccountableGroup, s.ConsultedGroup, s.InformedGroup, s.IsIncluded, s.ExclusionReason,
       case when @inCmd = 'WORKBOOKUPDATE' then s.ChangedInVersion else @Ver end,
       case when @inCmd = 'WORKBOOKUPDATE' then s.LinkSource else src.Name end,
       case when @inCmd = 'WORKBOOKUPDATE' then s.LinkKey else s.QuestionKey end,
       case when @inCmd = 'WORKBOOKUPDATE' then s.LinkVersion else src.Ver end,
       @Now, @inBy
from   @Changes c
join   {[SchemaName]}.Playbooks_Questions s on s.Playbooks_QuestionsID = c.SrcQ
left join @Src src on src.ID = s.PlaybooksID
where  c.Change = 'Added'
order  by s.DisplayOrder
-- the copies, matched to their source question (new questions get their IDs from the table's trigger)
insert @Pairs (SrcQ, TgtQ)
select c.SrcQ, t.Playbooks_QuestionsID
from   @Changes c
join   {[SchemaName]}.Playbooks_Questions s on s.Playbooks_QuestionsID = c.SrcQ
join   {[SchemaName]}.Playbooks_Questions t on t.PlaybooksID = @inPlaybookID
       and ((@inCmd = 'WORKBOOKUPDATE' and t.QuestionKey = s.QuestionKey) or (@inCmd <> 'WORKBOOKUPDATE' and t.LinkKey = s.QuestionKey))
where  c.Change = 'Added'

---------------------------------------------------------------------------------------------- SOURCEUPDATE: changed and removed
if @inCmd = 'SOURCEUPDATE' BEGIN
    update t set Title = s.Title, QuestionFormal = s.QuestionFormal, Question = s.Question, Guidance = s.Guidance, RequirementBasisID = s.RequirementBasisID,
                 RequirementText = s.RequirementText, WhyItMatters = s.WhyItMatters, ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Questions t join @Changes c on c.TgtQ = t.Playbooks_QuestionsID and c.Change = 'Changed'
    join   {[SchemaName]}.Playbooks_Questions s on s.Playbooks_QuestionsID = c.SrcQ
    -- changed answers: copied afresh (the playbook is a draft: nobody has answered it)
    delete l from {[SchemaName]}.Playbooks_RuleLines l join {[SchemaName]}.Playbooks_Rules r on r.Playbooks_RulesID = l.Playbooks_RulesID
           join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
           join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID join @Changes c on c.TgtQ = a.Playbooks_QuestionsID and c.Recopy = 1
    delete r from {[SchemaName]}.Playbooks_Rules r join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
           join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID join @Changes c on c.TgtQ = a.Playbooks_QuestionsID and c.Recopy = 1
    delete d from {[SchemaName]}.Playbooks_AnswerData d join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
           join @Changes c on c.TgtQ = a.Playbooks_QuestionsID and c.Recopy = 1
    delete a from {[SchemaName]}.Playbooks_Answers a join @Changes c on c.TgtQ = a.Playbooks_QuestionsID and c.Recopy = 1
    insert @Pairs (SrcQ, TgtQ) select SrcQ, TgtQ from @Changes where Change = 'Changed' and Recopy = 1
    update t set IsIncluded = 0, ExclusionReason = left(c.Detail, 500), ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Questions t join @Changes c on c.TgtQ = t.Playbooks_QuestionsID and c.Change = 'Removed'
    update t set LinkVersion = s.Ver from {[SchemaName]}.Playbooks_Questions t join @Src s on s.Name = t.LinkSource where t.PlaybooksID = @inPlaybookID
END

---------------------------------------------------------------------------------------------- WORKBOOKUPDATE: wording and removed, then the workbook itself
if @inCmd = 'WORKBOOKUPDATE' BEGIN
    set @CopyRules = 0   -- the rules are unchanged (checked above): new questions bring no rules of their own
    update w set SectionName = l.SectionName, QuestionNumber = l.QuestionNumber, Title = l.Title, QuestionFormal = l.QuestionFormal, Question = l.Question,
                 Guidance = l.Guidance, RequirementBasisID = l.RequirementBasisID, RequirementText = l.RequirementText, WhyItMatters = l.WhyItMatters,
                 LinkSource = l.LinkSource, LinkKey = l.LinkKey, LinkVersion = l.LinkVersion, ChangedInVersion = l.ChangedInVersion, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Questions w join @Changes c on c.TgtQ = w.Playbooks_QuestionsID and c.Change = 'Wording'
    join   {[SchemaName]}.Playbooks_Questions l on l.Playbooks_QuestionsID = c.SrcQ
    update w set IsIncluded = 0, ExclusionReason = left(c.Detail, 500), Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Questions w join @Changes c on c.TgtQ = w.Playbooks_QuestionsID and c.Change = 'Removed'
    update w set SourcePlaybooksID = l.PlaybooksID, StorePlaybooksID = l.StorePlaybooksID, VersionMajor = l.VersionMajor, VersionMinor = l.VersionMinor,
                 Description = l.Description, Summary = l.Summary, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks w join {[SchemaName]}.Playbooks l on l.PlaybooksID = @inToPlaybookID
    where  w.PlaybooksID = @inPlaybookID
END

---------------------------------------------------------------------------------------------- the copied questions' answers, items and rules
if exists (select 1 from @Pairs) BEGIN
    insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal,
           Answer, Description, Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, Created, CreatedBy)
    select @Active, @Org, @inPlaybookID, p.TgtQ, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer, a.Description, a.Score, a.RiskLevelID,
           a.RequiresComment, a.IsIncluded, a.ChangedInVersion, @Now, @inBy
    from   {[SchemaName]}.Playbooks_Answers a join @Pairs p on p.SrcQ = a.Playbooks_QuestionsID
    order  by a.AnswerOrder, a.ID
    insert into {[SchemaName]}.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID,
           IsRequired, HelpText, LinkUrl, Options, DataSetKind, IsIncluded, ChangedInVersion, Created, CreatedBy)
    select @Active, @Org, @inPlaybookID, na.Playbooks_AnswersID, d.DataKey, d.DataOrder, d.Prompt, d.Name, d.ResponseTypeID, d.IsRequired, d.HelpText, d.LinkUrl,
           d.Options, d.DataSetKind, d.IsIncluded, d.ChangedInVersion, @Now, @inBy
    from   {[SchemaName]}.Playbooks_AnswerData d
    join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = d.Playbooks_AnswersID
    join   @Pairs p on p.SrcQ = oa.Playbooks_QuestionsID
    join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = p.TgtQ and na.AnswerKey = oa.AnswerKey
    order  by d.DataOrder, d.ID
    if @CopyRules = 1 BEGIN
        insert @RuleKeys (RuleKey)
        select distinct r.RuleKey
        from   {[SchemaName]}.Playbooks_Rules r
        join   {[SchemaName]}.Playbooks_AnswerData od on od.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
        join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = od.Playbooks_AnswersID
        join   @Pairs p on p.SrcQ = oa.Playbooks_QuestionsID
        where  not exists (select 1 from {[SchemaName]}.Playbooks_Rules x where x.PlaybooksID = @inPlaybookID and x.RuleKey = r.RuleKey)
        insert into {[SchemaName]}.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name,
               Description, SourceRef, RequirementID, AllowEmpty, Aliases, ResultTypeID, MaxLength, ModeID, Expression, KeyFields, ActionID, Score,
               RiskLevelID, RiskValue, Message, IsIncluded, IsMandatory, IsPersonalData, ExclusionReason, ChangedInVersion, Created, CreatedBy)
        select @Active, @Org, @inPlaybookID, nd.Playbooks_AnswerDataID, r.RuleKey, r.RuleOrder, r.RuleKindID, r.Name, r.Description, r.SourceRef, r.RequirementID,
               r.AllowEmpty, r.Aliases, r.ResultTypeID, r.MaxLength, r.ModeID, r.Expression, r.KeyFields, r.ActionID, r.Score, r.RiskLevelID, r.RiskValue, r.Message,
               r.IsIncluded, r.IsMandatory, r.IsPersonalData, r.ExclusionReason, r.ChangedInVersion, @Now, @inBy
        from   {[SchemaName]}.Playbooks_Rules r
        join   @RuleKeys k on k.RuleKey = r.RuleKey
        join   {[SchemaName]}.Playbooks_AnswerData od on od.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
        join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = od.Playbooks_AnswersID
        join   @Pairs p on p.SrcQ = oa.Playbooks_QuestionsID
        join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = p.TgtQ and na.AnswerKey = oa.AnswerKey
        join   {[SchemaName]}.Playbooks_AnswerData nd on nd.Playbooks_AnswersID = na.Playbooks_AnswersID and nd.DataKey = od.DataKey
        order  by r.RuleOrder, r.ID
        insert into {[SchemaName]}.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1,
               Value2, ValueRef, ResultLabel, Score, RiskLevelID, RiskValue, ChangedInVersion, Created, CreatedBy)
        select @Active, @Org, @inPlaybookID, nr.Playbooks_RulesID, l.LineOrder, l.FieldRef, l.OperatorID, l.Value1, l.Value2, l.ValueRef, l.ResultLabel, l.Score,
               l.RiskLevelID, l.RiskValue, l.ChangedInVersion, @Now, @inBy
        from   {[SchemaName]}.Playbooks_RuleLines l
        join   {[SchemaName]}.Playbooks_Rules o_r on o_r.Playbooks_RulesID = l.Playbooks_RulesID
        join   @RuleKeys k on k.RuleKey = o_r.RuleKey
        join   {[SchemaName]}.Playbooks_AnswerData od on od.Playbooks_AnswerDataID = o_r.Playbooks_AnswerDataID
        join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = od.Playbooks_AnswersID
        join   @Pairs p on p.SrcQ = oa.Playbooks_QuestionsID
        join   {[SchemaName]}.Playbooks_Rules nr on nr.PlaybooksID = @inPlaybookID and nr.RuleKey = o_r.RuleKey
        order  by nr.RuleOrder, l.LineOrder, l.ID
    END
END

---------------------------------------------------------------------------------------------- the record
set @Log = case @inCmd
    when 'INCLUDE' then concat((select count(*) from @Changes), N' question(s) copied from ', (select top 1 concat(Name, N' ', Ver) from @Src),
                               N', linked to it (sections: ', (select string_agg(Name, N', ') from @Sections), N').')
    when 'SOURCEUPDATE' then concat(N'Updated from its source(s) (', (select string_agg(concat(Name, N' ', Ver), N', ') from @Src), N'): ',
                               (select count(*) from @Changes where Change = 'Changed'), N' changed, ', (select count(*) from @Changes where Change = 'Added'), N' added, ',
                               (select count(*) from @Changes where Change = 'Removed'), N' removed.')
    when 'WORKBOOKUPDATE' then concat(N'Brought up to version ', @ToVer, N' (from ', @Ver, N'): ', (select count(*) from @Changes where Change = 'Wording'), N' reworded, ',
                               (select count(*) from @Changes where Change = 'Added'), N' added, ', (select count(*) from @Changes where Change = 'Removed'),
                               N' removed. Every answer given is kept.') end
exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
COMMIT
select Change, Blocking, SourceKey, TargetKey, Number, Title, Detail, ToVersion = @ToVer from @Changes order by Seq
return 0
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
