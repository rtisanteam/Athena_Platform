-- Code: Procedure  Playbook_Import  v1.1  A new Library playbook from the Excel playbook template (checked first, then written in one go)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Import (
        @inCmd          varchar(10),                -- CHECK (what is wrong, and what it would make) | IMPORT (check, then write it)
        @inJson         nvarchar(max),              -- the workbook as read by the portal (PlaybookTemplate.cs): see Purpose
        @inOrg          nvarchar(20)   = null,      -- outside the portal: the organisation whose Library gets it
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : Rab, 4 Dec 2026: "an Excel file that allows them to build a playbook in the sheet and then import it", so an
--[          administrator moving from their Excel world writes the playbook in Excel (docs/templates/Playbook template.xlsx)
--[          and imports it into the Library as a Draft, to change, submit or make workbooks from like any other.
--[          @inJson: {"Playbook":{"Name","Summary","Description","StandardName","StandardVersion","Kind","RunMode"},
--[                    "Questions":[{"Row", "QuestionKey","SectionName","DisplayOrder","QuestionNumber","Title","QuestionFormal",
--[                                  "Question","Guidance","RequirementBasis","RequirementText","WhyItMatters","Weighting","Impact",
--[                                  "RiskStatement","CommentRequired","ResponsibleGroup","AccountableGroup","ConsultedGroup",
--[                                  "InformedGroup","QuestionType","DimensionKey","IsRequired","PageBreak","ShowWhen","MaxAttempts"}],
--[                    "Answers":[{"Row","QuestionKey","AnswerKey","AnswerOrder","AnswerFormal","Answer","Description","Score",
--[                                "RiskLevel","RequiresComment","Band","Feedback","Advice","NextStepKey","SelectWhen"}],
--[                    "Items":[{"Row","QuestionKey","AnswerKey","DataKey","DataOrder","Prompt","Name","ResponseType","IsRequired",
--[                              "HelpText","LinkUrl","Options","DataSetKind"}],
--[                    "Dimensions":[{"Row","DimensionKey","DimensionSet","Name","ShortName","DisplayOrder","Description",
--[                                   "Guidance","ScoreFormula","MaxScore","Bands","Colour"}],
--[                    "Rules":[{"Row","QuestionKey","AnswerKey","DataKey","RuleKey","RuleOrder","RuleKind","Name","Description",
--[                              "Requirement","AllowEmpty","ResultType","MaxLength","Expression","KeyFields","Action","Score",
--[                              "RiskLevel","RiskValue","Message","IsMandatory","IsPersonalData"}],
--[                    "RuleLines":[{"Row","RuleKey","LineOrder","FieldRef","Operator","Value1","Value2","ValueRef",
--[                                  "ResultLabel","Score","RiskLevel","RiskValue"}]}
--[          Every value arrives as text, as typed (Row: its row on the sheet). Only the Playbook name, and a question key and
--[          wording for each question, are needed: the minimum. Keys join the sheets (an answer names its question's key).
--[    CHECK   one row per problem: Sheet, RowNo, Problem, Severity Error | Warning; then Severity Info rows with what it
--[            would make (questions, answers ...). Nothing is written.
--[    IMPORT  refused while there is any Error; otherwise the playbook, its questions, answers, items, dimensions, rules and
--[            rule lines are written in one transaction (version 1.0, Draft, in the caller's Library) and its PlaybooksID
--[            returned. Score formulas, show-when and rule expressions are checked for the keys they use; their arithmetic
--[            is checked when they are first worked out (or with the forms builder's FORMULACHECK).
--[1.0              04/12/26    Rab / Claude    Initial release
--[1.1              05/12/26    Rab / Claude    Rule lines may compare {S:MAXRISK} (a score rule), as the Cyber Essentials playbooks do
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Now datetime = getdate(), @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'),
        @Lib nvarchar(20) = {[SchemaName]}.KW('PlaybookLevel', 'Library'), @New nvarchar(20), @Msg nvarchar(1000)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('CHECK', 'IMPORT') BEGIN raiserror('Unknown command %s.', 16, 1, @inCmd); return 1; END
set @Org = case when {[SchemaName]}.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)) else @inOrg end
declare @Sec varchar(400) = {[SchemaName]}.Session_Check('Playbook_Import', @inCmd, @Org, null)
if @Sec is not null BEGIN raiserror('%s', 16, 1, @Sec); return 1; END
if @Org is null BEGIN raiserror('Which organisation''s Library?', 16, 1); return 1; END
if isjson(@inJson) = 0 BEGIN raiserror('The file could not be read as a playbook template.', 16, 1); return 1; END

declare @P TABLE (Sheet varchar(20), RowNo int, Problem nvarchar(500), Severity varchar(10))

---------------------------------------------------------------------------------------------- read the sheets
declare @Name nvarchar(200) = nullif(trim(json_value(@inJson, '$.Playbook.Name')), ''),
        @Summary nvarchar(max) = nullif(trim(json_value(@inJson, '$.Playbook.Summary')), ''),
        @Desc nvarchar(max) = nullif(trim(json_value(@inJson, '$.Playbook.Description')), ''),
        @Std nvarchar(200) = nullif(trim(json_value(@inJson, '$.Playbook.StandardName')), ''),
        @StdVer nvarchar(100) = nullif(trim(json_value(@inJson, '$.Playbook.StandardVersion')), ''),
        @Kind varchar(40) = nullif(trim(json_value(@inJson, '$.Playbook.Kind')), ''),
        @RunMode varchar(40) = nullif(trim(json_value(@inJson, '$.Playbook.RunMode')), '')

declare @Q TABLE (RowNo int, K varchar(200), Sec nvarchar(400), Ord nvarchar(50), Num nvarchar(100), Title nvarchar(1000), Formal nvarchar(max), Plain nvarchar(max),
                  Guidance nvarchar(max), Basis nvarchar(100), ReqText nvarchar(max), Why nvarchar(max), W nvarchar(50), Impact nvarchar(100), RiskStmt nvarchar(max),
                  CmtReq nvarchar(20), R nvarchar(400), A nvarchar(400), C nvarchar(400), I nvarchar(400), QType nvarchar(50), DimKey varchar(200),
                  IsReq nvarchar(20), PageBreak nvarchar(20), ShowWhen nvarchar(max), MaxAtt nvarchar(50), OrdN int, Seq int)
insert @Q (RowNo, K, Sec, Ord, Num, Title, Formal, Plain, Guidance, Basis, ReqText, Why, W, Impact, RiskStmt, CmtReq, R, A, C, I, QType, DimKey, IsReq, PageBreak, ShowWhen, MaxAtt)
select [Row], nullif(trim(QuestionKey), ''), nullif(trim(SectionName), ''), nullif(trim(DisplayOrder), ''), nullif(trim(QuestionNumber), ''), nullif(trim(Title), ''),
       nullif(trim(QuestionFormal), ''), nullif(trim(Question), ''), nullif(trim(Guidance), ''), nullif(trim(RequirementBasis), ''), nullif(trim(RequirementText), ''),
       nullif(trim(WhyItMatters), ''), nullif(trim(Weighting), ''), nullif(trim(Impact), ''), nullif(trim(RiskStatement), ''), nullif(trim(CommentRequired), ''),
       nullif(trim(ResponsibleGroup), ''), nullif(trim(AccountableGroup), ''), nullif(trim(ConsultedGroup), ''), nullif(trim(InformedGroup), ''),
       nullif(trim(QuestionType), ''), nullif(trim(DimensionKey), ''), nullif(trim(IsRequired), ''), nullif(trim(PageBreak), ''), nullif(trim(ShowWhen), ''), nullif(trim(MaxAttempts), '')
from   openjson(@inJson, '$.Questions') with ([Row] int, QuestionKey nvarchar(200), SectionName nvarchar(400), DisplayOrder nvarchar(50), QuestionNumber nvarchar(100),
       Title nvarchar(1000), QuestionFormal nvarchar(max), Question nvarchar(max), Guidance nvarchar(max), RequirementBasis nvarchar(100), RequirementText nvarchar(max),
       WhyItMatters nvarchar(max), Weighting nvarchar(50), Impact nvarchar(100), RiskStatement nvarchar(max), CommentRequired nvarchar(20), ResponsibleGroup nvarchar(400),
       AccountableGroup nvarchar(400), ConsultedGroup nvarchar(400), InformedGroup nvarchar(400), QuestionType nvarchar(50), DimensionKey nvarchar(200),
       IsRequired nvarchar(20), PageBreak nvarchar(20), ShowWhen nvarchar(max), MaxAttempts nvarchar(50))

declare @A TABLE (RowNo int, QK varchar(200), K varchar(200), Ord nvarchar(50), Formal nvarchar(max), Plain nvarchar(max), Descr nvarchar(max), Score nvarchar(50),
                  Risk nvarchar(100), CmtReq nvarchar(20), Band nvarchar(200), Feedback nvarchar(max), Advice nvarchar(max), NextK varchar(200), SelectWhen nvarchar(max), Seq int)
insert @A (RowNo, QK, K, Ord, Formal, Plain, Descr, Score, Risk, CmtReq, Band, Feedback, Advice, NextK, SelectWhen)
select [Row], nullif(trim(QuestionKey), ''), nullif(trim(AnswerKey), ''), nullif(trim(AnswerOrder), ''), nullif(trim(AnswerFormal), ''), nullif(trim(Answer), ''),
       nullif(trim(Description), ''), nullif(trim(Score), ''), nullif(trim(RiskLevel), ''), nullif(trim(RequiresComment), ''), nullif(trim(Band), ''),
       nullif(trim(Feedback), ''), nullif(trim(Advice), ''), nullif(trim(NextStepKey), ''), nullif(trim(SelectWhen), '')
from   openjson(@inJson, '$.Answers') with ([Row] int, QuestionKey nvarchar(200), AnswerKey nvarchar(200), AnswerOrder nvarchar(50), AnswerFormal nvarchar(max),
       Answer nvarchar(max), Description nvarchar(max), Score nvarchar(50), RiskLevel nvarchar(100), RequiresComment nvarchar(20), Band nvarchar(200),
       Feedback nvarchar(max), Advice nvarchar(max), NextStepKey nvarchar(200), SelectWhen nvarchar(max))

declare @D TABLE (RowNo int, QK varchar(200), AK varchar(200), K varchar(200), Ord nvarchar(50), Prompt nvarchar(max), Name nvarchar(400), RType nvarchar(50),
                  IsReq nvarchar(20), Help nvarchar(max), Url nvarchar(max), Opts nvarchar(max), SetKind nvarchar(100), Seq int)
insert @D (RowNo, QK, AK, K, Ord, Prompt, Name, RType, IsReq, Help, Url, Opts, SetKind)
select [Row], nullif(trim(QuestionKey), ''), nullif(trim(AnswerKey), ''), nullif(trim(DataKey), ''), nullif(trim(DataOrder), ''), nullif(trim(Prompt), ''),
       nullif(trim(Name), ''), nullif(trim(ResponseType), ''), nullif(trim(IsRequired), ''), nullif(trim(HelpText), ''), nullif(trim(LinkUrl), ''),
       nullif(trim(Options), ''), nullif(trim(DataSetKind), '')
from   openjson(@inJson, '$.Items') with ([Row] int, QuestionKey nvarchar(200), AnswerKey nvarchar(200), DataKey nvarchar(200), DataOrder nvarchar(50),
       Prompt nvarchar(max), Name nvarchar(400), ResponseType nvarchar(50), IsRequired nvarchar(20), HelpText nvarchar(max), LinkUrl nvarchar(max),
       Options nvarchar(max), DataSetKind nvarchar(100))

declare @M TABLE (RowNo int, K varchar(200), DSet nvarchar(200), Name nvarchar(400), Short nvarchar(100), Ord nvarchar(50), Descr nvarchar(max), Guidance nvarchar(max),
                  Formula nvarchar(max), MaxScore nvarchar(50), Bands nvarchar(max), Colour nvarchar(50), Seq int)
insert @M (RowNo, K, DSet, Name, Short, Ord, Descr, Guidance, Formula, MaxScore, Bands, Colour)
select [Row], nullif(trim(DimensionKey), ''), nullif(trim(DimensionSet), ''), nullif(trim(Name), ''), nullif(trim(ShortName), ''), nullif(trim(DisplayOrder), ''),
       nullif(trim(Description), ''), nullif(trim(Guidance), ''), nullif(trim(ScoreFormula), ''), nullif(trim(MaxScore), ''), nullif(trim(Bands), ''), nullif(trim(Colour), '')
from   openjson(@inJson, '$.Dimensions') with ([Row] int, DimensionKey nvarchar(200), DimensionSet nvarchar(200), Name nvarchar(400), ShortName nvarchar(100),
       DisplayOrder nvarchar(50), Description nvarchar(max), Guidance nvarchar(max), ScoreFormula nvarchar(max), MaxScore nvarchar(50), Bands nvarchar(max), Colour nvarchar(50))

declare @R TABLE (RowNo int, QK varchar(200), AK varchar(200), DK varchar(200), K varchar(200), Ord nvarchar(50), Kind nvarchar(50), Name nvarchar(400), Descr nvarchar(max),
                  Req nvarchar(50), AllowEmpty nvarchar(20), RType nvarchar(50), MaxLen nvarchar(50), Expr nvarchar(max), KeyFields nvarchar(max), Act nvarchar(50),
                  Score nvarchar(50), Risk nvarchar(100), RiskValue nvarchar(50), Msg nvarchar(max), IsMand nvarchar(20), IsPersonal nvarchar(20), Seq int)
insert @R (RowNo, QK, AK, DK, K, Ord, Kind, Name, Descr, Req, AllowEmpty, RType, MaxLen, Expr, KeyFields, Act, Score, Risk, RiskValue, Msg, IsMand, IsPersonal)
select [Row], nullif(trim(QuestionKey), ''), nullif(trim(AnswerKey), ''), nullif(trim(DataKey), ''), nullif(trim(RuleKey), ''), nullif(trim(RuleOrder), ''),
       nullif(trim(RuleKind), ''), nullif(trim(Name), ''), nullif(trim(Description), ''), nullif(trim(Requirement), ''), nullif(trim(AllowEmpty), ''),
       nullif(trim(ResultType), ''), nullif(trim(MaxLength), ''), nullif(trim(Expression), ''), nullif(trim(KeyFields), ''), nullif(trim([Action]), ''),
       nullif(trim(Score), ''), nullif(trim(RiskLevel), ''), nullif(trim(RiskValue), ''), nullif(trim([Message]), ''), nullif(trim(IsMandatory), ''), nullif(trim(IsPersonalData), '')
from   openjson(@inJson, '$.Rules') with ([Row] int, QuestionKey nvarchar(200), AnswerKey nvarchar(200), DataKey nvarchar(200), RuleKey nvarchar(200), RuleOrder nvarchar(50),
       RuleKind nvarchar(50), Name nvarchar(400), Description nvarchar(max), Requirement nvarchar(50), AllowEmpty nvarchar(20), ResultType nvarchar(50),
       MaxLength nvarchar(50), Expression nvarchar(max), KeyFields nvarchar(max), [Action] nvarchar(50), Score nvarchar(50), RiskLevel nvarchar(100),
       RiskValue nvarchar(50), [Message] nvarchar(max), IsMandatory nvarchar(20), IsPersonalData nvarchar(20))

declare @L TABLE (RowNo int, RK varchar(200), Ord nvarchar(50), FieldRef nvarchar(200), Op nvarchar(50), V1 nvarchar(max), V2 nvarchar(max), ValueRef nvarchar(200),
                  Label nvarchar(400), Score nvarchar(50), Risk nvarchar(100), RiskValue nvarchar(50), Seq int)
insert @L (RowNo, RK, Ord, FieldRef, Op, V1, V2, ValueRef, Label, Score, Risk, RiskValue)
select [Row], nullif(trim(RuleKey), ''), nullif(trim(LineOrder), ''), nullif(trim(FieldRef), ''), nullif(trim(Operator), ''), nullif(trim(Value1), ''),
       nullif(trim(Value2), ''), nullif(trim(ValueRef), ''), nullif(trim(ResultLabel), ''), nullif(trim(Score), ''), nullif(trim(RiskLevel), ''), nullif(trim(RiskValue), '')
from   openjson(@inJson, '$.RuleLines') with ([Row] int, RuleKey nvarchar(200), LineOrder nvarchar(50), FieldRef nvarchar(200), Operator nvarchar(50), Value1 nvarchar(max),
       Value2 nvarchar(max), ValueRef nvarchar(200), ResultLabel nvarchar(400), Score nvarchar(50), RiskLevel nvarchar(100), RiskValue nvarchar(50))

-- keys are kept in capitals (as every playbook's are), so CB_d01 and CB_D01 are the same key
update @Q set K = upper(K), DimKey = upper(DimKey)
update @A set QK = upper(QK), K = upper(K), NextK = upper(NextK)
update @D set QK = upper(QK), AK = upper(AK), K = upper(K)
update @M set K = upper(K)
update @R set QK = upper(QK), AK = upper(AK), DK = upper(DK), K = upper(K)
update @L set RK = upper(RK)

-- a Yes / No cell: Y, Yes, 1, True, X are yes; N, No, 0, False or empty are no; anything else is a problem
declare @Yes TABLE (v nvarchar(20) primary key, b bit)
insert @Yes values (N'Y', 1), (N'YES', 1), (N'1', 1), (N'TRUE', 1), (N'X', 1), (N'N', 0), (N'NO', 0), (N'0', 0), (N'FALSE', 0)

---------------------------------------------------------------------------------------------- the playbook
if @Name is null insert @P values ('Playbook', null, N'Give the playbook a name.', 'Error')
else if len(@Name) > 80 insert @P values ('Playbook', null, N'The name is longer than 80 characters.', 'Error')
else if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @Org and LevelID = @Lib and ShortName = @Name)
    insert @P values ('Playbook', null, concat(N'There is already a playbook called "', @Name, N'" in your Library: give this one another name.'), 'Error')
if len(@Summary) > 500 insert @P values ('Playbook', null, N'The summary is longer than 500 characters.', 'Error')
if len(@Desc) > 2000 insert @P values ('Playbook', null, N'The description is longer than 2,000 characters.', 'Error')
if len(@Std) > 100 insert @P values ('Playbook', null, N'The standard name is longer than 100 characters.', 'Error')
if len(@StdVer) > 20 insert @P values ('Playbook', null, N'The standard version is longer than 20 characters.', 'Error')
if @Kind is not null and @Kind not in ('Assessment', 'Course', 'Form', 'Check')
    insert @P values ('Playbook', null, N'Kind is Assessment, Course, Form or Check.', 'Error')
if @RunMode is not null and @RunMode not in ('OneSet', 'PerPerson')
    insert @P values ('Playbook', null, N'Run mode is OneSet (one set of answers per workbook) or PerPerson (each person takes it).', 'Error')
if @RunMode is null set @RunMode = case when @Kind in ('Course', 'Form', 'Check') then 'PerPerson' end

---------------------------------------------------------------------------------------------- questions
if not exists (select 1 from @Q) insert @P values ('Questions', null, N'There are no questions.', 'Error')
insert @P select 'Questions', RowNo, N'Give the question a key (e.g. Q1, or ISO:A.5.1).', 'Error' from @Q where K is null
insert @P select 'Questions', RowNo, concat(N'The key ', K, N' is longer than 40 characters.'), 'Error' from @Q where len(K) > 40
insert @P select 'Questions', RowNo, concat(N'The key ', K, N' may only use letters, digits and : _ - .'), 'Error' from @Q where K like '%[^A-Z0-9:_.-]%'
insert @P select 'Questions', q.RowNo, concat(N'The key ', q.K, N' is on more than one question.'), 'Error'
from   @Q q where q.K is not null and (select count(*) from @Q x where x.K = q.K) > 1
insert @P select 'Questions', RowNo, N'Give the question''s wording (Question).', 'Error' from @Q where Formal is null and Plain is null
insert @P select 'Questions', RowNo, N'The question is longer than 1,000 characters.', 'Error' from @Q where len(isnull(Formal, Plain)) > 1000 or len(Plain) > 1000
insert @P select 'Questions', RowNo, N'The section is longer than 100 characters.', 'Error' from @Q where len(Sec) > 100
insert @P select 'Questions', RowNo, N'The number is longer than 20 characters.', 'Error' from @Q where len(Num) > 20
insert @P select 'Questions', RowNo, N'The title is longer than 200 characters.', 'Error' from @Q where len(Title) > 200
insert @P select 'Questions', RowNo, N'Order is a whole number.', 'Error' from @Q where Ord is not null and try_cast(Ord as int) is null
insert @P select 'Questions', RowNo, N'Weighting is a number (1 = a normal share).', 'Error' from @Q where W is not null and try_cast(W as decimal(8,2)) is null
insert @P select 'Questions', RowNo, N'Max attempts is a whole number.', 'Error' from @Q where MaxAtt is not null and try_cast(MaxAtt as int) is null
insert @P select 'Questions', RowNo, concat(N'Requirement basis "', Basis, N'" is not Explicit, Implied or GoodPractice.'), 'Error'
from   @Q where Basis is not null and {[SchemaName]}.KW('RequirementBasis', Basis) is null
insert @P select 'Questions', RowNo, concat(N'Impact "', Impact, N'" is not Low, Medium or High.'), 'Error' from @Q where Impact is not null and {[SchemaName]}.KW('Impact', Impact) is null
insert @P select 'Questions', RowNo, concat(N'Question type "', QType, N'" is not one the portal knows.'), 'Error'
from   @Q where QType is not null and QType not in ('Choice', 'MultiChoice', 'Ranking', 'Likert', 'Rating', 'Text', 'LongText', 'Number', 'Date', 'Email', 'Info', 'Content', 'Form', 'Payment')
insert @P select 'Questions', q.RowNo, concat(N'Comment required "', q.CmtReq, N'" is not Yes or No.'), 'Error' from @Q q where q.CmtReq is not null and not exists (select 1 from @Yes y where y.v = upper(q.CmtReq))
insert @P select 'Questions', q.RowNo, concat(N'Required "', q.IsReq, N'" is not Yes or No.'), 'Error' from @Q q where q.IsReq is not null and not exists (select 1 from @Yes y where y.v = upper(q.IsReq))
insert @P select 'Questions', q.RowNo, concat(N'Page break "', q.PageBreak, N'" is not Yes or No.'), 'Error' from @Q q where q.PageBreak is not null and not exists (select 1 from @Yes y where y.v = upper(q.PageBreak))
insert @P select 'Questions', RowNo, N'A group name (Responsible, Accountable) is longer than 100 characters.', 'Error' from @Q where len(R) > 100 or len(A) > 100
insert @P select 'Questions', RowNo, N'The Consulted or Informed groups are longer than 200 characters.', 'Error' from @Q where len(C) > 200 or len(I) > 200
insert @P select 'Questions', q.RowNo, concat(N'Dimension ', q.DimKey, N' is not on the Dimensions sheet.'), 'Error'
from   @Q q where q.DimKey is not null and not exists (select 1 from @M m where m.K = q.DimKey)
-- show when: every {Q:key} is a question
insert @P select distinct 'Questions', q.RowNo, concat(N'Show when uses {Q:', t.Ref, N'}, which is not a question key.'), 'Error'
from   @Q q cross apply (select Ref = upper(substring(s.value, 3, iif(charindex('}', s.value) > 3, charindex('}', s.value) - 3, 0))) from string_split(q.ShowWhen, '{') s where s.value like 'Q:%}%') t
where  q.ShowWhen is not null and not exists (select 1 from @Q x where x.K = case when charindex('#', t.Ref) > 0 then left(t.Ref, charindex('#', t.Ref) - 1) else t.Ref end)
-- a choice question with no answers to choose from
insert @P select 'Questions', q.RowNo, concat(N'Question ', q.K, N' has no answers on the Answers sheet: people will have nothing to choose.'), 'Warning'
from   @Q q where q.K is not null and isnull(q.QType, 'Choice') in ('Choice', 'MultiChoice', 'Ranking') and not exists (select 1 from @A a where a.QK = q.K)

---------------------------------------------------------------------------------------------- answers
insert @P select 'Answers', RowNo, N'Say which question the answer is for (Question key).', 'Error' from @A where QK is null
insert @P select 'Answers', a.RowNo, concat(N'Question ', a.QK, N' is not on the Questions sheet.'), 'Error' from @A a where a.QK is not null and not exists (select 1 from @Q q where q.K = a.QK)
insert @P select 'Answers', RowNo, N'Give the answer a key (e.g. YES, NO, PARTLY).', 'Error' from @A where K is null
insert @P select 'Answers', RowNo, concat(N'The key ', K, N' is longer than 40 characters.'), 'Error' from @A where len(K) > 40
insert @P select 'Answers', RowNo, concat(N'The key ', K, N' may only use letters, digits and : _ - .'), 'Error' from @A where K like '%[^A-Z0-9:_.-]%'
insert @P select 'Answers', a.RowNo, concat(N'Question ', a.QK, N' has answer ', a.K, N' more than once.'), 'Error'
from   @A a where a.K is not null and (select count(*) from @A x where x.QK = a.QK and x.K = a.K) > 1
insert @P select 'Answers', RowNo, N'Give the answer''s wording (Answer).', 'Error' from @A where Formal is null and Plain is null
insert @P select 'Answers', RowNo, N'The answer is longer than 500 characters.', 'Error' from @A where len(isnull(Formal, Plain)) > 500 or len(Plain) > 500
insert @P select 'Answers', RowNo, N'The description is longer than 1,000 characters.', 'Error' from @A where len(Descr) > 1000
insert @P select 'Answers', RowNo, N'Order is a whole number.', 'Error' from @A where Ord is not null and try_cast(Ord as int) is null
insert @P select 'Answers', RowNo, N'Score is a number.', 'Error' from @A where Score is not null and try_cast(Score as decimal(8,2)) is null
insert @P select 'Answers', RowNo, concat(N'Risk level "', Risk, N'" is not Low, Medium, High or Critical.'), 'Error' from @A where Risk is not null and {[SchemaName]}.KW('RiskLevel', Risk) is null
insert @P select 'Answers', a.RowNo, concat(N'Requires comment "', a.CmtReq, N'" is not Yes or No.'), 'Error' from @A a where a.CmtReq is not null and not exists (select 1 from @Yes y where y.v = upper(a.CmtReq))
insert @P select 'Answers', RowNo, N'The band is longer than 50 characters.', 'Error' from @A where len(Band) > 50
insert @P select 'Answers', RowNo, N'Select when is longer than 500 characters.', 'Error' from @A where len(SelectWhen) > 500
insert @P select 'Answers', a.RowNo, concat(N'Next step ', a.NextK, N' is not a question key (or FINISH).'), 'Error'
from   @A a where a.NextK is not null and a.NextK <> 'FINISH' and not exists (select 1 from @Q q where q.K = a.NextK)

---------------------------------------------------------------------------------------------- items (data points)
insert @P select 'Items', d.RowNo, N'Say which question and answer the item is asked on (Question key, Answer key).', 'Error' from @D d where d.QK is null or d.AK is null
insert @P select 'Items', d.RowNo, concat(N'Answer ', d.QK, N' / ', d.AK, N' is not on the Answers sheet.'), 'Error'
from   @D d where d.QK is not null and d.AK is not null and not exists (select 1 from @A a where a.QK = d.QK and a.K = d.AK)
insert @P select 'Items', RowNo, N'Give the item a key (e.g. DATADATE).', 'Error' from @D where K is null
insert @P select 'Items', RowNo, concat(N'The key ', K, N' is longer than 40 characters.'), 'Error' from @D where len(K) > 40
insert @P select 'Items', RowNo, concat(N'The key ', K, N' may only use letters, digits and _ - .'), 'Error' from @D where K like '%[^A-Z0-9_.-]%'
insert @P select 'Items', d.RowNo, concat(N'Answer ', d.QK, N' / ', d.AK, N' has item ', d.K, N' more than once.'), 'Error'
from   @D d where d.K is not null and (select count(*) from @D x where x.QK = d.QK and x.AK = d.AK and x.K = d.K) > 1
insert @P select 'Items', RowNo, N'Give the item''s prompt (what the person is asked).', 'Error' from @D where Prompt is null
insert @P select 'Items', RowNo, N'The prompt is longer than 500 characters.', 'Error' from @D where len(Prompt) > 500
insert @P select 'Items', RowNo, N'The name is longer than 100 characters.', 'Error' from @D where len(Name) > 100
insert @P select 'Items', RowNo, N'Give the type (Date, Upload, Text, TextLong, Number, Link or Choice).', 'Error' from @D where RType is null
insert @P select 'Items', RowNo, concat(N'Type "', RType, N'" is not Date, Upload, Text, TextLong, Number, Link or Choice.'), 'Error'
from   @D where RType is not null and {[SchemaName]}.KW('ResponseType', RType) is null
insert @P select 'Items', RowNo, N'A Choice item needs its options, separated by | (e.g. Monthly | Quarterly | Yearly).', 'Error' from @D where RType = 'Choice' and Opts is null
insert @P select 'Items', RowNo, N'A Link item needs its link (Link URL).', 'Warning' from @D where RType = 'Link' and Url is null
insert @P select 'Items', RowNo, N'The options are longer than 1,000 characters.', 'Error' from @D where len(Opts) > 1000
insert @P select 'Items', RowNo, N'Order is a whole number.', 'Error' from @D where Ord is not null and try_cast(Ord as int) is null
insert @P select 'Items', d.RowNo, concat(N'Required "', d.IsReq, N'" is not Yes or No.'), 'Error' from @D d where d.IsReq is not null and not exists (select 1 from @Yes y where y.v = upper(d.IsReq))
insert @P select 'Items', RowNo, N'Data set kind is only for an Upload item.', 'Error' from @D where SetKind is not null and RType <> 'Upload'
insert @P select 'Items', RowNo, concat(N'Data set kind "', SetKind, N'" is not one of the kinds of file this portal knows.'), 'Warning'
from   @D where SetKind is not null and {[SchemaName]}.KW('DataFileKind', SetKind) is null

---------------------------------------------------------------------------------------------- dimensions
insert @P select 'Dimensions', RowNo, N'Give the dimension a key (e.g. CB_D01).', 'Error' from @M where K is null
insert @P select 'Dimensions', RowNo, concat(N'The key ', K, N' is longer than 40 characters.'), 'Error' from @M where len(K) > 40
insert @P select 'Dimensions', RowNo, concat(N'The key ', K, N' may only use letters, digits and _ - .'), 'Error' from @M where K like '%[^A-Z0-9_.-]%'
insert @P select 'Dimensions', m.RowNo, concat(N'The key ', m.K, N' is on more than one dimension.'), 'Error' from @M m where m.K is not null and (select count(*) from @M x where x.K = m.K) > 1
insert @P select 'Dimensions', RowNo, N'Give the dimension a name.', 'Error' from @M where Name is null
insert @P select 'Dimensions', RowNo, N'The name is longer than 150 characters.', 'Error' from @M where len(Name) > 150
insert @P select 'Dimensions', RowNo, N'The short name is longer than 30 characters.', 'Error' from @M where len(Short) > 30
insert @P select 'Dimensions', RowNo, N'The set is longer than 60 characters.', 'Error' from @M where len(DSet) > 60
insert @P select 'Dimensions', RowNo, N'Order is a whole number.', 'Error' from @M where Ord is not null and try_cast(Ord as int) is null
insert @P select 'Dimensions', RowNo, N'Max score is a number.', 'Error' from @M where MaxScore is not null and try_cast(MaxScore as decimal(8,2)) is null
insert @P select 'Dimensions', RowNo, N'Colour is a hex colour, e.g. #1F8A8A.', 'Error' from @M where Colour is not null and Colour not like '#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]'
insert @P select 'Dimensions', RowNo, N'The score formula is longer than 1,000 characters.', 'Error' from @M where len(Formula) > 1000
insert @P select 'Dimensions', RowNo, N'The bands are longer than 500 characters.', 'Error' from @M where len(Bands) > 500
-- the formula's references: {Q:key} a question, {D:key} a dimension, {DSUM:set} ... a set
insert @P select distinct 'Dimensions', m.RowNo, concat(N'The formula uses {', t.Tok, N'}, which is not ', case t.Kind when 'Q' then N'a question key.' when 'D' then N'a dimension key.' else N'a dimension set.' end), 'Error'
from   @M m
cross  apply (select v = s.value, c = charindex(':', s.value), b = charindex('}', s.value) from string_split(m.Formula, '{') s) s0
cross  apply (select Tok = left(s0.v, iif(s0.b > 1, s0.b - 1, 0)), Kind = upper(left(s0.v, iif(s0.c > 1, s0.c - 1, 0))),
                     Ref = upper(substring(s0.v, s0.c + 1, iif(s0.b > s0.c + 1, s0.b - s0.c - 1, 0)))) t
where  m.Formula is not null
  and  ((t.Kind = 'Q' and not exists (select 1 from @Q q where q.K = case when charindex('#', t.Ref) > 0 then left(t.Ref, charindex('#', t.Ref) - 1) else t.Ref end))
     or (t.Kind = 'D' and not exists (select 1 from @M x where x.K = t.Ref))
     or (t.Kind in ('DSUM', 'DAVG', 'DMIN', 'DMAX', 'DCOUNT') and not exists (select 1 from @M x where upper(x.DSet) = t.Ref)))
insert @P select 'Dimensions', m.RowNo, concat(N'No question counts towards ', m.K, N' (Dimension key on the Questions sheet), and its formula uses no other dimension.'), 'Warning'
from   @M m where m.K is not null and not exists (select 1 from @Q q where q.DimKey = m.K) and isnull(m.Formula, '') not like '%{D%'

---------------------------------------------------------------------------------------------- rules (on an upload item)
insert @P select 'Rules', r.RowNo, N'Say which upload item the rule checks (Question key, Answer key, Item key).', 'Error' from @R r where r.QK is null or r.AK is null or r.DK is null
insert @P select 'Rules', r.RowNo, concat(N'Item ', r.QK, N' / ', r.AK, N' / ', r.DK, N' is not on the Items sheet.'), 'Error'
from   @R r where r.DK is not null and not exists (select 1 from @D d where d.QK = r.QK and d.AK = r.AK and d.K = r.DK)
insert @P select 'Rules', r.RowNo, concat(N'Item ', r.DK, N' is not an Upload item: rules check the rows of an uploaded file.'), 'Error'
from   @R r where exists (select 1 from @D d where d.QK = r.QK and d.AK = r.AK and d.K = r.DK and d.RType <> 'Upload')
insert @P select 'Rules', RowNo, N'Give the rule a key (e.g. INVDATE).', 'Error' from @R where K is null
insert @P select 'Rules', RowNo, concat(N'The key ', K, N' is longer than 40 characters.'), 'Error' from @R where len(K) > 40
insert @P select 'Rules', RowNo, concat(N'The key ', K, N' may only use letters, digits and _ - .'), 'Error' from @R where K like '%[^A-Z0-9_.-]%'
insert @P select 'Rules', r.RowNo, concat(N'The key ', r.K, N' is on more than one rule.'), 'Error' from @R r where r.K is not null and (select count(*) from @R x where x.K = r.K) > 1
insert @P select 'Rules', RowNo, N'Give the rule a name.', 'Error' from @R where Name is null
insert @P select 'Rules', RowNo, N'The name is longer than 100 characters.', 'Error' from @R where len(Name) > 100
insert @P select 'Rules', r.RowNo, concat(N'The name "', r.Name, N'" is on more than one rule.'), 'Error' from @R r where r.Name is not null and (select count(*) from @R x where x.Name = r.Name) > 1
insert @P select 'Rules', RowNo, N'Give the kind (Field, Check, Duplicate, Calculation, Band or Score).', 'Error' from @R where Kind is null
insert @P select 'Rules', RowNo, concat(N'Kind "', Kind, N'" is not Field, Check, Duplicate, Calculation, Band or Score.'), 'Error' from @R where Kind is not null and {[SchemaName]}.KW('RuleKind', Kind) is null
insert @P select 'Rules', RowNo, concat(N'Requirement "', Req, N'" is not Must or Nice.'), 'Error' from @R where Req is not null and {[SchemaName]}.KW('FieldRequirement', Req) is null
insert @P select 'Rules', RowNo, concat(N'Result type "', RType, N'" is not Number, WholeNumber, Date, Text or YesNo.'), 'Error' from @R where RType is not null and {[SchemaName]}.KW('ResultType', RType) is null
insert @P select 'Rules', RowNo, N'A field needs its result type (Number, WholeNumber, Date, Text or YesNo).', 'Error' from @R where Kind = 'Field' and RType is null
insert @P select 'Rules', RowNo, N'A calculation needs its expression, e.g. datediff(day, {R:INVDATE}, {R:PAYDATE}).', 'Error' from @R where Kind = 'Calculation' and Expr is null
insert @P select 'Rules', RowNo, N'A duplicate rule needs its key fields, e.g. {R:INVNO}|{R:SUPPLIER}.', 'Error' from @R where Kind = 'Duplicate' and KeyFields is null
insert @P select 'Rules', RowNo, concat(N'Action "', Act, N'" is not Reject or Warn.'), 'Error' from @R where Act is not null and {[SchemaName]}.KW('RuleAction', Act) is null
insert @P select 'Rules', RowNo, concat(N'Risk level "', Risk, N'" is not Low, Medium, High or Critical.'), 'Error' from @R where Risk is not null and {[SchemaName]}.KW('RiskLevel', Risk) is null
insert @P select 'Rules', RowNo, N'Order is a whole number.', 'Error' from @R where Ord is not null and try_cast(Ord as int) is null
insert @P select 'Rules', RowNo, N'Max length is a whole number.', 'Error' from @R where MaxLen is not null and try_cast(MaxLen as int) is null
insert @P select 'Rules', RowNo, N'Score is a number.', 'Error' from @R where Score is not null and try_cast(Score as decimal(8,2)) is null
insert @P select 'Rules', RowNo, N'Risk value is a whole number from 0 to 100.', 'Error' from @R where RiskValue is not null and isnull(try_cast(RiskValue as int), -1) not between 0 and 100
insert @P select 'Rules', RowNo, N'The message is longer than 500 characters.', 'Error' from @R where len(Msg) > 500
insert @P select 'Rules', r.RowNo, N'Allow empty, Mandatory and Personal data are Yes or No.', 'Error' from @R r
where  (r.AllowEmpty is not null and not exists (select 1 from @Yes y where y.v = upper(r.AllowEmpty)))
   or  (r.IsMand is not null and not exists (select 1 from @Yes y where y.v = upper(r.IsMand)))
   or  (r.IsPersonal is not null and not exists (select 1 from @Yes y where y.v = upper(r.IsPersonal)))
-- the expression's and key fields' references: {R:key} a rule, {A:key} an item
insert @P select distinct 'Rules', r.RowNo, concat(N'{', t.Tok, N'} is not ', case t.Kind when 'R' then N'a rule key.' else N'an item key.' end), 'Error'
from   @R r
cross  apply (select Tok = substring(s.value, 1, iif(charindex('}', s.value) > 1, charindex('}', s.value) - 1, 0)), Kind = upper(left(s.value, 1)), Ref = upper(substring(s.value, 3, iif(charindex('}', s.value) > 3, charindex('}', s.value) - 3, 0)))
              from string_split(concat(r.Expr, ' ', r.KeyFields), '{') s where (s.value like 'R:%}%' or s.value like 'A:%}%')) t
where  (t.Kind = 'R' and not exists (select 1 from @R x where x.K = t.Ref)) or (t.Kind = 'A' and not exists (select 1 from @D d where d.K = t.Ref))

---------------------------------------------------------------------------------------------- rule lines
insert @P select 'RuleLines', RowNo, N'Say which rule the line belongs to (Rule key).', 'Error' from @L where RK is null
insert @P select 'RuleLines', l.RowNo, concat(N'Rule ', l.RK, N' is not on the Rules sheet.'), 'Error' from @L l where l.RK is not null and not exists (select 1 from @R r where r.K = l.RK)
insert @P select 'RuleLines', RowNo, N'Give the operator (lt, le, eq, ne, ge, gt, between, empty, notempty, in or otherwise).', 'Error' from @L where Op is null
insert @P select 'RuleLines', RowNo, concat(N'Operator "', Op, N'" is not lt, le, eq, ne, ge, gt, between, empty, notempty, in or otherwise.'), 'Error'
from   @L where Op is not null and {[SchemaName]}.KW('Comparison', Op) is null
insert @P select 'RuleLines', RowNo, N'Between needs Value 1 and Value 2.', 'Error' from @L where Op = 'between' and (V1 is null or V2 is null)
insert @P select 'RuleLines', RowNo, N'Give the value to compare with (Value 1) or another field (Compare with).', 'Error'
from   @L where Op in ('lt', 'le', 'eq', 'ne', 'ge', 'gt', 'in') and V1 is null and ValueRef is null
insert @P select 'RuleLines', RowNo, N'Order is a whole number.', 'Error' from @L where Ord is not null and try_cast(Ord as int) is null
insert @P select 'RuleLines', RowNo, N'Score is a number.', 'Error' from @L where Score is not null and try_cast(Score as decimal(8,2)) is null
insert @P select 'RuleLines', RowNo, concat(N'Risk level "', Risk, N'" is not Low, Medium, High or Critical.'), 'Error' from @L where Risk is not null and {[SchemaName]}.KW('RiskLevel', Risk) is null
insert @P select 'RuleLines', RowNo, N'Risk value is a whole number from 0 to 100.', 'Error' from @L where RiskValue is not null and isnull(try_cast(RiskValue as int), -1) not between 0 and 100
insert @P select 'RuleLines', RowNo, N'The result label is longer than 100 characters.', 'Error' from @L where len(Label) > 100
insert @P select distinct 'RuleLines', l.RowNo, concat(N'{', t.Tok, N'} is not ', case t.Kind when 'R' then N'a rule key.' else N'an item key.' end), 'Error'
from   @L l
cross  apply (select Tok = substring(s.value, 1, iif(charindex('}', s.value) > 1, charindex('}', s.value) - 1, 0)), Kind = upper(left(s.value, 1)), Ref = upper(substring(s.value, 3, iif(charindex('}', s.value) > 3, charindex('}', s.value) - 3, 0)))
              from string_split(concat(l.FieldRef, ' ', l.ValueRef), '{') s where (s.value like 'R:%}%' or s.value like 'A:%}%')) t
where  (t.Kind = 'R' and not exists (select 1 from @R x where x.K = t.Ref)) or (t.Kind = 'A' and not exists (select 1 from @D d where d.K = t.Ref))
insert @P select 'RuleLines', RowNo, N'The field is written {R:key} (a rule), {A:key} (an item) or {S:MAXRISK} (a score rule: the highest risk of the file''s rows).', 'Error'
from   @L where FieldRef is not null and FieldRef not like '{[RA]:%}' and upper(FieldRef) not in ('{S:MAXRISK}', '{S:PASSEDPCT}')

---------------------------------------------------------------------------------------------- CHECK: the problems, then what it would make
if @inCmd = 'CHECK' or exists (select 1 from @P where Severity = 'Error') BEGIN
    if @inCmd = 'IMPORT' BEGIN
        declare @Errs int = (select count(*) from @P where Severity = 'Error')
        raiserror('The template has %d problem(s) to put right first: check it again to see them.', 16, 1, @Errs)
        return 1
    END
    select Sheet, RowNo, Problem, Severity from (
        select Sheet, RowNo, Problem, Severity, o = case Severity when 'Error' then 1 else 2 end,
               s = case Sheet when 'Playbook' then 1 when 'Questions' then 2 when 'Answers' then 3 when 'Items' then 4 when 'Dimensions' then 5 when 'Rules' then 6 else 7 end
        from @P
        union all select 'Playbook', null, concat(N'Name: ', @Name), 'Info', 3, 0
        union all select 'Questions', null, concat((select count(*) from @Q), N' question(s) in ', (select count(distinct isnull(Sec, '')) from @Q), N' section(s)'), 'Info', 3, 1
        union all select 'Answers', null, concat((select count(*) from @A), N' answer(s)'), 'Info', 3, 2
        union all select 'Items', null, concat((select count(*) from @D), N' item(s) (data points)'), 'Info', 3, 3
        union all select 'Dimensions', null, concat((select count(*) from @M), N' dimension(s)'), 'Info', 3, 4
        union all select 'Rules', null, concat((select count(*) from @R), N' rule(s), ', (select count(*) from @L), N' rule line(s)'), 'Info', 3, 5
    ) x order by o, s, RowNo
    return 0
END

---------------------------------------------------------------------------------------------- IMPORT: write it in one go
-- the order: as given (a whole number), otherwise 10, 20, 30 ... in the sheet's order
update q set OrdN = isnull(try_cast(q.Ord as int), x.n * 10) from @Q q join (select RowNo, n = row_number() over (order by RowNo) from @Q) x on x.RowNo = q.RowNo
update a set Seq = isnull(try_cast(a.Ord as int), x.n * 10) from @A a join (select RowNo, n = row_number() over (partition by QK order by RowNo) from @A) x on x.RowNo = a.RowNo
update d set Seq = isnull(try_cast(d.Ord as int), x.n * 10) from @D d join (select RowNo, n = row_number() over (partition by QK, AK order by RowNo) from @D) x on x.RowNo = d.RowNo
update m set Seq = isnull(try_cast(m.Ord as int), x.n * 10) from @M m join (select RowNo, n = row_number() over (order by RowNo) from @M) x on x.RowNo = m.RowNo
update r set Seq = isnull(try_cast(r.Ord as int), x.n * 10) from @R r join (select RowNo, n = row_number() over (order by RowNo) from @R) x on x.RowNo = r.RowNo
update l set Seq = isnull(try_cast(l.Ord as int), x.n * 10) from @L l join (select RowNo, n = row_number() over (partition by RK order by RowNo) from @L) x on x.RowNo = l.RowNo

BEGIN TRAN
insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor,
       PublishStatusID, PublisherOrganisationsID, Price, Currency, PlaybookKind, RunMode, Created, CreatedBy)
values (@Active, @Org, @Lib, @Name, @Desc, @Summary, @Std, @StdVer, 1, 0, {[SchemaName]}.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Kind, @RunMode, @Now, @inBy)
select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where OrganisationsID = @Org and LevelID = @Lib and ShortName = @Name order by ID desc

insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal,
       Question, Guidance, RequirementBasisID, RequirementText, WhyItMatters, Weighting, ImpactID, RiskStatement, CommentRequired, ResponsibleGroup, AccountableGroup,
       ConsultedGroup, InformedGroup, IsIncluded, ChangedInVersion, QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts, Created, CreatedBy)
select @Active, @Org, @New, q.K, q.Sec, q.OrdN, q.Num, q.Title, isnull(q.Formal, q.Plain), q.Plain, q.Guidance, {[SchemaName]}.KW('RequirementBasis', q.Basis),
       left(q.ReqText, 1000), left(q.Why, 1000), isnull(try_cast(q.W as decimal(8,2)), 1), {[SchemaName]}.KW('Impact', q.Impact), left(q.RiskStmt, 500),
       isnull((select b from @Yes y where y.v = upper(q.CmtReq)), 0), q.R, q.A, q.C, q.I, 1, '1.0', q.QType, q.DimKey,
       (select b from @Yes y where y.v = upper(q.IsReq)), (select b from @Yes y where y.v = upper(q.PageBreak)), left(q.ShowWhen, 1000), try_cast(q.MaxAtt as int), @Now, @inBy
from   @Q q order by q.OrdN, q.RowNo

insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Description,
       Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, NextStepKey, SelectWhen, Band, Feedback, Advice, Created, CreatedBy)
select @Active, @Org, @New, nq.Playbooks_QuestionsID, a.K, a.Seq, isnull(a.Formal, a.Plain), a.Plain, a.Descr, try_cast(a.Score as decimal(8,2)),
       {[SchemaName]}.KW('RiskLevel', a.Risk), isnull((select b from @Yes y where y.v = upper(a.CmtReq)), 0), 1, '1.0', a.NextK, a.SelectWhen, a.Band,
       left(a.Feedback, 2000), left(a.Advice, 2000), @Now, @inBy
from   @A a join {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @New and nq.QuestionKey = a.QK
order  by nq.DisplayOrder, a.Seq

insert into {[SchemaName]}.Playbooks_AnswerData (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswersID, DataKey, DataOrder, Prompt, Name, ResponseTypeID, IsRequired,
       HelpText, LinkUrl, Options, DataSetKind, IsIncluded, ChangedInVersion, Created, CreatedBy)
select @Active, @Org, @New, na.Playbooks_AnswersID, d.K, d.Seq, d.Prompt, d.Name, {[SchemaName]}.KW('ResponseType', d.RType),
       isnull((select b from @Yes y where y.v = upper(d.IsReq)), 0), left(d.Help, 1000), left(d.Url, 1000), d.Opts, d.SetKind, 1, '1.0', @Now, @inBy
from   @D d
join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @New and nq.QuestionKey = d.QK
join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID and na.AnswerKey = d.AK
order  by nq.DisplayOrder, na.AnswerOrder, d.Seq

insert into {[SchemaName]}.Playbooks_Dimensions (StatusID, OrganisationsID, PlaybooksID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description, Guidance,
       ScoreFormula, MaxScore, Bands, Colour, IsIncluded, ChangedInVersion, Created, CreatedBy)
select @Active, @Org, @New, m.K, m.DSet, m.Name, m.Short, m.Seq, m.Descr, m.Guidance, m.Formula, try_cast(m.MaxScore as decimal(8,2)), m.Bands, upper(m.Colour), 1, '1.0', @Now, @inBy
from   @M m order by m.Seq

insert into {[SchemaName]}.Playbooks_Rules (StatusID, OrganisationsID, PlaybooksID, Playbooks_AnswerDataID, RuleKey, RuleOrder, RuleKindID, Name, Description, RequirementID,
       AllowEmpty, ResultTypeID, MaxLength, ModeID, Expression, KeyFields, ActionID, Score, RiskLevelID, RiskValue, Message, IsIncluded, IsMandatory, IsPersonalData,
       ChangedInVersion, Created, CreatedBy)
select @Active, @Org, @New, nd.Playbooks_AnswerDataID, r.K, r.Seq, {[SchemaName]}.KW('RuleKind', r.Kind), r.Name, r.Descr, {[SchemaName]}.KW('FieldRequirement', r.Req),
       isnull((select b from @Yes y where y.v = upper(r.AllowEmpty)), 0), {[SchemaName]}.KW('ResultType', r.RType), try_cast(r.MaxLen as int),
       {[SchemaName]}.KW('RuleMode', case when r.Expr is not null then 'Advanced' else 'Simple' end), r.Expr, r.KeyFields, {[SchemaName]}.KW('RuleAction', r.Act),
       try_cast(r.Score as decimal(8,2)), {[SchemaName]}.KW('RiskLevel', r.Risk), try_cast(r.RiskValue as int), r.Msg, 1,
       isnull((select b from @Yes y where y.v = upper(r.IsMand)), 0), isnull((select b from @Yes y where y.v = upper(r.IsPersonal)), 0), '1.0', @Now, @inBy
from   @R r
join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @New and nq.QuestionKey = r.QK
join   {[SchemaName]}.Playbooks_Answers na on na.Playbooks_QuestionsID = nq.Playbooks_QuestionsID and na.AnswerKey = r.AK
join   {[SchemaName]}.Playbooks_AnswerData nd on nd.Playbooks_AnswersID = na.Playbooks_AnswersID and nd.DataKey = r.DK
order  by r.Seq

insert into {[SchemaName]}.Playbooks_RuleLines (StatusID, OrganisationsID, PlaybooksID, Playbooks_RulesID, LineOrder, FieldRef, OperatorID, Value1, Value2, ValueRef,
       ResultLabel, Score, RiskLevelID, RiskValue, ChangedInVersion, Created, CreatedBy)
select @Active, @Org, @New, nr.Playbooks_RulesID, l.Seq, l.FieldRef, {[SchemaName]}.KW('Comparison', l.Op), left(l.V1, 500), left(l.V2, 500), l.ValueRef,
       l.Label, try_cast(l.Score as decimal(8,2)), {[SchemaName]}.KW('RiskLevel', l.Risk), try_cast(l.RiskValue as int), '1.0', @Now, @inBy
from   @L l join {[SchemaName]}.Playbooks_Rules nr on nr.PlaybooksID = @New and nr.RuleKey = l.RK
order  by l.RK, l.Seq

-- everything matched up (the keys were checked above, so this only fails on something unforeseen)
if (select count(*) from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @New) <> (select count(*) from @Q)
   or (select count(*) from {[SchemaName]}.Playbooks_Answers where PlaybooksID = @New) <> (select count(*) from @A)
   or (select count(*) from {[SchemaName]}.Playbooks_AnswerData where PlaybooksID = @New) <> (select count(*) from @D)
   or (select count(*) from {[SchemaName]}.Playbooks_Rules where PlaybooksID = @New) <> (select count(*) from @R)
   or (select count(*) from {[SchemaName]}.Playbooks_RuleLines where PlaybooksID = @New) <> (select count(*) from @L)
BEGIN ROLLBACK; raiserror('Something in the template did not match up: nothing was written.', 16, 1); return 1; END

set @Msg = concat(N'Version 1.0 imported from the Excel playbook template: ', (select count(*) from @Q), N' questions, ', (select count(*) from @A), N' answers, ',
                  (select count(*) from @D), N' items, ', (select count(*) from @M), N' dimensions, ', (select count(*) from @R), N' rules.')
exec {[SchemaName]}.Notes_Log 'Playbooks', @New, @Msg, null, @inBy
COMMIT
select PlaybooksID = @New
return 0
