-- Code: Procedure  Form_Design  v1.1  The forms builder: a course or form's questions, options and dimensions, and its workbooks kept up to date
CREATE OR ALTER PROCEDURE {[SchemaName]}.Form_Design (
        @inCmd          varchar(20),                -- see Purpose
        @inPlaybookID   nvarchar(20)   = null,      -- the Library playbook (the design); NEWFORM: none
        @inQuestionID   nvarchar(20)   = null,      -- QUESTIONSAVE (none = a new question), QUESTIONDELETE, OPTIONSAVE (a new option: its question)
        @inAnswerID     nvarchar(20)   = null,      -- OPTIONSAVE (none = a new option), OPTIONDELETE
        @inAfterID      nvarchar(20)   = null,      -- QUESTIONSAVE, a new question: put it after this one (none = at the end)
        @inKey          varchar(40)    = null,      -- DIMENSIONSAVE (none = a new dimension), DIMENSIONDELETE
        @inValues       nvarchar(max)  = null,      -- the fields, as JSON (see each command)
        @inOrder        nvarchar(max)  = null,      -- QUESTIONORDER, OPTIONORDER, DIMENSIONORDER: the IDs (or keys) in order, separated by |
        @inOrg          nvarchar(20)   = null,      -- NEWFORM outside the portal: the organisation
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : the forms builder (QwikWins stage 3, docs/qwikwins-journeys-design.md): a course or form is designed in the
--[          Library and changed here, field by field, without scripts (Rab, 3 Dec 2026: "go with the forms builder").
--[    NEWFORM         a new Library playbook that people take one by one: {"Name","Summary","Description","Kind"}
--[    SETTINGS        its name, summary, description and kind (Form | Course | Check)
--[    QUESTIONSAVE    a question, new or changed: {"SectionName","QuestionNumber","Title","QuestionFormal","Question","Guidance",
--[                    "QuestionType","DimensionKey","IsRequired","PageBreak","ShowWhen","MaxAttempts"}. A new Likert question
--[                    gets the five usual options; a new Choice, MultiChoice or Ranking question two to start from
--[    QUESTIONDELETE  a question and its options
--[    QUESTIONORDER   the questions in a new order (DisplayOrder 10, 20, 30 ...)
--[    OPTIONSAVE      an option, new or changed: {"AnswerFormal","Answer","Score","Band","Description","Feedback","Advice","NextStepKey"}
--[    OPTIONDELETE    an option
--[    OPTIONORDER     a question's options in a new order
--[    DIMENSIONSAVE   a dimension (e.g. a blocker), new or changed: {"Name","ShortName","DimensionSet","Description","Guidance",
--[                    "ScoreFormula","MaxScore","Bands","Colour"}; its formula is checked first (FORMULACHECK)
--[    DIMENSIONDELETE refused while a question counts towards it or a formula uses it
--[    DIMENSIONORDER  the dimensions in a new order (by key)
--[    FORMULACHECK    {"Formula"}: Problem (empty when it is fine), and the references it uses. A formula is arithmetic over
--[                    {SUM} {AVG} {MIN} {MAX} {COUNT} {RANKn} {Q:key} {Q:key#n} {D:key} {DSUM:set} {DAVG:set} {DMIN:set} {DMAX:set}
--[                    {DCOUNT:set}, as Session_Manage works it out
--[    LISTWORKBOOKS   the workbooks made from it, with their sessions
--[    UPDATEWORKBOOKS the workbooks made from it (people take one by one) brought up to date with the design, matched by key:
--[                    wording, types, options, scores and dimensions changed; new ones added; ones taken out of the design
--[                    switched off (IsIncluded 0), never deleted, so answers given and results worked out are kept
--[          Only a Library playbook of the caller's organisation that is not read-only (not submitted, not retired) can
--[          change. Each change stamps ChangedInVersion with the playbook's version.
--[    SUMMARYSAVE     a summary (1.1, the chart designer), new or changed: {"Name","Audience":"Personal|Cohort","IsDefault","Layout":[items]};
--[                    the default for its audience is the one shown (one per audience)
--[    SUMMARYDELETE   a summary
--[1.0              03/12/26    Rab / Claude    Initial release (QwikWins stage 3)
--[1.1              03/12/26    Rab / Claude    summaries (QwikWins stage 4, the chart designer); UPDATEWORKBOOKS copies them too
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @ReadOnly bit, @Status varchar(30), @Ver varchar(10), @Now datetime = getdate(),
        @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'), @Msg nvarchar(1000), @New nvarchar(20), @n int
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('NEWFORM', 'SETTINGS', 'QUESTIONSAVE', 'QUESTIONDELETE', 'QUESTIONORDER', 'OPTIONSAVE', 'OPTIONDELETE', 'OPTIONORDER',
                  'DIMENSIONSAVE', 'DIMENSIONDELETE', 'DIMENSIONORDER', 'FORMULACHECK', 'LISTWORKBOOKS', 'UPDATEWORKBOOKS', 'SUMMARYSAVE', 'SUMMARYDELETE')
BEGIN raiserror('Unknown command %s.', 16, 1, @inCmd); return 1; END

---------------------------------------------------------------------------------------------- NEWFORM
if @inCmd = 'NEWFORM' BEGIN
    set @Org = case when {[SchemaName]}.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)) else @inOrg end
    declare @SecNew varchar(400) = {[SchemaName]}.Session_Check('Form_Design', @inCmd, @Org, null)
    if @SecNew is not null BEGIN raiserror('%s', 16, 1, @SecNew); return 1; END
    declare @Name nvarchar(80) = nullif(trim(json_value(@inValues, '$.Name')), ''), @Kind varchar(20) = isnull(nullif(json_value(@inValues, '$.Kind'), ''), 'Form')
    if @Name is null BEGIN raiserror('Give it a name.', 16, 1); return 1; END
    if @Kind not in ('Form', 'Course', 'Check') BEGIN raiserror('A form, a course or a knowledge check.', 16, 1); return 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @Org and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') and ShortName = @Name)
    BEGIN raiserror('There is already a playbook called "%s" in your Library.', 16, 1, @Name); return 1; END
    BEGIN TRAN
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, VersionMajor, VersionMinor,
           PublishStatusID, PublisherOrganisationsID, Price, Currency, PlaybookKind, RunMode, Created, CreatedBy)
    values (@Active, @Org, {[SchemaName]}.KW('PlaybookLevel', 'Library'), @Name, nullif(trim(json_value(@inValues, '$.Description')), ''),
            nullif(trim(json_value(@inValues, '$.Summary')), ''), @Kind, 1, 0, {[SchemaName]}.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', @Kind, 'PerPerson', @Now, @inBy)
    select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where OrganisationsID = @Org and ShortName = @Name and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') order by ID desc
    exec {[SchemaName]}.Notes_Log 'Playbooks', @New, N'Created in the forms builder.', null, @inBy
    COMMIT
    select PlaybooksID = @New
    return 0
END

---------------------------------------------------------------------------------------------- the playbook, and may it change?
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @ReadOnly = IsReadOnly, @Status = {[SchemaName]}.KWName(PublishStatusID),
       @Ver = concat(VersionMajor, '.', VersionMinor)
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Form_Design', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if @inCmd not in ('FORMULACHECK', 'LISTWORKBOOKS') and (@Level <> 'Library' or @ReadOnly = 1 or @Status in ('Retired', 'Submitted'))
BEGIN raiserror('Only a Library playbook that is not read-only can be changed (make a new version of it first).', 16, 1); return 1; END

BEGIN TRY
---------------------------------------------------------------------------------------------- SETTINGS
if @inCmd = 'SETTINGS' BEGIN
    declare @SName nvarchar(80) = nullif(trim(json_value(@inValues, '$.Name')), ''), @SKind varchar(20) = nullif(json_value(@inValues, '$.Kind'), '')
    if @SName is null throw 50000, N'Give it a name.', 1
    if @SKind is not null and @SKind not in ('Form', 'Course', 'Check') throw 50000, N'A form, a course or a knowledge check.', 1
    -- a new name: not one another Library playbook has, and not while other versions share the old one (they are found by it)
    declare @OldName nvarchar(80) = (select ShortName from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID)
    if @SName <> @OldName BEGIN
        if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @Org and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') and ShortName = @SName)
            throw 50000, N'There is already a playbook with that name in your Library.', 1
        if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @Org and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library')
                   and ShortName = @OldName and PlaybooksID <> @inPlaybookID)
            throw 50000, N'Other versions share its name, so it cannot be renamed here.', 1
    END
    update {[SchemaName]}.Playbooks
    set    ShortName = @SName, Summary = nullif(trim(json_value(@inValues, '$.Summary')), ''), Description = nullif(trim(json_value(@inValues, '$.Description')), ''),
           PlaybookKind = isnull(@SKind, PlaybookKind), Modified = @Now, ModifiedBy = @inBy
    where  PlaybooksID = @inPlaybookID
    select PlaybooksID = @inPlaybookID
    return 0
END

---------------------------------------------------------------------------------------------- questions
if @inCmd = 'QUESTIONSAVE' BEGIN
    declare @Q table (SectionName nvarchar(100), QuestionNumber varchar(20), Title nvarchar(200), QuestionFormal nvarchar(1000), Question nvarchar(1000),
                      Guidance nvarchar(max), QuestionType varchar(20), DimensionKey varchar(40), IsRequired bit, PageBreak bit, ShowWhen nvarchar(1000), MaxAttempts int)
    insert @Q select nullif(trim(SectionName), ''), nullif(trim(QuestionNumber), ''), nullif(trim(Title), ''), nullif(trim(QuestionFormal), ''), nullif(trim(Question), ''),
                     nullif(trim(Guidance), ''), isnull(nullif(QuestionType, ''), 'Choice'), nullif(DimensionKey, ''), isnull(IsRequired, 0), isnull(PageBreak, 0),
                     nullif(trim(ShowWhen), ''), MaxAttempts
    from openjson(@inValues) with (SectionName nvarchar(100), QuestionNumber varchar(20), Title nvarchar(200), QuestionFormal nvarchar(1000), Question nvarchar(1000),
                                   Guidance nvarchar(max), QuestionType varchar(20), DimensionKey varchar(40), IsRequired bit, PageBreak bit, ShowWhen nvarchar(1000), MaxAttempts int)
    if not exists (select 1 from @Q) throw 50000, N'Nothing to save.', 1
    if exists (select 1 from @Q where QuestionFormal is null) throw 50000, N'Write the question (or, for information, the text to show).', 1
    if exists (select 1 from @Q where QuestionType not in ('Choice', 'MultiChoice', 'Ranking', 'Likert', 'Rating', 'Text', 'LongText', 'Number', 'Date', 'Email', 'Info', 'Content'))
        throw 50000, N'That is not a question type the builder knows.', 1
    if exists (select 1 from @Q q where q.DimensionKey is not null and not exists (select 1 from {[SchemaName]}.Playbooks_Dimensions d
                                                                                  where d.PlaybooksID = @inPlaybookID and d.DimensionKey = q.DimensionKey))
        throw 50000, N'That dimension is not one of this playbook''s.', 1
    BEGIN TRAN
    if @inQuestionID is null BEGIN
        declare @QKey varchar(40) = concat('Q', isnull((select max(try_cast(substring(QuestionKey, 2, 10) as int)) from {[SchemaName]}.Playbooks_Questions
                                                        where PlaybooksID = @inPlaybookID and QuestionKey like 'Q[0-9]%'), 0) + 1)
        while exists (select 1 from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and QuestionKey = @QKey) set @QKey = concat(@QKey, 'x')
        declare @After int = (select DisplayOrder from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inAfterID and PlaybooksID = @inPlaybookID)
        insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal,
               Question, Guidance, Weighting, IsIncluded, ChangedInVersion, QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts, Created, CreatedBy)
        select @Active, @Org, @inPlaybookID, @QKey,
               coalesce(q.SectionName, (select top 1 SectionName from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID
                                        and (@After is null or DisplayOrder <= @After) order by DisplayOrder desc)),
               coalesce(@After + 5, (select max(DisplayOrder) from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID) + 10, 10),
               q.QuestionNumber, q.Title, q.QuestionFormal, q.Question, q.Guidance, 1, 1, @Ver, q.QuestionType, q.DimensionKey, q.IsRequired, q.PageBreak, q.ShowWhen,
               q.MaxAttempts, @Now, @inBy
        from   @Q q
        select @inQuestionID = Playbooks_QuestionsID from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and QuestionKey = @QKey
        -- options to start from
        declare @T varchar(20) = (select QuestionType from @Q)
        if @T in ('Likert', 'Choice', 'MultiChoice', 'Ranking')
            insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Score,
                   IsIncluded, ChangedInVersion, Created, CreatedBy)
            select @Active, @Org, @inPlaybookID, @inQuestionID, concat('O', o.Ord), o.Ord, o.Txt, o.Score, 1, @Ver, @Now, @inBy
            from  (values (10, N'Strongly disagree', 1, 1), (20, N'Disagree', 2, 1), (30, N'Neither agree nor disagree', 3, 1), (40, N'Agree', 4, 1), (50, N'Strongly agree', 5, 1),
                          (10, N'Option 1', null, 0), (20, N'Option 2', null, 0)) o (Ord, Txt, Score, IsLikert)
            where  o.IsLikert = case when @T = 'Likert' then 1 else 0 end
        -- the orders again: 10, 20, 30 ...
        update q set DisplayOrder = x.Seq * 10
        from   {[SchemaName]}.Playbooks_Questions q
        join  (select Playbooks_QuestionsID, Seq = row_number() over (order by DisplayOrder, ID) from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID) x
               on x.Playbooks_QuestionsID = q.Playbooks_QuestionsID
    END
    else BEGIN
        if not exists (select 1 from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID and PlaybooksID = @inPlaybookID)
            throw 50000, N'That question is not in this playbook.', 1
        update t
        set    SectionName = q.SectionName, QuestionNumber = q.QuestionNumber, Title = q.Title, QuestionFormal = q.QuestionFormal, Question = q.Question,
               Guidance = q.Guidance, QuestionType = q.QuestionType, DimensionKey = q.DimensionKey, IsRequired = q.IsRequired, PageBreak = q.PageBreak,
               ShowWhen = q.ShowWhen, MaxAttempts = q.MaxAttempts, ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Playbooks_Questions t cross join @Q q
        where  t.Playbooks_QuestionsID = @inQuestionID
    END
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select Playbooks_QuestionsID = @inQuestionID
    return 0
END

if @inCmd = 'QUESTIONDELETE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID and PlaybooksID = @inPlaybookID)
        throw 50000, N'That question is not in this playbook.', 1
    if exists (select 1 from {[SchemaName]}.Playbooks_Rules r join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
               join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID where a.Playbooks_QuestionsID = @inQuestionID)
        throw 50000, N'This question has uploads with rules: it is not one the forms builder can delete.', 1
    BEGIN TRAN
    delete d from {[SchemaName]}.Playbooks_AnswerData d join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
    where a.Playbooks_QuestionsID = @inQuestionID
    delete {[SchemaName]}.Playbooks_Answers where Playbooks_QuestionsID = @inQuestionID
    delete {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select Deleted = cast(1 as bit)
    return 0
END

if @inCmd in ('QUESTIONORDER', 'OPTIONORDER', 'DIMENSIONORDER') BEGIN
    declare @O table (Seq int identity primary key, ID nvarchar(40))
    insert @O (ID) select trim(value) from string_split(isnull(@inOrder, ''), '|') where trim(value) <> ''
    BEGIN TRAN
    if @inCmd = 'QUESTIONORDER'
        update q set DisplayOrder = o.Seq * 10, ChangedInVersion = case when q.DisplayOrder <> o.Seq * 10 then @Ver else q.ChangedInVersion end
        from {[SchemaName]}.Playbooks_Questions q join @O o on o.ID = q.Playbooks_QuestionsID where q.PlaybooksID = @inPlaybookID
    else if @inCmd = 'OPTIONORDER'
        update a set AnswerOrder = o.Seq * 10, ChangedInVersion = case when a.AnswerOrder <> o.Seq * 10 then @Ver else a.ChangedInVersion end
        from {[SchemaName]}.Playbooks_Answers a join @O o on o.ID = a.Playbooks_AnswersID where a.PlaybooksID = @inPlaybookID
    else
        update d set DisplayOrder = o.Seq * 10
        from {[SchemaName]}.Playbooks_Dimensions d join @O o on o.ID = d.DimensionKey where d.PlaybooksID = @inPlaybookID
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select Saved = cast(1 as bit)
    return 0
END

---------------------------------------------------------------------------------------------- options
if @inCmd = 'OPTIONSAVE' BEGIN
    declare @A table (AnswerFormal nvarchar(500), Answer nvarchar(500), Score decimal(8,2), Band nvarchar(50), Description nvarchar(1000), Feedback nvarchar(2000),
                      Advice nvarchar(2000), NextStepKey varchar(40))
    insert @A select nullif(trim(AnswerFormal), ''), nullif(trim(Answer), ''), Score, nullif(trim(Band), ''), nullif(trim(Description), ''), nullif(trim(Feedback), ''),
                     nullif(trim(Advice), ''), nullif(trim(NextStepKey), '')
    from openjson(@inValues) with (AnswerFormal nvarchar(500), Answer nvarchar(500), Score decimal(8,2), Band nvarchar(50), Description nvarchar(1000),
                                   Feedback nvarchar(2000), Advice nvarchar(2000), NextStepKey varchar(40))
    if exists (select 1 from @A where AnswerFormal is null) or not exists (select 1 from @A) throw 50000, N'Write the option.', 1
    BEGIN TRAN
    if @inAnswerID is null BEGIN
        if not exists (select 1 from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inQuestionID and PlaybooksID = @inPlaybookID)
            throw 50000, N'That question is not in this playbook.', 1
        declare @AKey varchar(40) = concat('O', isnull((select max(try_cast(substring(AnswerKey, 2, 10) as int)) from {[SchemaName]}.Playbooks_Answers
                                                        where Playbooks_QuestionsID = @inQuestionID and AnswerKey like 'O[0-9]%'), 0) + 10)
        insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Description,
               Score, IsIncluded, ChangedInVersion, NextStepKey, Band, Feedback, Advice, Created, CreatedBy)
        select @Active, @Org, @inPlaybookID, @inQuestionID, @AKey,
               isnull((select max(AnswerOrder) from {[SchemaName]}.Playbooks_Answers where Playbooks_QuestionsID = @inQuestionID), 0) + 10,
               a.AnswerFormal, a.Answer, a.Description, a.Score, 1, @Ver, a.NextStepKey, a.Band, a.Feedback, a.Advice, @Now, @inBy
        from   @A a
        select @inAnswerID = Playbooks_AnswersID from {[SchemaName]}.Playbooks_Answers where Playbooks_QuestionsID = @inQuestionID and AnswerKey = @AKey
    END
    else BEGIN
        if not exists (select 1 from {[SchemaName]}.Playbooks_Answers where Playbooks_AnswersID = @inAnswerID and PlaybooksID = @inPlaybookID)
            throw 50000, N'That option is not in this playbook.', 1
        update t
        set    AnswerFormal = a.AnswerFormal, Answer = a.Answer, Description = a.Description, Score = a.Score, Band = a.Band, Feedback = a.Feedback,
               Advice = a.Advice, NextStepKey = a.NextStepKey, ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Playbooks_Answers t cross join @A a
        where  t.Playbooks_AnswersID = @inAnswerID
    END
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select Playbooks_AnswersID = @inAnswerID
    return 0
END

if @inCmd = 'OPTIONDELETE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks_Answers where Playbooks_AnswersID = @inAnswerID and PlaybooksID = @inPlaybookID)
        throw 50000, N'That option is not in this playbook.', 1
    if exists (select 1 from {[SchemaName]}.Playbooks_Rules r join {[SchemaName]}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
               where d.Playbooks_AnswersID = @inAnswerID)
        throw 50000, N'This option has uploads with rules: it is not one the forms builder can delete.', 1
    BEGIN TRAN
    delete {[SchemaName]}.Playbooks_AnswerData where Playbooks_AnswersID = @inAnswerID
    delete {[SchemaName]}.Playbooks_Answers where Playbooks_AnswersID = @inAnswerID
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select Deleted = cast(1 as bit)
    return 0
END

---------------------------------------------------------------------------------------------- formulas (as Session_Manage reads them)
if @inCmd in ('FORMULACHECK', 'DIMENSIONSAVE') BEGIN
    declare @F nvarchar(max) = nullif(trim(case when @inCmd = 'FORMULACHECK' then json_value(@inValues, '$.Formula') else json_value(@inValues, '$.ScoreFormula') end), ''),
            @Chk nvarchar(max), @Tok nvarchar(200), @Agg varchar(10), @Arg nvarchar(150), @Ok bit, @Words varchar(400), @Problem nvarchar(400), @Refs nvarchar(max) = N'',
            @sql nvarchar(max), @v decimal(19,4)
    if @F is not null BEGIN
        set @Chk = @F
        while @Problem is null and charindex('{', @Chk) > 0 BEGIN
            if charindex('}', @Chk, charindex('{', @Chk)) = 0 BEGIN set @Problem = N'A { has no closing }.'; break; END
            set @Tok = substring(@Chk, charindex('{', @Chk) + 1, charindex('}', @Chk, charindex('{', @Chk)) - charindex('{', @Chk) - 1)
            select @Agg = upper(@Tok), @Arg = null, @Ok = 0
            if charindex(':', @Tok) > 0 select @Agg = upper(left(@Tok, charindex(':', @Tok) - 1)), @Arg = substring(@Tok, charindex(':', @Tok) + 1, 150)
            if @Arg is null and (@Agg in ('SUM', 'AVG', 'MIN', 'MAX', 'COUNT') or (@Agg like 'RANK[0-9]%' and try_cast(substring(@Agg, 5, 3) as int) is not null)) set @Ok = 1
            else if @Agg = 'Q' and exists (select 1 from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID
                                           and QuestionKey = case when charindex('#', @Arg) > 0 then left(@Arg, charindex('#', @Arg) - 1) else @Arg end)
                    and (charindex('#', @Arg) = 0 or try_cast(substring(@Arg, charindex('#', @Arg) + 1, 5) as int) is not null) set @Ok = 1
            else if @Agg = 'D' and exists (select 1 from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionKey = @Arg) set @Ok = 1
            else if @Agg in ('DSUM', 'DAVG', 'DMIN', 'DMAX', 'DCOUNT') and exists (select 1 from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionSet = @Arg) set @Ok = 1
            if @Ok = 0 set @Problem = concat(N'{', @Tok, N'} is not something a score formula can use here.')
            else select @Refs = concat(@Refs, case when @Refs = '' then '' else ' ' end, '{', @Tok, '}'), @Chk = replace(@Chk, concat('{', @Tok, '}'), '2')
        END
        if @Problem is null BEGIN
            select @Words = 'coalesce,greatest,ceiling,isnull,nullif,round,floor,power,least,sqrt,case,when,then,else,null,abs,iif,end,and,not,or,', @sql = lower(@Chk)
            while len(@Words) > 0 select @sql = replace(@sql, left(@Words, charindex(',', @Words) - 1), ' '), @Words = substring(@Words, charindex(',', @Words) + 1, 400)
            if patindex('%[^0-9.+*/()<>=, -]%', @sql) > 0 set @Problem = N'A formula may only use numbers, + - * / ( ), comparisons, round, abs, iif ... and the references in {}.'
        END
        if @Problem is null BEGIN
            set @sql = concat(N'select @v = cast((', @Chk, N') as decimal(19,4))')
            set xact_abort off
            BEGIN TRY exec sp_executesql @sql, N'@v decimal(19,4) output', @v = @v output END TRY
            BEGIN CATCH set @Problem = left(concat(N'The formula does not work out: ', error_message()), 400) END CATCH
            set xact_abort on
        END
    END
    if @inCmd = 'FORMULACHECK' BEGIN
        select Problem = @Problem, Refs = nullif(@Refs, ''), Formula = isnull(@F, '{AVG}')
        return 0
    END
    if @Problem is not null throw 50000, @Problem, 1
END

---------------------------------------------------------------------------------------------- dimensions
if @inCmd = 'DIMENSIONSAVE' BEGIN
    declare @D table (Name nvarchar(150), ShortName nvarchar(30), DimensionSet nvarchar(60), Description nvarchar(2000), Guidance nvarchar(2000),
                      ScoreFormula nvarchar(1000), MaxScore decimal(8,2), Bands nvarchar(500), Colour varchar(9))
    insert @D select nullif(trim(Name), ''), nullif(trim(ShortName), ''), nullif(trim(DimensionSet), ''), nullif(trim(Description), ''), nullif(trim(Guidance), ''),
                     nullif(trim(ScoreFormula), ''), MaxScore, nullif(trim(Bands), ''), nullif(trim(Colour), '')
    from openjson(@inValues) with (Name nvarchar(150), ShortName nvarchar(30), DimensionSet nvarchar(60), Description nvarchar(2000), Guidance nvarchar(2000),
                                   ScoreFormula nvarchar(1000), MaxScore decimal(8,2), Bands nvarchar(500), Colour varchar(9))
    if exists (select 1 from @D where Name is null) or not exists (select 1 from @D) throw 50000, N'Give it a name.', 1
    BEGIN TRAN
    if @inKey is null BEGIN
        set @inKey = concat('D', isnull((select max(try_cast(substring(DimensionKey, 2, 10) as int)) from {[SchemaName]}.Playbooks_Dimensions
                                         where PlaybooksID = @inPlaybookID and DimensionKey like 'D[0-9]%'), 0) + 1)
        insert into {[SchemaName]}.Playbooks_Dimensions (StatusID, OrganisationsID, PlaybooksID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description,
               Guidance, ScoreFormula, MaxScore, Bands, Colour, IsIncluded, ChangedInVersion, Created, CreatedBy)
        select @Active, @Org, @inPlaybookID, @inKey, d.DimensionSet, d.Name, d.ShortName,
               isnull((select max(DisplayOrder) from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID), 0) + 10,
               d.Description, d.Guidance, d.ScoreFormula, d.MaxScore, d.Bands, d.Colour, 1, @Ver, @Now, @inBy
        from   @D d
    END
    else BEGIN
        if not exists (select 1 from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionKey = @inKey)
            throw 50000, N'That dimension is not in this playbook.', 1
        update t
        set    Name = d.Name, ShortName = d.ShortName, DimensionSet = d.DimensionSet, Description = d.Description, Guidance = d.Guidance, ScoreFormula = d.ScoreFormula,
               MaxScore = d.MaxScore, Bands = d.Bands, Colour = d.Colour, ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Playbooks_Dimensions t cross join @D d
        where  t.PlaybooksID = @inPlaybookID and t.DimensionKey = @inKey
    END
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select DimensionKey = @inKey
    return 0
END

if @inCmd = 'DIMENSIONDELETE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionKey = @inKey)
        throw 50000, N'That dimension is not in this playbook.', 1
    select @n = count(*) from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and DimensionKey = @inKey
    if @n > 0 BEGIN set @Msg = concat(@n, N' question(s) count towards it: point them elsewhere first.'); throw 50000, @Msg, 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionKey <> @inKey
               and charindex(concat('{D:', @inKey, '}'), isnull(ScoreFormula, '')) > 0)
        throw 50000, N'Another dimension''s formula uses it: change that formula first.', 1
    delete {[SchemaName]}.Playbooks_Dimensions where PlaybooksID = @inPlaybookID and DimensionKey = @inKey
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    select Deleted = cast(1 as bit)
    return 0
END

---------------------------------------------------------------------------------------------- summaries (1.1)
if @inCmd = 'SUMMARYSAVE' BEGIN
    declare @SumName nvarchar(100) = nullif(trim(json_value(@inValues, '$.Name')), ''), @Aud varchar(20) = json_value(@inValues, '$.Audience'),
            @Def bit = isnull(try_cast(json_value(@inValues, '$.IsDefault') as bit), 0), @Layout nvarchar(max) = json_query(@inValues, '$.Layout')
    if @SumName is null throw 50000, N'Give the summary a name.', 1
    if isnull(@Aud, '') not in ('Personal', 'Cohort') throw 50000, N'A summary is for one person (Personal) or for everyone who took it (Cohort).', 1
    BEGIN TRAN
    if @inKey is null BEGIN
        set @inKey = concat('S', isnull((select max(try_cast(substring(SummaryKey, 2, 10) as int)) from {[SchemaName]}.Playbooks_Summaries
                                         where PlaybooksID = @inPlaybookID and SummaryKey like 'S[0-9]%'), 0) + 1)
        -- the first for its audience is its default
        if not exists (select 1 from {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inPlaybookID and Audience = @Aud and IsIncluded = 1) set @Def = 1
        insert into {[SchemaName]}.Playbooks_Summaries (StatusID, OrganisationsID, PlaybooksID, SummaryKey, Name, Audience, DisplayOrder, IsDefault, Layout, IsIncluded,
               ChangedInVersion, Created, CreatedBy)
        values (@Active, @Org, @inPlaybookID, @inKey, @SumName, @Aud,
                isnull((select max(DisplayOrder) from {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inPlaybookID), 0) + 10, @Def, @Layout, 1, @Ver, @Now, @inBy)
    END
    else BEGIN
        if not exists (select 1 from {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inPlaybookID and SummaryKey = @inKey)
            throw 50000, N'That summary is not in this playbook.', 1
        update {[SchemaName]}.Playbooks_Summaries
        set    Name = @SumName, Audience = @Aud, IsDefault = @Def, Layout = @Layout, ChangedInVersion = @Ver, Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @inPlaybookID and SummaryKey = @inKey
    END
    if @Def = 1
        update {[SchemaName]}.Playbooks_Summaries set IsDefault = 0, Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @inPlaybookID and Audience = @Aud and SummaryKey <> @inKey and IsDefault = 1
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    COMMIT
    select SummaryKey = @inKey
    return 0
END

if @inCmd = 'SUMMARYDELETE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inPlaybookID and SummaryKey = @inKey)
        throw 50000, N'That summary is not in this playbook.', 1
    delete {[SchemaName]}.Playbooks_Summaries where PlaybooksID = @inPlaybookID and SummaryKey = @inKey
    update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    select Deleted = cast(1 as bit)
    return 0
END

---------------------------------------------------------------------------------------------- the workbooks made from it
if @inCmd = 'LISTWORKBOOKS' BEGIN
    select w.PlaybooksID, Workbook = coalesce(nullif(w.Title, ''), w.ShortName), w.Created, w.RunMode,
           Sessions  = (select count(*) from {[SchemaName]}.Workbook_Sessions s where s.PlaybooksID = w.PlaybooksID),
           Submitted = (select count(*) from {[SchemaName]}.Workbook_Sessions s where s.PlaybooksID = w.PlaybooksID and s.SessionStatus in ('Submitted', 'Complete')),
           InProgress = (select count(*) from {[SchemaName]}.Workbook_Sessions s where s.PlaybooksID = w.PlaybooksID and s.SessionStatus = 'Started'),
           LastUpdated = w.Modified
    from   {[SchemaName]}.Playbooks w
    where  w.SourcePlaybooksID = @inPlaybookID and w.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook')
    order  by w.Created
    return 0
END

if @inCmd = 'UPDATEWORKBOOKS' BEGIN
    declare @Wb table (ID nvarchar(20) primary key, WOrg nvarchar(20))
    insert @Wb select PlaybooksID, OrganisationsID from {[SchemaName]}.Playbooks
    where  SourcePlaybooksID = @inPlaybookID and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') and RunMode = 'PerPerson'
    if not exists (select 1 from @Wb) throw 50000, N'No workbooks of people taking it one by one have been made from it yet.', 1
    BEGIN TRAN
    -- the playbook's own details
    update w set ShortName = l.ShortName, Summary = l.Summary, Description = l.Description, PlaybookKind = l.PlaybookKind, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks w join @Wb x on x.ID = w.PlaybooksID cross join {[SchemaName]}.Playbooks l where l.PlaybooksID = @inPlaybookID
    -- dimensions: changed, added, taken out
    update t set DimensionSet = d.DimensionSet, Name = d.Name, ShortName = d.ShortName, DisplayOrder = d.DisplayOrder, Description = d.Description, Guidance = d.Guidance,
                 ScoreFormula = d.ScoreFormula, MaxScore = d.MaxScore, Bands = d.Bands, Colour = d.Colour, IsIncluded = d.IsIncluded, ChangedInVersion = d.ChangedInVersion,
                 Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Dimensions t join @Wb x on x.ID = t.PlaybooksID
    join {[SchemaName]}.Playbooks_Dimensions d on d.PlaybooksID = @inPlaybookID and d.DimensionKey = t.DimensionKey
    insert into {[SchemaName]}.Playbooks_Dimensions (StatusID, OrganisationsID, PlaybooksID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description, Guidance,
           ScoreFormula, MaxScore, Bands, Colour, IsIncluded, ChangedInVersion, Created, CreatedBy)
    select @Active, x.WOrg, x.ID, d.DimensionKey, d.DimensionSet, d.Name, d.ShortName, d.DisplayOrder, d.Description, d.Guidance, d.ScoreFormula, d.MaxScore, d.Bands,
           d.Colour, d.IsIncluded, d.ChangedInVersion, @Now, @inBy
    from @Wb x cross join {[SchemaName]}.Playbooks_Dimensions d
    where d.PlaybooksID = @inPlaybookID and not exists (select 1 from {[SchemaName]}.Playbooks_Dimensions t where t.PlaybooksID = x.ID and t.DimensionKey = d.DimensionKey)
    update t set IsIncluded = 0, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Dimensions t join @Wb x on x.ID = t.PlaybooksID
    where t.IsIncluded = 1 and not exists (select 1 from {[SchemaName]}.Playbooks_Dimensions d where d.PlaybooksID = @inPlaybookID and d.DimensionKey = t.DimensionKey)
    -- questions
    update t set SectionName = q.SectionName, DisplayOrder = q.DisplayOrder, QuestionNumber = q.QuestionNumber, Title = q.Title, QuestionFormal = q.QuestionFormal,
                 Question = q.Question, Guidance = q.Guidance, QuestionType = q.QuestionType, DimensionKey = q.DimensionKey, IsRequired = q.IsRequired, PageBreak = q.PageBreak,
                 ShowWhen = q.ShowWhen, MaxAttempts = q.MaxAttempts, IsIncluded = q.IsIncluded, ChangedInVersion = q.ChangedInVersion, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Questions t join @Wb x on x.ID = t.PlaybooksID
    join {[SchemaName]}.Playbooks_Questions q on q.PlaybooksID = @inPlaybookID and q.QuestionKey = t.QuestionKey
    insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal,
           Question, Guidance, Weighting, IsIncluded, ChangedInVersion, QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts, Created, CreatedBy)
    select @Active, x.WOrg, x.ID, q.QuestionKey, q.SectionName, q.DisplayOrder, q.QuestionNumber, q.Title, q.QuestionFormal, q.Question, q.Guidance, q.Weighting,
           q.IsIncluded, q.ChangedInVersion, q.QuestionType, q.DimensionKey, q.IsRequired, q.PageBreak, q.ShowWhen, q.MaxAttempts, @Now, @inBy
    from @Wb x cross join {[SchemaName]}.Playbooks_Questions q
    where q.PlaybooksID = @inPlaybookID and not exists (select 1 from {[SchemaName]}.Playbooks_Questions t where t.PlaybooksID = x.ID and t.QuestionKey = q.QuestionKey)
    update t set IsIncluded = 0, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Questions t join @Wb x on x.ID = t.PlaybooksID
    where t.IsIncluded = 1 and not exists (select 1 from {[SchemaName]}.Playbooks_Questions q where q.PlaybooksID = @inPlaybookID and q.QuestionKey = t.QuestionKey)
    -- options, by question and option key
    update t set AnswerOrder = a.AnswerOrder, AnswerFormal = a.AnswerFormal, Answer = a.Answer, Description = a.Description, Score = a.Score, Band = a.Band,
                 Feedback = a.Feedback, Advice = a.Advice, NextStepKey = a.NextStepKey, SelectWhen = a.SelectWhen, IsIncluded = a.IsIncluded,
                 ChangedInVersion = a.ChangedInVersion, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Answers t join @Wb x on x.ID = t.PlaybooksID
    join {[SchemaName]}.Playbooks_Questions tq on tq.Playbooks_QuestionsID = t.Playbooks_QuestionsID
    join {[SchemaName]}.Playbooks_Questions lq on lq.PlaybooksID = @inPlaybookID and lq.QuestionKey = tq.QuestionKey
    join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_QuestionsID = lq.Playbooks_QuestionsID and a.AnswerKey = t.AnswerKey
    insert into {[SchemaName]}.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Answer, Description,
           Score, RiskLevelID, RequiresComment, IsIncluded, ChangedInVersion, NextStepKey, SelectWhen, Band, Feedback, Advice, Created, CreatedBy)
    select @Active, x.WOrg, x.ID, tq.Playbooks_QuestionsID, a.AnswerKey, a.AnswerOrder, a.AnswerFormal, a.Answer, a.Description, a.Score, a.RiskLevelID, a.RequiresComment,
           a.IsIncluded, a.ChangedInVersion, a.NextStepKey, a.SelectWhen, a.Band, a.Feedback, a.Advice, @Now, @inBy
    from @Wb x
    join {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = x.ID
    join {[SchemaName]}.Playbooks_Questions lq on lq.PlaybooksID = @inPlaybookID and lq.QuestionKey = tq.QuestionKey
    join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_QuestionsID = lq.Playbooks_QuestionsID
    where not exists (select 1 from {[SchemaName]}.Playbooks_Answers t where t.Playbooks_QuestionsID = tq.Playbooks_QuestionsID and t.AnswerKey = a.AnswerKey)
    update t set IsIncluded = 0, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Answers t join @Wb x on x.ID = t.PlaybooksID
    join {[SchemaName]}.Playbooks_Questions tq on tq.Playbooks_QuestionsID = t.Playbooks_QuestionsID
    where t.IsIncluded = 1 and not exists (select 1 from {[SchemaName]}.Playbooks_Questions lq
                                           join {[SchemaName]}.Playbooks_Answers a on a.Playbooks_QuestionsID = lq.Playbooks_QuestionsID
                                           where lq.PlaybooksID = @inPlaybookID and lq.QuestionKey = tq.QuestionKey and a.AnswerKey = t.AnswerKey)
    -- summaries (1.1): changed, added, taken out
    update t set Name = s.Name, Audience = s.Audience, DisplayOrder = s.DisplayOrder, IsDefault = s.IsDefault, Layout = s.Layout, IsIncluded = s.IsIncluded,
                 ChangedInVersion = s.ChangedInVersion, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Summaries t join @Wb x on x.ID = t.PlaybooksID
    join {[SchemaName]}.Playbooks_Summaries s on s.PlaybooksID = @inPlaybookID and s.SummaryKey = t.SummaryKey
    insert into {[SchemaName]}.Playbooks_Summaries (StatusID, OrganisationsID, PlaybooksID, SummaryKey, Name, Audience, DisplayOrder, IsDefault, Layout, IsIncluded,
           ChangedInVersion, Created, CreatedBy)
    select @Active, x.WOrg, x.ID, s.SummaryKey, s.Name, s.Audience, s.DisplayOrder, s.IsDefault, s.Layout, s.IsIncluded, s.ChangedInVersion, @Now, @inBy
    from @Wb x cross join {[SchemaName]}.Playbooks_Summaries s
    where s.PlaybooksID = @inPlaybookID and not exists (select 1 from {[SchemaName]}.Playbooks_Summaries t where t.PlaybooksID = x.ID and t.SummaryKey = s.SummaryKey)
    update t set IsIncluded = 0, IsDefault = 0, Modified = @Now, ModifiedBy = @inBy
    from {[SchemaName]}.Playbooks_Summaries t join @Wb x on x.ID = t.PlaybooksID
    where t.IsIncluded = 1 and not exists (select 1 from {[SchemaName]}.Playbooks_Summaries s where s.PlaybooksID = @inPlaybookID and s.SummaryKey = t.SummaryKey)
    declare @x nvarchar(20)
    declare w cursor local fast_forward for select ID from @Wb
    open w; fetch w into @x
    while @@fetch_status = 0 BEGIN
        exec {[SchemaName]}.Notes_Log 'Playbooks', @x, N'Brought up to date with its design in the forms builder.', null, @inBy
        fetch w into @x
    END
    close w; deallocate w
    set @Msg = concat(N'Its workbooks were brought up to date (', (select count(*) from @Wb), N').')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Msg, null, @inBy
    COMMIT
    select Workbooks = (select count(*) from @Wb)
    return 0
END
END TRY
BEGIN CATCH
    if @@trancount > 0 rollback;
    THROW;
END CATCH
