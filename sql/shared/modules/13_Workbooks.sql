/*  13_Workbooks.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Workbook_Recount        internal: total (applicable) and answered questions
    Workbook_AddQuestions   internal: copies a playbook's questions a workbook does not have yet (snapshot + answers + RACI);
                            excluded ones go in as Not applicable and AdminOnly (only Org Admins see them)
    Workbook_Create         push a collection playbook into a new workbook (locks the playbook)
    Workbook_Sync           PREVIEW / APPLY: bring a workbook up to its playbook's latest version (or a given one):
                            Add, Update (answers kept; answered ones flagged NeedsReview), Exclude / Include, Remove
                            (kept as Not applicable); the workbook's own questions are never touched
    Workbook_Question       ADD / UPDATE / DELETE a workbook's own question (with its answers); SETAPPLICABLE
    Workbook_Answer         ANSWER (every answer type, incl. MultiChoice and Risk), CLEAR, REVIEW (reviewer sign-off)
    Workbook_Review         a review snapshot of a live workbook or one of its questions (e.g. a risk), with the next review
    Workbook_Evidence       ADD a file / report (hash, age check), VALIDATE it, add FINDINGS
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Recount (@inWorkbookID nvarchar(20))
as
--[1.0  12/11/26  Rab / Claude  internal
set nocount on
update w set TotalQuestions = x.Total, CompletedQuestions = x.Done,
             CompletionDate = case when x.Total > 0 and x.Done = x.Total and isnull(w.IsLive, 0) = 0 then isnull(w.CompletionDate, getdate()) end
from   {[SchemaName]}.Workbooks w
cross apply (select Total = count(*), Done = sum(case when q.AnsweredDate is not null then 1 else 0 end)
             from {[SchemaName]}.Workbooks_Questions q where q.WorkbooksID = w.WorkbooksID and q.IsApplicable = 1) x
where  w.WorkbooksID = @inWorkbookID
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_AddQuestions
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_AddQuestions (
        @inWorkbookID   nvarchar(20),
        @inPlaybookID   nvarchar(20),
        @inBy           varchar(60) = 'System'
)
as
--[1.0  12/11/26  Rab / Claude  internal: the playbook's questions the workbook does not have yet
set nocount on
set xact_abort on
declare @Org nvarchar(20) = (select OrganisationsID from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID), @Now datetime = getdate(),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
declare @New table (QuestionKey varchar(40) primary key)

insert into {[SchemaName]}.Workbooks_Questions (StatusID, OrganisationsID, WorkbooksID, Playbooks_QuestionsID, QuestionKey, SourceHash, SectionKey, SectionCode,
        SectionName, SortOrder, ParentQuestionKey, Reference, Code, Title, Question, QuestionPlain, Guidance, AnswerTypeID, Unit, DirectionID, PassValue,
        WarnValue, MinValue, MaxValue, Weighting, MaxScore, PassScore, AllowNA, CommentRequired, EvidenceRequired, ImpactID, RiskStatement, IsLocal,
        IsApplicable, NotApplicableReason, AdminOnly, GroupsID, ResponseStatusID, Created, CreatedBy)
output  inserted.QuestionKey into @New
select  @Active, @Org, @inWorkbookID, q.Playbooks_QuestionsID, q.QuestionKey, {[SchemaName]}.Playbook_QuestionHash(q.Playbooks_QuestionsID),
        s.SectionKey, s.Code, s.Name, q.SortOrder, pq.QuestionKey, q.Reference, q.Code, q.Title, q.Question, q.QuestionPlain, q.Guidance, q.AnswerTypeID,
        q.Unit, q.DirectionID, q.PassValue, q.WarnValue, q.MinValue, q.MaxValue, q.Weighting, q.MaxScore, q.PassScore, q.AllowNA, q.CommentRequired,
        q.EvidenceRequired, q.ImpactID, q.RiskStatement, 0,
        x.Inc, case when x.Inc = 0 then coalesce(q.ExclusionReason, s.ExclusionReason, 'Excluded from the playbook') end, 1 - x.Inc,
        g.GroupsID, case when x.Inc = 0 then {[SchemaName]}.KW('ResponseStatus', 'Not applicable') else {[SchemaName]}.KW('ResponseStatus', 'Not started') end,
        @Now, @inBy
from    {[SchemaName]}.Playbooks_Questions q
left join {[SchemaName]}.Playbooks_Sections s on s.Playbooks_SectionsID = q.Playbooks_SectionsID
left join {[SchemaName]}.Playbooks_Questions pq on pq.Playbooks_QuestionsID = q.ParentQuestionsID
outer apply (select top 1 GroupsID from {[SchemaName]}.Groups where OrganisationsID = @Org and gName = q.DefaultGroupName) g
cross apply (select Inc = cast(case when q.IsIncluded = 1 and isnull(s.IsIncluded, 1) = 1 then 1 else 0 end as bit)) x
where   q.PlaybooksID = @inPlaybookID
and     not exists (select 1 from {[SchemaName]}.Workbooks_Questions w where w.WorkbooksID = @inWorkbookID and w.QuestionKey = q.QuestionKey)
order   by q.SortOrder

-- the answers offered (included ones)
insert into {[SchemaName]}.Workbooks_Answer_Options (StatusID, OrganisationsID, Workbooks_QuestionsID, Playbooks_Answer_OptionsID, OptionKey, DimensionID, SortOrder,
        AnswerText, AnswerValue, KeywordsID, Score, RiskLevelID, RequiresComment, RequiresEvidence, IsFailCondition, TriggersAction, IsLocal, Created, CreatedBy)
select  @Active, @Org, w.Workbooks_QuestionsID, o.Playbooks_Answer_OptionsID, o.OptionKey, o.DimensionID, o.SortOrder, o.AnswerText, o.AnswerValue, o.KeywordsID,
        o.Score, o.RiskLevelID, o.RequiresComment, o.RequiresEvidence, o.IsFailCondition, o.TriggersAction, 0, @Now, @inBy
from    {[SchemaName]}.Workbooks_Questions w
join    {[SchemaName]}.Playbooks_Answer_Options o on o.Playbooks_QuestionsID = w.Playbooks_QuestionsID and o.IsIncluded = 1
where   w.WorkbooksID = @inWorkbookID and w.QuestionKey in (select QuestionKey from @New)

-- who does it: the playbook's RACI rows that name one of the organisation's groups or people
insert into {[SchemaName]}.Workbooks_RACI (StatusID, OrganisationsID, Workbooks_QuestionsID, RACIID, GroupsID, UsersID, AssignedBy, AssignedDate, Created, CreatedBy)
select  @Active, @Org, w.Workbooks_QuestionsID, r.RACIID, coalesce(r.GroupsID, g.GroupsID), r.UsersID, @inBy, @Now, @Now, @inBy
from    {[SchemaName]}.Workbooks_Questions w
join    {[SchemaName]}.Playbooks_Question_RACI r on r.Playbooks_QuestionsID = w.Playbooks_QuestionsID
outer apply (select top 1 GroupsID from {[SchemaName]}.Groups where OrganisationsID = @Org and gName = r.GroupName) g
where   w.WorkbooksID = @inWorkbookID and w.QuestionKey in (select QuestionKey from @New)
and     coalesce(r.GroupsID, g.GroupsID, r.UsersID) is not null
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Create
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Create (
        @inPlaybookID   nvarchar(20),
        @inName         varchar(200),
        @inStartDate    datetime      = null,
        @inDueDate      datetime      = null,
        @inIsLive       bit           = 0,          -- a standing workbook (e.g. a risk register): reviewed rather than completed
        @inDescription  nvarchar(max) = null,
        @inBy           varchar(60)   = 'System'
)
as
--[1.0  12/11/26  Rab / Claude
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Kind varchar(20), @State varchar(20), @Version varchar(20), @WB nvarchar(20), @Row bigint, @Sql nvarchar(max), @Now datetime = getdate()
select  @Org = OrganisationsID, @Kind = {[SchemaName]}.KWName(KindID), @State = {[SchemaName]}.KWName(StateID), @Version = Version
from    {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook %s not found.', 16, 1, @inPlaybookID); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Create', 'CREATE', @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
if @Kind <> 'Collection' BEGIN raiserror('Workbooks are made from a playbook in your collection (download it from the library first).', 16, 1); return 1; END
if @State in ('Superseded', 'Retired') BEGIN raiserror('That version of the playbook is %s; use the latest.', 16, 1, @State); return 1; END
set @inName = nullif(trim(@inName), '')
if @inName is null BEGIN raiserror('Give the workbook a name.', 16, 1); return 1; END
if exists (select 1 from {[SchemaName]}.Workbooks where OrganisationsID = @Org and WorkBookName = @inName and PlaybooksID is not null) BEGIN
    raiserror('There is already a workbook called "%s".', 16, 1, @inName); return 1;
END
if @inDueDate < @inStartDate BEGIN raiserror('The due date is before the start date.', 16, 1); return 1; END

BEGIN TRY BEGIN TRAN
    -- (the Workbooks table still has the version 1 columns until the data reset; they are filled while they exist)
    set @Sql = N'insert into {[SchemaName]}.Workbooks (StatusID, OrganisationsID, PlaybooksID, PlaybookVersion, WorkBookName, Description, StateID, StartDate, DueDate, IsLive, Created, CreatedBy'
             + case when col_length('{[SchemaName]}.Workbooks', 'PlayBooks_CollectionID') is not null then N', PlayBooks_CollectionID, pbDescription, AssignedDate' else N'' end
             + N') values (@Active, @Org, @PB, @Ver, @Name, @Desc, @State, @Start, @Due, @Live, @Now, @By'
             + case when col_length('{[SchemaName]}.Workbooks', 'PlayBooks_CollectionID') is not null then N', @PB, isnull(@Desc, N''''), @Start' else N'' end
             + N'); select @Row = scope_identity();'
    declare @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @WState nvarchar(20) = {[SchemaName]}.KW('WorkbookState', 'In progress'),
            @Start datetime = isnull(@inStartDate, @Now), @Live bit = isnull(@inIsLive, 0)
    exec sp_executesql @Sql, N'@Active nvarchar(20), @Org nvarchar(20), @PB nvarchar(20), @Ver varchar(20), @Name varchar(200), @Desc nvarchar(max), @State nvarchar(20),
                              @Start datetime, @Due datetime, @Live bit, @Now datetime, @By varchar(60), @Row bigint output',
         @Active, @Org, @inPlaybookID, @Version, @inName, @inDescription, @WState, @Start, @inDueDate, @Live, @Now, @inBy, @Row output
    select @WB = WorkbooksID from {[SchemaName]}.Workbooks where ID = @Row
    exec {[SchemaName]}.Workbook_AddQuestions @WB, @inPlaybookID, @inBy
    exec {[SchemaName]}.Workbook_Recount @WB
    -- the playbook is now in use
    update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Published'), Modified = @Now, ModifiedBy = @inBy
    where  PlaybooksID = @inPlaybookID and {[SchemaName]}.KWName(StateID) = 'Draft'
    update {[SchemaName]}.Workbooks set LastSynced = @Now where WorkbooksID = @WB
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select * from {[SchemaName]}.Workbooks where WorkbooksID = @WB
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Sync
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Sync (
        @inCmd          varchar(10),                -- PREVIEW | APPLY
        @inWorkbookID   nvarchar(20),
        @inPlaybookID   nvarchar(20) = null,        -- default: the newest released version of the workbook's playbook
        @inBy           varchar(60)  = 'System'
)
as
--[1.0  12/11/26  Rab / Claude
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Cur nvarchar(20), @T nvarchar(20) = @inPlaybookID, @TVer varchar(20), @Now datetime = getdate()
select  @Org = OrganisationsID, @Cur = PlaybooksID from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID
if @Org is null BEGIN raiserror('Workbook %s not found.', 16, 1, @inWorkbookID); return 1; END
if @inCmd not in ('PREVIEW', 'APPLY') BEGIN raiserror('Use PREVIEW or APPLY.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Sync', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

if @T is null
    select top 1 @T = p.PlaybooksID from {[SchemaName]}.Playbooks p
    join   {[SchemaName]}.Playbook_VersionChain(@Cur) v on v.PlaybooksID = p.PlaybooksID
    where  {[SchemaName]}.KWName(p.StateID) in ('Published') or p.PlaybooksID = @Cur
    order  by v.Steps desc
if not exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @T and OrganisationsID = @Org and {[SchemaName]}.KWName(KindID) = 'Collection') BEGIN
    raiserror('Sync from a playbook in the workbook''s own collection.', 16, 1); return 1;
END
select @TVer = Version from {[SchemaName]}.Playbooks where PlaybooksID = @T

-- what would change
declare @P table (Action varchar(20), QuestionKey varchar(40), Reference varchar(50), Title varchar(200), Detail varchar(400))
;with t as (
    select q.Playbooks_QuestionsID, q.QuestionKey, q.Reference, q.Title, q.ExclusionReason, h = {[SchemaName]}.Playbook_QuestionHash(q.Playbooks_QuestionsID),
           Inc = cast(case when q.IsIncluded = 1 and isnull(s.IsIncluded, 1) = 1 then 1 else 0 end as bit)
    from   {[SchemaName]}.Playbooks_Questions q left join {[SchemaName]}.Playbooks_Sections s on s.Playbooks_SectionsID = q.Playbooks_SectionsID
    where  q.PlaybooksID = @T
), w as (
    select * from {[SchemaName]}.Workbooks_Questions where WorkbooksID = @inWorkbookID and IsLocal = 0
)
insert @P
select 'Add', t.QuestionKey, t.Reference, t.Title, case when t.Inc = 0 then 'Added as Not applicable (excluded in the playbook; Org Admins only)' else 'New question' end
from   t where not exists (select 1 from w where w.QuestionKey = t.QuestionKey)
union all
select 'Update', t.QuestionKey, t.Reference, t.Title,
       case when w.AnsweredDate is not null then 'Changed in the playbook; the answer is kept and marked for review' else 'Changed in the playbook' end
from   t join w on w.QuestionKey = t.QuestionKey where w.SourceHash is distinct from t.h
union all
select 'Exclude', t.QuestionKey, t.Reference, t.Title, concat('Now excluded: ', t.ExclusionReason)
from   t join w on w.QuestionKey = t.QuestionKey where t.Inc = 0 and w.AdminOnly = 0
union all
select 'Include', t.QuestionKey, t.Reference, t.Title, 'Included again'
from   t join w on w.QuestionKey = t.QuestionKey where t.Inc = 1 and w.AdminOnly = 1
union all
select 'Remove', w.QuestionKey, w.Reference, w.Title, 'No longer in the playbook: kept as Not applicable'
from   w where not exists (select 1 from t where t.QuestionKey = w.QuestionKey) and not (w.IsApplicable = 0 and w.AdminOnly = 1 and w.NotApplicableReason like 'Removed from the playbook%')

if @inCmd = 'APPLY' BEGIN
    BEGIN TRY BEGIN TRAN
        exec {[SchemaName]}.Workbook_AddQuestions @inWorkbookID, @T, @inBy

        -- updated questions: a fresh snapshot (answers stay; answered ones are flagged for review)
        update w set Playbooks_QuestionsID = q.Playbooks_QuestionsID, SourceHash = {[SchemaName]}.Playbook_QuestionHash(q.Playbooks_QuestionsID),
               SectionKey = s.SectionKey, SectionCode = s.Code, SectionName = s.Name, SortOrder = q.SortOrder, Reference = q.Reference, Code = q.Code,
               Title = q.Title, Question = q.Question, QuestionPlain = q.QuestionPlain, Guidance = q.Guidance, AnswerTypeID = q.AnswerTypeID, Unit = q.Unit,
               DirectionID = q.DirectionID, PassValue = q.PassValue, WarnValue = q.WarnValue, MinValue = q.MinValue, MaxValue = q.MaxValue,
               Weighting = q.Weighting, MaxScore = q.MaxScore, PassScore = q.PassScore, AllowNA = q.AllowNA, CommentRequired = q.CommentRequired,
               EvidenceRequired = q.EvidenceRequired, ImpactID = q.ImpactID, RiskStatement = q.RiskStatement,
               NeedsReview = case when w.AnsweredDate is not null then 1 else w.NeedsReview end, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Workbooks_Questions w
        join   {[SchemaName]}.Playbooks_Questions q on q.PlaybooksID = @T and q.QuestionKey = w.QuestionKey
        left join {[SchemaName]}.Playbooks_Sections s on s.Playbooks_SectionsID = q.Playbooks_SectionsID
        where  w.WorkbooksID = @inWorkbookID and w.QuestionKey in (select QuestionKey from @P where Action = 'Update')

        -- their answers: changed ones updated, new ones added, dropped ones removed unless chosen
        update o set Playbooks_Answer_OptionsID = po.Playbooks_Answer_OptionsID, DimensionID = po.DimensionID, SortOrder = po.SortOrder, AnswerText = po.AnswerText,
               AnswerValue = po.AnswerValue, KeywordsID = po.KeywordsID, Score = po.Score, RiskLevelID = po.RiskLevelID, RequiresComment = po.RequiresComment,
               RequiresEvidence = po.RequiresEvidence, IsFailCondition = po.IsFailCondition, TriggersAction = po.TriggersAction, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Workbooks_Answer_Options o
        join   {[SchemaName]}.Workbooks_Questions w on w.Workbooks_QuestionsID = o.Workbooks_QuestionsID and w.WorkbooksID = @inWorkbookID
        join   {[SchemaName]}.Playbooks_Answer_Options po on po.Playbooks_QuestionsID = w.Playbooks_QuestionsID and po.OptionKey = o.OptionKey and po.IsIncluded = 1
        where  w.QuestionKey in (select QuestionKey from @P where Action = 'Update') and o.IsLocal = 0
        insert into {[SchemaName]}.Workbooks_Answer_Options (StatusID, OrganisationsID, Workbooks_QuestionsID, Playbooks_Answer_OptionsID, OptionKey, DimensionID, SortOrder,
               AnswerText, AnswerValue, KeywordsID, Score, RiskLevelID, RequiresComment, RequiresEvidence, IsFailCondition, TriggersAction, IsLocal, Created, CreatedBy)
        select w.StatusID, @Org, w.Workbooks_QuestionsID, po.Playbooks_Answer_OptionsID, po.OptionKey, po.DimensionID, po.SortOrder, po.AnswerText, po.AnswerValue,
               po.KeywordsID, po.Score, po.RiskLevelID, po.RequiresComment, po.RequiresEvidence, po.IsFailCondition, po.TriggersAction, 0, @Now, @inBy
        from   {[SchemaName]}.Workbooks_Questions w
        join   {[SchemaName]}.Playbooks_Answer_Options po on po.Playbooks_QuestionsID = w.Playbooks_QuestionsID and po.IsIncluded = 1
        where  w.WorkbooksID = @inWorkbookID and w.QuestionKey in (select QuestionKey from @P where Action = 'Update')
        and    not exists (select 1 from {[SchemaName]}.Workbooks_Answer_Options o where o.Workbooks_QuestionsID = w.Workbooks_QuestionsID and o.OptionKey = po.OptionKey)
        delete o from {[SchemaName]}.Workbooks_Answer_Options o
        join   {[SchemaName]}.Workbooks_Questions w on w.Workbooks_QuestionsID = o.Workbooks_QuestionsID and w.WorkbooksID = @inWorkbookID
        where  w.QuestionKey in (select QuestionKey from @P where Action = 'Update') and o.IsLocal = 0
        and    not exists (select 1 from {[SchemaName]}.Playbooks_Answer_Options po where po.Playbooks_QuestionsID = w.Playbooks_QuestionsID and po.OptionKey = o.OptionKey and po.IsIncluded = 1)
        and    o.Workbooks_Answer_OptionsID is distinct from w.Workbooks_Answer_OptionsID
        and    not exists (select 1 from {[SchemaName]}.Workbooks_Response_Values v where v.Workbooks_Answer_OptionsID = o.Workbooks_Answer_OptionsID)

        -- excluded / included again / removed
        update w set IsApplicable = 0, AdminOnly = 1, NotApplicableReason = coalesce(q.ExclusionReason, s.ExclusionReason, 'Excluded from the playbook'),
               ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', 'Not applicable'), Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Workbooks_Questions w
        join   {[SchemaName]}.Playbooks_Questions q on q.PlaybooksID = @T and q.QuestionKey = w.QuestionKey
        left join {[SchemaName]}.Playbooks_Sections s on s.Playbooks_SectionsID = q.Playbooks_SectionsID
        where  w.WorkbooksID = @inWorkbookID and w.QuestionKey in (select QuestionKey from @P where Action = 'Exclude')
        update {[SchemaName]}.Workbooks_Questions set IsApplicable = 1, AdminOnly = 0, NotApplicableReason = null,
               ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', case when AnsweredDate is null then 'Not started' else 'Answered' end), Modified = @Now, ModifiedBy = @inBy
        where  WorkbooksID = @inWorkbookID and QuestionKey in (select QuestionKey from @P where Action = 'Include')
        update {[SchemaName]}.Workbooks_Questions set IsApplicable = 0, AdminOnly = 1, NotApplicableReason = concat('Removed from the playbook (version ', @TVer, ')'),
               ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', 'Not applicable'), Modified = @Now, ModifiedBy = @inBy
        where  WorkbooksID = @inWorkbookID and IsLocal = 0 and QuestionKey in (select QuestionKey from @P where Action = 'Remove')

        update {[SchemaName]}.Workbooks set PlaybooksID = @T, PlaybookVersion = @TVer, LastSynced = @Now, Modified = @Now, ModifiedBy = @inBy where WorkbooksID = @inWorkbookID
        update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Published'), Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @T and {[SchemaName]}.KWName(StateID) = 'Draft'
        exec {[SchemaName]}.Workbook_Recount @inWorkbookID
    COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
END

select Action, QuestionKey, Reference, Title, Detail, Applied = cast(case when @inCmd = 'APPLY' then 1 else 0 end as bit), ToVersion = @TVer
from   @P order by case Action when 'Add' then 1 when 'Update' then 2 when 'Exclude' then 3 when 'Include' then 4 else 5 end, Reference
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Question
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Question (
        @inCmd          varchar(20),                -- ADD | UPDATE | DELETE | SETAPPLICABLE
        @inWorkbookID   nvarchar(20)  = null,       -- ADD
        @inQuestionID   nvarchar(20)  = null,       -- UPDATE / DELETE / SETAPPLICABLE (Workbooks_QuestionsID)
        @inJson         nvarchar(max) = null,       -- ADD / UPDATE: Question, Title, Reference, Code, SectionName, SectionCode, QuestionPlain, Guidance,
                                                    --   AnswerType, Unit, Direction, PassValue, WarnValue, MinValue, MaxValue, Weighting, MaxScore,
                                                    --   AllowNA, CommentRequired, EvidenceRequired, Impact, RiskStatement, Group, SortOrder,
                                                    --   Options: [{AnswerText, Score, RiskLevel, Dimension, AnswerValue, RequiresComment}]
        @inApplicable   bit           = null,       -- SETAPPLICABLE
        @inReason       varchar(1000) = null,       -- SETAPPLICABLE 0: why
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : a workbook's own questions (e.g. a new risk in a live risk register), and whether a question applies
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @WB nvarchar(20) = @inWorkbookID, @Q nvarchar(20) = @inQuestionID, @Local bit, @Answered bit, @Row bigint, @Now datetime = getdate(),
        @J nvarchar(max) = isnull(nullif(trim(@inJson), ''), N'{}'), @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
if @inCmd not in ('ADD', 'UPDATE', 'DELETE', 'SETAPPLICABLE') BEGIN raiserror('Use ADD, UPDATE, DELETE or SETAPPLICABLE.', 16, 1); return 1; END
if isjson(@J) = 0 BEGIN raiserror('@inJson is not valid JSON.', 16, 1); return 1; END
if @inCmd <> 'ADD'
    select @WB = WorkbooksID, @Local = IsLocal, @Answered = case when AnsweredDate is null then 0 else 1 end
    from   {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID
select @Org = OrganisationsID from {[SchemaName]}.Workbooks where WorkbooksID = @WB
if @Org is null BEGIN raiserror('Workbook or question not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Question', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
if @inCmd in ('UPDATE', 'DELETE') and @Local = 0 BEGIN raiserror('Only the workbook''s own questions can be changed here; others come from the playbook.', 16, 1); return 1; END
if @inCmd = 'DELETE' and @Answered = 1 BEGIN raiserror('This question has been answered: clear the answer, or mark it not applicable.', 16, 1); return 1; END

-- keyword names
declare @AType nvarchar(20) = {[SchemaName]}.KW('AnswerType', json_value(@J, '$.AnswerType')), @Dir nvarchar(20) = {[SchemaName]}.KW('Direction', json_value(@J, '$.Direction')),
        @Imp nvarchar(20) = {[SchemaName]}.KW('Impact', json_value(@J, '$.Impact')),
        @Grp nvarchar(20) = (select top 1 GroupsID from {[SchemaName]}.Groups where OrganisationsID = @Org and gName = json_value(@J, '$.Group'))
if json_value(@J, '$.AnswerType') is not null and @AType is null BEGIN raiserror('Unknown answer type.', 16, 1); return 1; END

BEGIN TRY BEGIN TRAN
if @inCmd = 'ADD' BEGIN
    if (select [value] from openjson(@J) where [key] = 'Question') is null throw 50000, N'A question needs its Question text.', 1
    insert into {[SchemaName]}.Workbooks_Questions (StatusID, OrganisationsID, WorkbooksID, QuestionKey, Question, AnswerTypeID, SortOrder, IsLocal,
                                                    ResponseStatusID, Created, CreatedBy)
    values (@Active, @Org, @WB, replace(cast(newid() as varchar(36)), '-', ''), (select [value] from openjson(@J) where [key] = 'Question'),
            coalesce(@AType, {[SchemaName]}.KW('AnswerType', 'Choice')),
            isnull(try_cast(json_value(@J, '$.SortOrder') as int), (select isnull(max(SortOrder), 0) + 10 from {[SchemaName]}.Workbooks_Questions where WorkbooksID = @WB)),
            1, {[SchemaName]}.KW('ResponseStatus', 'Not started'), @Now, @inBy)
    set @Row = scope_identity()
    select @Q = Workbooks_QuestionsID from {[SchemaName]}.Workbooks_Questions where ID = @Row
END
if @inCmd in ('ADD', 'UPDATE') BEGIN
    update {[SchemaName]}.Workbooks_Questions set
        Question        = coalesce((select [value] from openjson(@J) where [key] = 'Question'), Question),
        Title           = case when json_path_exists(@J, '$.Title') = 1 then json_value(@J, '$.Title') else Title end,
        Reference       = case when json_path_exists(@J, '$.Reference') = 1 then json_value(@J, '$.Reference') else Reference end,
        Code            = case when json_path_exists(@J, '$.Code') = 1 then json_value(@J, '$.Code') else Code end,
        SectionName     = case when json_path_exists(@J, '$.SectionName') = 1 then json_value(@J, '$.SectionName') else SectionName end,
        SectionCode     = case when json_path_exists(@J, '$.SectionCode') = 1 then json_value(@J, '$.SectionCode') else SectionCode end,
        QuestionPlain   = case when json_path_exists(@J, '$.QuestionPlain') = 1 then (select [value] from openjson(@J) where [key] = 'QuestionPlain') else QuestionPlain end,
        Guidance        = case when json_path_exists(@J, '$.Guidance') = 1 then (select [value] from openjson(@J) where [key] = 'Guidance') else Guidance end,
        AnswerTypeID    = coalesce(@AType, AnswerTypeID),
        Unit            = case when json_path_exists(@J, '$.Unit') = 1 then json_value(@J, '$.Unit') else Unit end,
        DirectionID     = case when json_path_exists(@J, '$.Direction') = 1 then @Dir else DirectionID end,
        PassValue       = case when json_path_exists(@J, '$.PassValue') = 1 then try_cast(json_value(@J, '$.PassValue') as decimal(18,2)) else PassValue end,
        WarnValue       = case when json_path_exists(@J, '$.WarnValue') = 1 then try_cast(json_value(@J, '$.WarnValue') as decimal(18,2)) else WarnValue end,
        MinValue        = case when json_path_exists(@J, '$.MinValue') = 1 then try_cast(json_value(@J, '$.MinValue') as decimal(18,2)) else MinValue end,
        MaxValue        = case when json_path_exists(@J, '$.MaxValue') = 1 then try_cast(json_value(@J, '$.MaxValue') as decimal(18,2)) else MaxValue end,
        Weighting       = coalesce(try_cast(json_value(@J, '$.Weighting') as decimal(8,2)), Weighting),
        MaxScore        = coalesce(try_cast(json_value(@J, '$.MaxScore') as decimal(8,2)), MaxScore),
        AllowNA         = coalesce(try_cast(json_value(@J, '$.AllowNA') as bit), AllowNA),
        CommentRequired = coalesce(try_cast(json_value(@J, '$.CommentRequired') as bit), CommentRequired),
        EvidenceRequired = coalesce(try_cast(json_value(@J, '$.EvidenceRequired') as bit), EvidenceRequired),
        ImpactID        = case when json_path_exists(@J, '$.Impact') = 1 then @Imp else ImpactID end,
        RiskStatement   = case when json_path_exists(@J, '$.RiskStatement') = 1 then json_value(@J, '$.RiskStatement') else RiskStatement end,
        GroupsID        = case when json_path_exists(@J, '$.Group') = 1 then @Grp else GroupsID end,
        SortOrder       = coalesce(try_cast(json_value(@J, '$.SortOrder') as int), SortOrder),
        Modified = @Now, ModifiedBy = @inBy
    where Workbooks_QuestionsID = @Q

    -- its answers: given in Options (replacing any not yet chosen), or the standard ones for a Risk question
    if json_path_exists(@J, '$.Options') = 1 BEGIN
        delete o from {[SchemaName]}.Workbooks_Answer_Options o
        where  o.Workbooks_QuestionsID = @Q
        and    o.Workbooks_Answer_OptionsID is distinct from (select Workbooks_Answer_OptionsID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @Q)
        and    not exists (select 1 from {[SchemaName]}.Workbooks_Response_Values v where v.Workbooks_Answer_OptionsID = o.Workbooks_Answer_OptionsID)
        insert into {[SchemaName]}.Workbooks_Answer_Options (StatusID, OrganisationsID, Workbooks_QuestionsID, OptionKey, DimensionID, SortOrder, AnswerText, AnswerValue,
                                                            Score, RiskLevelID, RequiresComment, IsLocal, Created, CreatedBy)
        select @Active, @Org, @Q, replace(cast(newid() as varchar(36)), '-', ''), {[SchemaName]}.KW('AnswerDimension', o.Dimension),
               isnull(o.SortOrder, cast(a.[key] as int) + 1), o.AnswerText, o.AnswerValue, o.Score, {[SchemaName]}.KW('RiskLevel', o.RiskLevel),
               isnull(o.RequiresComment, 0), 1, @Now, @inBy
        from   openjson(@J, '$.Options') a
        cross apply openjson(a.[value]) with (AnswerText nvarchar(500), AnswerValue varchar(100), Score decimal(8,2), RiskLevel varchar(50), Dimension varchar(50),
                                              RequiresComment bit, SortOrder int) o
        where  o.AnswerText is not null
    END
    ELSE IF {[SchemaName]}.KWName((select AnswerTypeID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @Q)) = 'Risk'
         and not exists (select 1 from {[SchemaName]}.Workbooks_Answer_Options where Workbooks_QuestionsID = @Q)
        insert into {[SchemaName]}.Workbooks_Answer_Options (StatusID, OrganisationsID, Workbooks_QuestionsID, OptionKey, DimensionID, SortOrder, AnswerText, AnswerValue,
                                                            Score, RiskLevelID, IsLocal, Created, CreatedBy)
        select @Active, @Org, @Q, x.K, {[SchemaName]}.KW('AnswerDimension', x.Dim), x.Ord, x.Txt, x.Val, x.Score, {[SchemaName]}.KW('RiskLevel', x.Lvl), 1, @Now, @inBy
        from (values ('RL', null, 1, 'Low', 'Low', 100, 'Low'), ('RM', null, 2, 'Medium', 'Medium', 60, 'Medium'), ('RH', null, 3, 'High', 'High', 30, 'High'),
                     ('RC', null, 4, 'Critical', 'Critical', 0, 'Critical'),
                     ('L1', 'Likelihood', 1, '1 - Rare', '1', null, null), ('L2', 'Likelihood', 2, '2 - Unlikely', '2', null, null), ('L3', 'Likelihood', 3, '3 - Possible', '3', null, null),
                     ('L4', 'Likelihood', 4, '4 - Likely', '4', null, null), ('L5', 'Likelihood', 5, '5 - Almost certain', '5', null, null),
                     ('I1', 'Impact', 1, '1 - Negligible', '1', null, null), ('I2', 'Impact', 2, '2 - Minor', '2', null, null), ('I3', 'Impact', 3, '3 - Moderate', '3', null, null),
                     ('I4', 'Impact', 4, '4 - Major', '4', null, null), ('I5', 'Impact', 5, '5 - Severe', '5', null, null)) x (K, Dim, Ord, Txt, Val, Score, Lvl)
END
if @inCmd = 'DELETE' BEGIN
    delete {[SchemaName]}.Workbooks_Response_Values where Workbooks_QuestionsID = @Q
    delete {[SchemaName]}.Workbooks_Answer_Options  where Workbooks_QuestionsID = @Q
    delete {[SchemaName]}.Workbooks_RACI            where Workbooks_QuestionsID = @Q
    delete {[SchemaName]}.Workbooks_Questions       where Workbooks_QuestionsID = @Q
END
if @inCmd = 'SETAPPLICABLE' BEGIN
    if @inApplicable is null throw 50000, N'Say whether the question applies (@inApplicable 1 or 0).', 1
    if @inApplicable = 0 and nullif(trim(@inReason), '') is null throw 50000, N'Say why the question does not apply.', 1
    update {[SchemaName]}.Workbooks_Questions
    set    IsApplicable = @inApplicable, NotApplicableReason = case when @inApplicable = 0 then trim(@inReason) end,
           AdminOnly = case when @inApplicable = 1 then 0 else AdminOnly end,
           ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', case when @inApplicable = 0 then 'Not applicable' when AnsweredDate is null then 'Not started' else 'Answered' end),
           Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_QuestionsID = @Q
END
exec {[SchemaName]}.Workbook_Recount @WB
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select * from {[SchemaName]}.Workbooks_Questions_View where Workbooks_QuestionsID = @Q
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Answer
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Answer (
        @inCmd          varchar(10),                -- ANSWER | CLEAR | REVIEW
        @inQuestionID   nvarchar(20),               -- Workbooks_QuestionsID
        @inOptionID     nvarchar(20)  = null,       -- the answer chosen (Workbooks_Answer_OptionsID), or
        @inAnswerText   nvarchar(500) = null,       --   its text
        @inText         nvarchar(max) = null,       -- Text
        @inNumber       decimal(18,4) = null,       -- Number
        @inDate         datetime      = null,       -- Date
        @inComment      nvarchar(4000) = null,
        @inValuesJson   nvarchar(max) = null,       -- MultiChoice {"Options":["text or ID", ...]}; Risk {"InherentLikelihood":4,"InherentImpact":4,
                                                    --   "ResidualLikelihood":2,"ResidualImpact":4,"Owner":"...","Treatment":"Reduce","NextReview":"2027-02-01"};
                                                    --   any ResponseField by name (e.g. {"SourceColumn":"Inv No"})
        @inAccept       bit           = null,       -- REVIEW: 1 accepted, 0 sent back
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : answer a workbook question; the answer's text and score are kept as they were when answered
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @WB nvarchar(20), @Org nvarchar(20), @Type varchar(50), @Applicable bit, @AdminOnly bit, @CommentReq bit, @MaxScore decimal(8,2),
        @Dir varchar(20), @Pass decimal(18,2), @Warn decimal(18,2), @Opt nvarchar(20), @Txt nvarchar(500), @Score decimal(8,2), @Result nvarchar(20),
        @OptComment bit, @Now datetime = getdate(), @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @V nvarchar(max) = isnull(nullif(trim(@inValuesJson), ''), N'{}')
select  @WB = q.WorkbooksID, @Org = q.OrganisationsID, @Type = {[SchemaName]}.KWName(q.AnswerTypeID), @Applicable = q.IsApplicable, @AdminOnly = q.AdminOnly,
        @CommentReq = q.CommentRequired, @MaxScore = q.MaxScore, @Dir = {[SchemaName]}.KWName(q.DirectionID), @Pass = q.PassValue, @Warn = q.WarnValue
from    {[SchemaName]}.Workbooks_Questions q where q.Workbooks_QuestionsID = @inQuestionID
if @WB is null BEGIN raiserror('Question %s not found.', 16, 1, @inQuestionID); return 1; END
if @inCmd not in ('ANSWER', 'CLEAR', 'REVIEW') BEGIN raiserror('Use ANSWER, CLEAR or REVIEW.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Answer', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 BEGIN
    set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
    if @AdminOnly = 1 and cast(SESSION_CONTEXT(N'{[SchemaName]}.Role') as varchar(50)) not in ('OrgAdmin', 'PortalAdmin')
       and isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.Level') as varchar(10)), '') <> 'Full' BEGIN
        raiserror('Only an Org Admin can work on this question.', 16, 1); return 1;
    END
END
if isjson(@V) = 0 BEGIN raiserror('@inValuesJson is not valid JSON.', 16, 1); return 1; END
if @inCmd = 'ANSWER' and @Applicable = 0 BEGIN raiserror('This question is marked not applicable; make it applicable first.', 16, 1); return 1; END

BEGIN TRY BEGIN TRAN
if @inCmd = 'CLEAR' BEGIN
    delete {[SchemaName]}.Workbooks_Response_Values where Workbooks_QuestionsID = @inQuestionID
    update {[SchemaName]}.Workbooks_Questions set Workbooks_Answer_OptionsID = null, AnswerText = null, Score = null, ResultID = null, TextValue = null,
           NumberValue = null, DateValue = null, Comment = null, AnsweredBy = null, AnsweredDate = null, ReviewedBy = null, ReviewedDate = null,
           ReviewerComment = null, NeedsReview = 0, ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', case when IsApplicable = 1 then 'Not started' else 'Not applicable' end),
           Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_QuestionsID = @inQuestionID
END

if @inCmd = 'REVIEW' BEGIN
    if @inAccept is null throw 50000, N'Say whether the answer is accepted (@inAccept 1) or sent back (0).', 1
    if not exists (select 1 from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID and AnsweredDate is not null)
        throw 50000, N'There is no answer to review yet.', 1
    update {[SchemaName]}.Workbooks_Questions set ReviewedBy = @inBy, ReviewedDate = @Now, ReviewerComment = nullif(trim(@inComment), ''),
           ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', case when @inAccept = 1 then 'Accepted' else 'In review' end), Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_QuestionsID = @inQuestionID
END

if @inCmd = 'ANSWER' BEGIN
    -- the option chosen (by ID or text), among the main answers (no dimension)
    select top 1 @Opt = Workbooks_Answer_OptionsID, @Txt = AnswerText, @Score = Score, @OptComment = RequiresComment
    from   {[SchemaName]}.Workbooks_Answer_Options
    where  Workbooks_QuestionsID = @inQuestionID and DimensionID is null
    and    (Workbooks_Answer_OptionsID = @inOptionID or (@inOptionID is null and (AnswerText = @inAnswerText or AnswerValue = @inAnswerText)))
    if (@inOptionID is not null or @inAnswerText is not null) and @Opt is null and @Type not in ('Text')
        throw 50000, N'That is not one of this question''s answers.', 1

    delete {[SchemaName]}.Workbooks_Response_Values where Workbooks_QuestionsID = @inQuestionID

    if @Type = 'Number' BEGIN
        if @inNumber is null throw 50000, N'Give the number.', 1
        set @Result = {[SchemaName]}.KW('ResultType',
                      case when @Pass is null then 'Pass'
                           when @Dir = 'Lower'  then case when @inNumber <= @Pass then 'Pass' when @inNumber <= isnull(@Warn, @Pass) then 'Warn' else 'Fail' end
                           else                      case when @inNumber >= @Pass then 'Pass' when @inNumber >= isnull(@Warn, @Pass) then 'Warn' else 'Fail' end end)
        select top 1 @Opt = Workbooks_Answer_OptionsID, @Txt = AnswerText, @Score = Score, @OptComment = RequiresComment
        from   {[SchemaName]}.Workbooks_Answer_Options
        where  Workbooks_QuestionsID = @inQuestionID and DimensionID is null and AnswerValue = {[SchemaName]}.KWName(@Result)
        if @Opt is null select @Score = case {[SchemaName]}.KWName(@Result) when 'Pass' then @MaxScore when 'Warn' then @MaxScore / 2 else 0 end,
                               @Txt = case {[SchemaName]}.KWName(@Result) when 'Pass' then 'Meets the target' when 'Warn' then 'Close to the target' else 'Outside the target' end
    END

    if @Type = 'MultiChoice' BEGIN
        insert into {[SchemaName]}.Workbooks_Response_Values (StatusID, OrganisationsID, Workbooks_QuestionsID, Workbooks_Answer_OptionsID, SortOrder, Created, CreatedBy)
        select @Active, @Org, @inQuestionID, o.Workbooks_Answer_OptionsID, o.SortOrder, @Now, @inBy
        from   openjson(@V, '$.Options') j
        join   {[SchemaName]}.Workbooks_Answer_Options o on o.Workbooks_QuestionsID = @inQuestionID and o.DimensionID is null
               and (o.Workbooks_Answer_OptionsID = j.[value] collate database_default or o.AnswerText = j.[value] collate database_default)
        if @@rowcount = 0 throw 50000, N'Choose at least one answer.', 1
        select @Score = avg(o.Score), @Txt = left(string_agg(o.AnswerText, '; ') within group (order by o.SortOrder), 500), @OptComment = max(cast(o.RequiresComment as int))
        from   {[SchemaName]}.Workbooks_Response_Values v join {[SchemaName]}.Workbooks_Answer_Options o on o.Workbooks_Answer_OptionsID = v.Workbooks_Answer_OptionsID
        where  v.Workbooks_QuestionsID = @inQuestionID
        set @Opt = null
    END

    if @Type = 'Risk' BEGIN
        -- likelihood and impact 1 - 5 (a number, or an answer such as "4 - Likely"); the rating is from the residual score, or the inherent one
        declare @IL int = try_cast(left(json_value(@V, '$.InherentLikelihood'), 1) as int), @II int = try_cast(left(json_value(@V, '$.InherentImpact'), 1) as int),
                @RL int = try_cast(left(json_value(@V, '$.ResidualLikelihood'), 1) as int), @RI int = try_cast(left(json_value(@V, '$.ResidualImpact'), 1) as int)
        if @IL is null or @II is null throw 50000, N'Give the likelihood and impact (1 to 5) before controls.', 1
        if @IL not between 1 and 5 or @II not between 1 and 5 or @RL not between 1 and 5 or @RI not between 1 and 5 throw 50000, N'Likelihood and impact are from 1 to 5.', 1
        declare @RScore int = coalesce(@RL * @RI, @IL * @II), @Level varchar(10)
        set @Level = {[SchemaName]}.Risk_Level(@RScore)
        select top 1 @Opt = Workbooks_Answer_OptionsID, @Txt = AnswerText, @Score = Score, @OptComment = RequiresComment
        from   {[SchemaName]}.Workbooks_Answer_Options
        where  Workbooks_QuestionsID = @inQuestionID and DimensionID is null and RiskLevelID = {[SchemaName]}.KW('RiskLevel', @Level)
        if @Opt is null select @Txt = @Level, @Score = case @Level when 'Low' then 100 when 'Medium' then 60 when 'High' then 30 else 0 end
        set @inNumber = @RScore
    END

    if @Type in ('Text') and nullif(trim(@inText), '') is null and @Opt is null throw 50000, N'Give the answer.', 1
    if @Type in ('Date') and @inDate is null and @Opt is null throw 50000, N'Give the date.', 1
    if @Type not in ('Number', 'MultiChoice', 'Risk', 'Text', 'Date') and @Opt is null throw 50000, N'Choose an answer.', 1
    if @Opt is null and @Score is null set @Score = @MaxScore           -- text / date answers count in full
    if (@CommentReq = 1 or @OptComment = 1) and nullif(trim(@inComment), '') is null throw 50000, N'This answer needs a comment.', 1

    -- the other values given by name (ResponseField keywords)
    insert into {[SchemaName]}.Workbooks_Response_Values (StatusID, OrganisationsID, Workbooks_QuestionsID, FieldID, TextValue, NumberValue, DateValue, SortOrder, Created, CreatedBy)
    select @Active, @Org, @inQuestionID, k.KeywordsID,
           case when j.[type] = 2 or try_cast(j.[value] as date) is not null and k.kName like '%Review%' then null else j.[value] end,
           case when j.[type] = 2 then try_cast(j.[value] as decimal(18,4)) when k.kName like '%Likelihood' or k.kName like '%Impact' then try_cast(left(j.[value], 1) as decimal(18,4)) end,
           case when k.kName like '%Review%' or k.kName like '%Date%' then try_cast(j.[value] as datetime) end,
           k.kOrder, @Now, @inBy
    from   openjson(@V) j
    join   {[SchemaName]}.Keywords k on k.OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'ResponseField'
           and k.kName = j.[key] collate database_default
    where  j.[type] in (1, 2)

    update {[SchemaName]}.Workbooks_Questions set Workbooks_Answer_OptionsID = @Opt, AnswerText = coalesce(@Txt, left(@inText, 500)), Score = @Score, ResultID = @Result,
           TextValue = nullif(trim(@inText), ''), NumberValue = @inNumber, DateValue = @inDate, Comment = nullif(trim(@inComment), ''),
           ResponseStatusID = {[SchemaName]}.KW('ResponseStatus', 'Answered'), AnsweredBy = @inBy, AnsweredDate = @Now, ReviewedBy = null, ReviewedDate = null,
           ReviewerComment = null, NeedsReview = 0, Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_QuestionsID = @inQuestionID
END
exec {[SchemaName]}.Workbook_Recount @WB
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select * from {[SchemaName]}.Workbooks_Questions_View where Workbooks_QuestionsID = @inQuestionID
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Review
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Review (
        @inWorkbookID   nvarchar(20),
        @inQuestionID   nvarchar(20)   = null,      -- a question (e.g. one risk), or the whole workbook
        @inNote         nvarchar(2000) = null,
        @inNextReview   date           = null,
        @inReviewDate   datetime       = null,      -- outside the portal only (loading history)
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : record a review: a snapshot of the score, rating, status and values, and when it is next reviewed
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20) = (select OrganisationsID from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID), @Row bigint, @Now datetime = getdate()
if @Org is null BEGIN raiserror('Workbook %s not found.', 16, 1, @inWorkbookID); return 1; END
if @inQuestionID is not null and not exists (select 1 from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID and WorkbooksID = @inWorkbookID) BEGIN
    raiserror('That question is not in this workbook.', 16, 1); return 1;
END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Review', 'REVIEW', @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
declare @When datetime = case when {[SchemaName]}.Session_IsPortal() = 1 then @Now else isnull(@inReviewDate, @Now) end
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
if @inNextReview < cast(@When as date) BEGIN raiserror('The next review must be after this one.', 16, 1); return 1; END

BEGIN TRY BEGIN TRAN
    insert into {[SchemaName]}.Workbooks_Reviews (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, ReviewDate, ReviewedBy, Score, Rating, StateID,
                                                  ValuesJson, ReviewNote, NextReview, Created, CreatedBy)
    select {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Org, @inWorkbookID, @inQuestionID, @When, @inBy,
           case when @inQuestionID is null then (select sum(Score * Weighting) / nullif(sum(MaxScore * Weighting), 0) * 100 from {[SchemaName]}.Workbooks_Questions
                                                 where WorkbooksID = @inWorkbookID and IsApplicable = 1 and AnsweredDate is not null)
                else (select case when {[SchemaName]}.KWName(AnswerTypeID) = 'Risk' then NumberValue else Score end from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID) end,
           case when @inQuestionID is not null then (select coalesce(RiskLevel, AnswerText) from {[SchemaName]}.Workbooks_Questions_View where Workbooks_QuestionsID = @inQuestionID) end,
           case when @inQuestionID is not null then (select ResponseStatusID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID) end,
           case when @inQuestionID is not null then (select ValuesJson from {[SchemaName]}.Workbooks_Questions_View where Workbooks_QuestionsID = @inQuestionID)
                else (select Total = TotalQuestions, Answered = CompletedQuestions from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID for json path, without_array_wrapper) end,
           nullif(trim(@inNote), ''), @inNextReview, @Now, @inBy
    set @Row = scope_identity()
    if @inNextReview is not null BEGIN
        if @inQuestionID is null        -- the whole workbook: its due date is the next review
            update {[SchemaName]}.Workbooks set DueDate = @inNextReview, Modified = @Now, ModifiedBy = @inBy where WorkbooksID = @inWorkbookID
        if @inQuestionID is not null BEGIN
            delete v from {[SchemaName]}.Workbooks_Response_Values v where v.Workbooks_QuestionsID = @inQuestionID and v.FieldID = {[SchemaName]}.KW('ResponseField', 'NextReview')
            insert into {[SchemaName]}.Workbooks_Response_Values (StatusID, OrganisationsID, Workbooks_QuestionsID, FieldID, DateValue, SortOrder, Created, CreatedBy)
            values ({[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Org, @inQuestionID, {[SchemaName]}.KW('ResponseField', 'NextReview'),
                    @inNextReview, 7, @Now, @inBy)
        END
    END
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select * from {[SchemaName]}.Workbooks_Reviews where ID = @Row
return 0
GO

---------------------------------------------------------------------------------------------- Workbook_Evidence
CREATE OR ALTER PROCEDURE {[SchemaName]}.Workbook_Evidence (
        @inCmd              varchar(10),                -- ADD | VALIDATE | FINDINGS
        @inWorkbookID       nvarchar(20)   = null,      -- ADD (or give the question)
        @inQuestionID       nvarchar(20)   = null,      -- ADD
        @inReportID         nvarchar(20)   = null,      -- ADD: the report definition it meets
        @inEvidenceID       nvarchar(20)   = null,      -- VALIDATE / FINDINGS
        @inFileName         varchar(255)   = null,
        @inStorageURI       varchar(1000)  = null,
        @inMimeType         varchar(100)   = null,
        @inFileSizeBytes    bigint         = null,
        @inFileHash         varchar(64)    = null,
        @inGeneratedDate    datetime       = null,
        @inStatus           varchar(20)    = null,      -- VALIDATE: Valid | Rejected
        @inComments         nvarchar(2000) = null,
        @inJson             nvarchar(max)  = null,      -- FINDINGS: [{RuleCode, Category, ItemCount, Severity, Detail}], plus RowsProcessed / Summary / OverallRisk
        @inBy               varchar(60)    = 'System'
)
as
--[Purpose : evidence and data uploads against a workbook question, and their validation
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @EV nvarchar(20) = @inEvidenceID, @Row bigint, @MaxAge int, @Now datetime = getdate(),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
if @inCmd not in ('ADD', 'VALIDATE', 'FINDINGS') BEGIN raiserror('Use ADD, VALIDATE or FINDINGS.', 16, 1); return 1; END
if @inCmd = 'ADD' BEGIN
    if @inQuestionID is not null select @inWorkbookID = WorkbooksID from {[SchemaName]}.Workbooks_Questions where Workbooks_QuestionsID = @inQuestionID
    select @Org = OrganisationsID from {[SchemaName]}.Workbooks where WorkbooksID = @inWorkbookID
END
ELSE select @Org = OrganisationsID from {[SchemaName]}.Workbooks_Evidence where Workbooks_EvidenceID = @inEvidenceID
if @Org is null BEGIN raiserror('Workbook or evidence not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Workbook_Evidence', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

BEGIN TRY BEGIN TRAN
if @inCmd = 'ADD' BEGIN
    if nullif(trim(@inFileName), '') is null throw 50000, N'Give the file name.', 1
    select @MaxAge = MaxAgeDays from {[SchemaName]}.Reports where ReportsID = @inReportID
    insert into {[SchemaName]}.Workbooks_Evidence (StatusID, OrganisationsID, WorkbooksID, Workbooks_QuestionsID, ReportsID, FileName, StorageURI, MimeType,
           FileSizeBytes, FileHash, ReportGeneratedDate, UploadedBy, UploadedDate, IsWithinAgeLimit, ValidationStatusID, Created, CreatedBy)
    values (@Active, @Org, @inWorkbookID, @inQuestionID, @inReportID, trim(@inFileName), @inStorageURI, @inMimeType, @inFileSizeBytes, @inFileHash,
            @inGeneratedDate, @inBy, @Now,
            case when @MaxAge is null then null when @inGeneratedDate is null then 0 when datediff(day, @inGeneratedDate, @Now) <= @MaxAge then 1 else 0 end,
            {[SchemaName]}.KW('ValidationStatus', 'Pending'), @Now, @inBy)
    set @Row = scope_identity()
    select @EV = Workbooks_EvidenceID from {[SchemaName]}.Workbooks_Evidence where ID = @Row
END
if @inCmd = 'VALIDATE' BEGIN
    if @inStatus not in ('Valid', 'Rejected') throw 50000, N'Say whether the evidence is Valid or Rejected.', 1
    if @inStatus = 'Rejected' and nullif(trim(@inComments), '') is null throw 50000, N'Say why the evidence is rejected.', 1
    update {[SchemaName]}.Workbooks_Evidence set ValidationStatusID = {[SchemaName]}.KW('ValidationStatus', @inStatus), ValidatedBy = @inBy, ValidatedDate = @Now,
           ValidationComments = nullif(trim(@inComments), ''), Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_EvidenceID = @inEvidenceID
END
if @inCmd = 'FINDINGS' BEGIN
    if isjson(@inJson) = 0 throw 50000, N'@inJson is not valid JSON.', 1
    delete {[SchemaName]}.Workbooks_Evidence_Findings where Workbooks_EvidenceID = @inEvidenceID
    insert into {[SchemaName]}.Workbooks_Evidence_Findings (StatusID, OrganisationsID, Workbooks_EvidenceID, SortOrder, RuleCode, Category, ItemCount, Severity, Detail, Created, CreatedBy)
    select @Active, @Org, @inEvidenceID, row_number() over (order by (select null)), f.RuleCode, f.Category, f.ItemCount, f.Severity, f.Detail, @Now, @inBy
    from   openjson(@inJson, '$.Findings') with (RuleCode varchar(20), Category varchar(200), ItemCount int, Severity varchar(20), Detail nvarchar(max)) f
    update {[SchemaName]}.Workbooks_Evidence set RowsProcessed = coalesce(try_cast(json_value(@inJson, '$.RowsProcessed') as int), RowsProcessed),
           Summary = coalesce(json_value(@inJson, '$.Summary'), Summary), OverallRisk = coalesce(json_value(@inJson, '$.OverallRisk'), OverallRisk),
           ImportRunID = coalesce(json_value(@inJson, '$.ImportRunID'), ImportRunID), Modified = @Now, ModifiedBy = @inBy
    where  Workbooks_EvidenceID = @inEvidenceID
END
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select * from {[SchemaName]}.Workbooks_Evidence where Workbooks_EvidenceID = @EV
return 0
GO
