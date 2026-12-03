-- Code: Procedure  Playbook_CopyTree  v2.1  Internal: copies a playbook's content (questions, answers, answer data, rules, rule lines) into another playbook
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_CopyTree (
        @inFromID       nvarchar(20),           -- the playbook copied
        @inToID         nvarchar(20),           -- the playbook it goes into (its own row made by the caller; any content it has is replaced)
        @inBy           varchar(60) = 'System'
)
as
--[Purpose : the content of one playbook into another, matched by the stable keys (QuestionKey, AnswerKey, DataKey, RuleKey)
--[          so formulas ({R:key}, {A:key}) keep working. What a workbook entered (answers, values, uploads) is never copied.
--[          Called by Playbook_Manage only.
--[1.0              23/11/26    Rab / Claude    Initial release
--[1.4              24/11/26    Rab / Claude    answer data matched by question and answer key (answer keys repeat across questions)
--[1.6              28/11/26    Rab / Claude    rules matched to their item by question, answer and key too (a report on two answers had its rules copied twice)
--[1.7              28/11/26    Rab / Claude    a field's personal-data flag (IsPersonalData) is copied
--[1.5              26/11/26    Rab / Claude    an upload item's file kind (DataSetKind)
--[1.8              01/12/26    Rab / Claude    a question's link to the playbook it was copied from (LinkSource, LinkKey, LinkVersion)
--[1.9              02/12/26    Rab / Claude    the form and journey columns (question type, dimension, required, page break, show-when, attempts;
--[                                             answer routes, select-when, band, feedback, advice) and the playbook's dimensions
--[2.0              03/12/26    Rab / Claude    a dimension's score formula (ScoreFormula) in place of ScoreMethod and RankWeights
--[2.1              03/12/26    Rab / Claude    the playbook's summaries (Playbooks_Summaries, the chart designer)
set nocount on
set xact_abort on
if @@NESTLEVEL < 2 BEGIN raiserror('Playbook_CopyTree is run by Playbook_Manage only.', 16, 1); return 1; END
declare @Org nvarchar(20) = (select OrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inToID),
        @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'), @Now datetime = getdate()
if @Org is null BEGIN raiserror('The playbook to copy into was not found.', 16, 1); return 1; END

-- what the target held before (a workbook moving to a newer version)
delete {[SchemaName]}.Playbooks_RuleLines   where PlaybooksID = @inToID
delete {[SchemaName]}.Playbooks_Rules       where PlaybooksID = @inToID
delete {[SchemaName]}.Playbooks_AnswerData  where PlaybooksID = @inToID
delete {[SchemaName]}.Playbooks_Answers     where PlaybooksID = @inToID
delete {[SchemaName]}.Playbooks_Questions   where PlaybooksID = @inToID
if object_id('{[SchemaName]}.Playbooks_Dimensions') is not null delete {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inToID

insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title,
       QuestionFormal, Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID, RiskStatement, CommentRequired, ResponsibleGroup, AccountableGroup, ConsultedGroup,
       InformedGroup, IsIncluded, ExclusionReason, ChangedInVersion, LinkSource, LinkKey, LinkVersion,
       QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts, Notes, Created, CreatedBy)
select @Active, @Org, @inToID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID,
       RiskStatement, CommentRequired, ResponsibleGroup, AccountableGroup, ConsultedGroup, InformedGroup, IsIncluded, ExclusionReason, ChangedInVersion, LinkSource, LinkKey, LinkVersion,
       QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts,
       Notes, @Now, @inBy
from   {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inFromID order by DisplayOrder, ID

insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal,
       Answer, Description, Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, NextStepKey, SelectWhen, Band, Feedback, Advice, Notes, Created, CreatedBy)
select @Active, @Org, @inToID, nq.Playbooks_QuestionsID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer, a.Description, a.Score, a.RiskLevelID,
       a.RequiresComment, a.IsIncluded, a.ChangedInVersion, a.NextStepKey, a.SelectWhen, a.Band, a.Feedback, a.Advice, a.Notes, @Now, @inBy
from   {[SchemaName]}.Playbooks_Answers a
join   {[SchemaName]}.Playbooks_Questions oq on oq.Playbooks_QuestionsID = a.Playbooks_QuestionsID
join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @inToID and nq.QuestionKey = oq.QuestionKey
where  a.PlaybooksID = @inFromID order by a.AnswerOrder, a.ID

insert into {[SchemaName]}.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID,
       IsRequired, HelpText, LinkUrl, Options, DataSetKind, IsIncluded, ChangedInVersion, Notes, Created, CreatedBy)
select @Active, @Org, @inToID, na.Playbooks_AnswersID, d.DataKey, d.DataOrder, d.Prompt, d.Name, d.ResponseTypeID, d.IsRequired, d.HelpText, d.LinkUrl, d.Options, d.DataSetKind,
       d.IsIncluded, d.ChangedInVersion, d.Notes, @Now, @inBy
from   {[SchemaName]}.Playbooks_AnswerData d
join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = d.Playbooks_AnswersID
-- an answer key is unique only within its question (Yes, No ... repeat), so match the question first
join   {[SchemaName]}.Playbooks_Questions oq on oq.Playbooks_QuestionsID = oa.Playbooks_QuestionsID
join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @inToID and nq.QuestionKey = oq.QuestionKey
join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID and na.AnswerKey = oa.AnswerKey
where  d.PlaybooksID = @inFromID order by d.DataOrder, d.ID

insert into {[SchemaName]}.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name,
       Description, SourceRef, RequirementID, AllowEmpty, Aliases, ResultTypeID, MaxLength, ModeID, Expression, KeyFields, ActionID, Score,
       RiskLevelID, RiskValue, Message, IsIncluded, IsMandatory, IsPersonalData, ExclusionReason, ChangedInVersion, Notes, Created, CreatedBy)
select @Active, @Org, @inToID, nd.Playbooks_AnswerDataID, r.RuleKey, r.RuleOrder, r.RuleKindID, r.Name, r.Description, r.SourceRef, r.RequirementID,
       r.AllowEmpty, r.Aliases, r.ResultTypeID, r.MaxLength, r.ModeID, r.Expression, r.KeyFields, r.ActionID, r.Score, r.RiskLevelID, r.RiskValue, r.Message,
       r.IsIncluded, r.IsMandatory, r.IsPersonalData, r.ExclusionReason, r.ChangedInVersion, r.Notes, @Now, @inBy
from   {[SchemaName]}.Playbooks_Rules r
join   {[SchemaName]}.Playbooks_AnswerData od on od.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
-- the same item in the copy: by question, answer and key (1.6) - a report can sit on more than one answer (its key repeats),
-- and its rules belong to the item they were written on, so they are copied once
join   {[SchemaName]}.Playbooks_Answers oa on oa.Playbooks_AnswersID = od.Playbooks_AnswersID
join   {[SchemaName]}.Playbooks_Questions oq on oq.Playbooks_QuestionsID = oa.Playbooks_QuestionsID
join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @inToID and nq.QuestionKey = oq.QuestionKey
join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID and na.AnswerKey = oa.AnswerKey
join   {[SchemaName]}.Playbooks_AnswerData nd on nd.Playbooks_AnswersID = na.Playbooks_AnswersID and nd.DataKey = od.DataKey
where  r.PlaybooksID = @inFromID order by r.RuleOrder, r.ID

insert into {[SchemaName]}.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1,
       Value2, ValueRef, ResultLabel, Score, RiskLevelID, RiskValue, ChangedInVersion, Notes, Created, CreatedBy)
select @Active, @Org, @inToID, nr.Playbooks_RulesID, l.LineOrder, l.FieldRef, l.OperatorID, l.Value1, l.Value2, l.ValueRef, l.ResultLabel, l.Score,
       l.RiskLevelID, l.RiskValue, l.ChangedInVersion, l.Notes, @Now, @inBy
from   {[SchemaName]}.Playbooks_RuleLines l
join   {[SchemaName]}.Playbooks_Rules o_r on o_r.Playbooks_RulesID = l.Playbooks_RulesID
join   {[SchemaName]}.Playbooks_Rules nr on nr.PlaybooksID = @inToID and nr.RuleKey = o_r.RuleKey
where  l.PlaybooksID = @inFromID order by nr.RuleOrder, l.LineOrder, l.ID

-- what kind of playbook it is and how it is run (1.9): kept through every copy (Store, Library, Workbook, versions)
update t set PlaybookKind = f.PlaybookKind, RunMode = f.RunMode
from   {[SchemaName]}.Playbooks t join {[SchemaName]}.Playbooks f on f.PlaybooksID = @inFromID
where  t.PlaybooksID = @inToID and (isnull(t.PlaybookKind, '') <> isnull(f.PlaybookKind, '') or isnull(t.RunMode, '') <> isnull(f.RunMode, ''))
-- what the playbook measures (1.9): its dimensions, by key
if object_id('{[SchemaName]}.Playbooks_Dimensions') is not null
    insert into {[SchemaName]}.Playbooks_Dimensions (StatusID, OrganisationsID, PlaybooksID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description,
           Guidance, ScoreFormula, MaxScore, Bands, Colour, IsIncluded, ChangedInVersion, Notes, Created, CreatedBy)
    select @Active, @Org, @inToID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description, Guidance, ScoreFormula, MaxScore, Bands, Colour,
           IsIncluded, ChangedInVersion, Notes, @Now, @inBy
    from   {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inFromID order by DisplayOrder, ID
-- its summaries (2.1): personal and group, designed in the chart designer
if object_id('{[SchemaName]}.Playbooks_Summaries') is not null
    insert into {[SchemaName]}.Playbooks_Summaries (StatusID, OrganisationsID, PlaybooksID, SummaryKey, Name, Audience, DisplayOrder, IsDefault, Layout, IsIncluded,
           ChangedInVersion, Notes, Created, CreatedBy)
    select @Active, @Org, @inToID, SummaryKey, Name, Audience, DisplayOrder, IsDefault, Layout, IsIncluded, ChangedInVersion, Notes, @Now, @inBy
    from   {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inFromID order by DisplayOrder, ID
return 0
