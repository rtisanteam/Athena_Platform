/*  12_Playbook_Edit.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Playbook_Edit: change a playbook while nothing depends on it (Playbook_IsLocked = 0); once it is locked, make a new
    version first (Playbook_Manage NEWVERSION).
        @inWhat   Playbook | Section | Question | Option | RACI | Category | Condition | Report
        @inCmd    ADD (with @inParentID: the playbook for a section or question, the question for the others)
                  UPDATE | DELETE (with @inID)
                  INCLUDE | EXCLUDE (Section, Question, Option; EXCLUDE needs @inReason) - the playlist
        @inJson   the fields to set, by column name, e.g. {"Title":"Password policy","AnswerType":"Number","PassValue":90}
                  Keyword columns can be given by name: AnswerType, Direction, Impact, RiskLevel, Dimension, RACI,
                  Operator, Action (or by ID: AnswerTypeID ...). Keys, ownership, version and audit columns cannot be set.
    Rows added to a playbook that was copied from another are marked IsLocal (its own); a sync or upgrade keeps them.
    Deleting is for a playbook's own rows; rows that came from its source are excluded instead.
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Edit (
        @inWhat         varchar(20),
        @inCmd          varchar(20),
        @inID           nvarchar(20)  = null,
        @inParentID     nvarchar(20)  = null,
        @inJson         nvarchar(max) = null,
        @inReason       varchar(1000) = null,
        @inBy           varchar(60)   = 'System'
)
as
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @PB nvarchar(20), @Org nvarchar(20), @ID nvarchar(20) = @inID, @Row bigint, @IsLocalNew bit,
        @Sql nvarchar(max), @Set nvarchar(max), @Bad nvarchar(max), @Now datetime = getdate(), @SecError varchar(400),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @J nvarchar(max) = isnull(nullif(trim(@inJson), ''), N'{}')

select @Table = t.T, @Key = t.T + 'ID'
from (values ('Playbook', 'Playbooks'), ('Section', 'Playbooks_Sections'), ('Question', 'Playbooks_Questions'), ('Option', 'Playbooks_Answer_Options'),
             ('RACI', 'Playbooks_Question_RACI'), ('Category', 'Playbooks_Question_Categories'), ('Condition', 'Playbooks_Question_Conditions'),
             ('Report', 'Playbooks_Question_Reports')) t (W, T)
where t.W = @inWhat
if @Table is null BEGIN raiserror('Unknown part %s - use Playbook, Section, Question, Option, RACI, Category, Condition or Report.', 16, 1, @inWhat); return 1; END
if @inCmd not in ('ADD', 'UPDATE', 'DELETE', 'INCLUDE', 'EXCLUDE') BEGIN raiserror('Unknown command %s - use ADD, UPDATE, DELETE, INCLUDE or EXCLUDE.', 16, 1, @inCmd); return 1; END
if isjson(@J) = 0 BEGIN throw 50000, N'@inJson is not valid JSON.', 1; return 1; END
if @inCmd = 'ADD' and @inWhat = 'Playbook' BEGIN throw 50000, N'New playbooks are made with Playbook_Manage (DOWNLOAD, COPY, NEWVERSION) or by a loader.', 1; return 1; END
if @inCmd in ('INCLUDE', 'EXCLUDE') and @inWhat not in ('Section', 'Question', 'Option') BEGIN throw 50000, N'Only sections, questions and answers are included or excluded.', 1; return 1; END

---------------------------------------------------------------------------------------------- the playbook the change belongs to
if @inCmd = 'ADD' BEGIN
    set @PB = case when @inWhat in ('Section', 'Question') then @inParentID
                   else (select PlaybooksID from {[SchemaName]}.Playbooks_Questions where Playbooks_QuestionsID = @inParentID) end
END ELSE BEGIN
    set @Sql = N'select @PB = ' + case when @inWhat = 'Playbook' then N'PlaybooksID from {[SchemaName]}.Playbooks t'
                                       when @inWhat in ('Section', 'Question') then N'PlaybooksID from {[SchemaName]}.' + quotename(@Table) + N' t'
                                       else N'q.PlaybooksID from {[SchemaName]}.' + quotename(@Table) + N' t join {[SchemaName]}.Playbooks_Questions q on q.Playbooks_QuestionsID = t.Playbooks_QuestionsID' end
             + N' where t.' + quotename(@Key) + N' = @ID'
    exec sp_executesql @Sql, N'@ID nvarchar(20), @PB nvarchar(20) output', @inID, @PB output
END
select @Org = OrganisationsID, @IsLocalNew = case when SourcePlaybooksID is null then 0 else 1 end from {[SchemaName]}.Playbooks where PlaybooksID = @PB
if @Org is null BEGIN raiserror('That %s was not found.', 16, 1, @inWhat); return 1; END

set @SecError = {[SchemaName]}.Session_Check('Playbook_Edit', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
if {[SchemaName]}.Playbook_IsLocked(@PB) = 1 BEGIN
    throw 50000, N'This playbook is in use (copied, downloaded or pushed to a workbook), so it cannot be changed. Make a new version to change it.', 1; return 1;
END

---------------------------------------------------------------------------------------------- keyword names -> IDs
declare @Map table (Name sysname, Col sysname, Cat varchar(50))
insert @Map values ('AnswerType', 'AnswerTypeID', 'AnswerType'), ('Direction', 'DirectionID', 'Direction'), ('Impact', 'ImpactID', 'Impact'),
                   ('RiskLevel', 'RiskLevelID', 'RiskLevel'), ('Dimension', 'DimensionID', 'AnswerDimension'), ('RACI', 'RACIID', 'RACI'),
                   ('Operator', 'OperatorID', 'ConditionOperator'), ('Action', 'ActionID', 'ConditionAction')
declare @MName sysname, @MCol sysname, @MCat varchar(50), @MVal nvarchar(4000), @MID nvarchar(20)
declare km cursor local fast_forward for select m.Name, m.Col, m.Cat, j.[value] from @Map m join openjson(@J) j on j.[key] collate database_default = m.Name
open km; fetch next from km into @MName, @MCol, @MCat, @MVal
while @@fetch_status = 0 BEGIN
    set @MID = case when @MVal is null then null else {[SchemaName]}.KW(@MCat, @MVal) end
    if @MVal is not null and @MID is null BEGIN close km; deallocate km; raiserror('"%s" is not a %s.', 16, 1, @MVal, @MCat); return 1; END
    set @J = json_modify(json_modify(@J, '$."' + @MName + '"', null), '$."' + @MCol + '"', @MID)
    fetch next from km into @MName, @MCol, @MCat, @MVal
END
close km; deallocate km

-- columns that cannot be set this way
declare @Protected table (Col sysname)
insert @Protected values ('ID'), (@Key), ('StatusID'), ('OrganisationsID'), ('PlaybooksID'), ('Playbooks_QuestionsID'), ('SectionKey'), ('QuestionKey'),
                         ('OptionKey'), ('IsLocal'), ('Notes'), ('Notes_History'), ('Created'), ('CreatedBy'), ('Modified'), ('ModifiedBy'), ('KindID'),
                         ('StateID'), ('Version'), ('PreviousVersionID'), ('SourcePlaybooksID'), ('OriginPlaybooksID'), ('PublisherOrganisationsID'),
                         ('PublisherName'), ('PublishedFromPlaybooksID'), ('IsIncluded'), ('ExclusionReason')
select @Bad = string_agg(j.[key], ', ') from openjson(@J) j
where  col_length('{[SchemaName]}.' + quotename(@Table), j.[key]) is null or j.[key] collate database_default in (select Col from @Protected)
if @Bad is not null BEGIN raiserror('These cannot be set on a %s: %s.', 16, 1, @inWhat, @Bad); return 1; END
select @Set = string_agg(cast(quotename(j.[key]) + N' = (select [value] from openjson(@J) where [key] = N''' + replace(j.[key], '''', '''''') + N''')' as nvarchar(max)), N', ')
from   openjson(@J) j

BEGIN TRY BEGIN TRAN
---------------------------------------------------------------------------------------------- ADD
if @inCmd = 'ADD' BEGIN
    declare @NewKey varchar(40) = replace(cast(newid() as varchar(36)), '-', '')
    if @inWhat = 'Section' BEGIN
        if json_value(@J, '$.Name') is null throw 50000, N'A section needs a Name.', 1
        insert into {[SchemaName]}.Playbooks_Sections (StatusID, OrganisationsID, PlaybooksID, SectionKey, Name, SortOrder, IsLocal, Created, CreatedBy)
        values (@Active, @Org, @PB, @NewKey, json_value(@J, '$.Name'),
                isnull(try_cast(json_value(@J, '$.SortOrder') as int), (select isnull(max(SortOrder), 0) + 10 from {[SchemaName]}.Playbooks_Sections where PlaybooksID = @PB)),
                @IsLocalNew, @Now, @inBy)
    END
    if @inWhat = 'Question' BEGIN
        if (select [value] from openjson(@J) where [key] = 'Question') is null throw 50000, N'A question needs its Question text.', 1
        insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, Question, AnswerTypeID, SortOrder, IsLocal, Created, CreatedBy)
        values (@Active, @Org, @PB, @NewKey, (select [value] from openjson(@J) where [key] = 'Question'),
                coalesce(json_value(@J, '$.AnswerTypeID'), {[SchemaName]}.KW('AnswerType', 'Choice')),
                isnull(try_cast(json_value(@J, '$.SortOrder') as int), (select isnull(max(SortOrder), 0) + 10 from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @PB)),
                @IsLocalNew, @Now, @inBy)
    END
    if @inWhat = 'Option' BEGIN
        if json_value(@J, '$.AnswerText') is null throw 50000, N'An answer needs its AnswerText.', 1
        insert into {[SchemaName]}.Playbooks_Answer_Options (StatusID, OrganisationsID, Playbooks_QuestionsID, OptionKey, AnswerText, SortOrder, IsLocal, Created, CreatedBy)
        values (@Active, @Org, @inParentID, @NewKey, json_value(@J, '$.AnswerText'),
                isnull(try_cast(json_value(@J, '$.SortOrder') as int), (select isnull(max(SortOrder), 0) + 1 from {[SchemaName]}.Playbooks_Answer_Options where Playbooks_QuestionsID = @inParentID)),
                @IsLocalNew, @Now, @inBy)
    END
    if @inWhat = 'RACI' BEGIN
        if json_value(@J, '$.RACIID') is null throw 50000, N'Say which RACI role (R, A, C or I).', 1
        insert into {[SchemaName]}.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, Created, CreatedBy)
        values (@Active, @Org, @inParentID, json_value(@J, '$.RACIID'), @Now, @inBy)
    END
    if @inWhat = 'Category' BEGIN
        if json_value(@J, '$.CategoryName') is null throw 50000, N'A category needs its CategoryName.', 1
        insert into {[SchemaName]}.Playbooks_Question_Categories (StatusID, OrganisationsID, Playbooks_QuestionsID, CategoryName, Created, CreatedBy)
        values (@Active, @Org, @inParentID, json_value(@J, '$.CategoryName'), @Now, @inBy)
    END
    if @inWhat = 'Condition' BEGIN
        if json_value(@J, '$.DependsOnQuestionsID') is null or json_value(@J, '$.OperatorID') is null or json_value(@J, '$.ActionID') is null
            throw 50000, N'A condition needs DependsOnQuestionsID, Operator and Action.', 1
        insert into {[SchemaName]}.Playbooks_Question_Conditions (StatusID, OrganisationsID, Playbooks_QuestionsID, DependsOnQuestionsID, OperatorID, ActionID, Created, CreatedBy)
        values (@Active, @Org, @inParentID, json_value(@J, '$.DependsOnQuestionsID'), json_value(@J, '$.OperatorID'), json_value(@J, '$.ActionID'), @Now, @inBy)
    END
    if @inWhat = 'Report' BEGIN
        if json_value(@J, '$.ReportsID') is null throw 50000, N'Say which report (ReportsID).', 1
        insert into {[SchemaName]}.Playbooks_Question_Reports (StatusID, OrganisationsID, Playbooks_QuestionsID, ReportsID, Created, CreatedBy)
        values (@Active, @Org, @inParentID, json_value(@J, '$.ReportsID'), @Now, @inBy)
    END
    set @Row = scope_identity()
    set @Sql = N'select @ID = ' + quotename(@Key) + N' from {[SchemaName]}.' + quotename(@Table) + N' where ID = @Row'
    exec sp_executesql @Sql, N'@Row bigint, @ID nvarchar(20) output', @Row, @ID output
END

---------------------------------------------------------------------------------------------- ADD / UPDATE: the fields
if @inCmd in ('ADD', 'UPDATE') and @Set is not null BEGIN
    set @Sql = N'update {[SchemaName]}.' + quotename(@Table) + N' set ' + @Set + N', Modified = @Now, ModifiedBy = @By where ' + quotename(@Key) + N' = @ID'
    exec sp_executesql @Sql, N'@J nvarchar(max), @Now datetime, @By varchar(60), @ID nvarchar(20)', @J, @Now, @inBy, @ID
END

---------------------------------------------------------------------------------------------- INCLUDE / EXCLUDE (the playlist)
if @inCmd in ('INCLUDE', 'EXCLUDE') BEGIN
    if @inCmd = 'EXCLUDE' and nullif(trim(@inReason), '') is null throw 50000, N'Say why it is excluded.', 1
    set @Sql = N'update {[SchemaName]}.' + quotename(@Table) + N' set IsIncluded = @Inc, ExclusionReason = @Reason, Modified = @Now, ModifiedBy = @By where ' + quotename(@Key) + N' = @ID'
    declare @Inc bit = case when @inCmd = 'INCLUDE' then 1 else 0 end,
            @Why varchar(1000) = case when @inCmd = 'EXCLUDE' then trim(@inReason) end
    exec sp_executesql @Sql, N'@Inc bit, @Reason varchar(1000), @Now datetime, @By varchar(60), @ID nvarchar(20)', @Inc, @Why, @Now, @inBy, @inID
END

---------------------------------------------------------------------------------------------- DELETE
if @inCmd = 'DELETE' BEGIN
    if @inWhat = 'Playbook' throw 50000, N'Retire a playbook (Playbook_Manage RETIRE) rather than deleting it.', 1
    if @inWhat in ('Section', 'Question', 'Option') BEGIN
        declare @Own bit
        set @Sql = N'select @Own = IsLocal from {[SchemaName]}.' + quotename(@Table) + N' where ' + quotename(@Key) + N' = @ID'
        exec sp_executesql @Sql, N'@ID nvarchar(20), @Own bit output', @inID, @Own output
        if @Own = 0 and @IsLocalNew = 1 throw 50000, N'This came from the playbook it was copied from: exclude it instead of deleting it.', 1
    END
    if @inWhat = 'Section' BEGIN
        if exists (select 1 from {[SchemaName]}.Playbooks_Questions where Playbooks_SectionsID = @inID)
           or exists (select 1 from {[SchemaName]}.Playbooks_Sections where ParentSectionsID = @inID)
            throw 50000, N'Move or delete the section''s questions and sub-sections first.', 1
        delete {[SchemaName]}.Playbooks_Sections where Playbooks_SectionsID = @inID
    END
    if @inWhat = 'Question' BEGIN
        delete {[SchemaName]}.Playbooks_Question_Conditions where Playbooks_QuestionsID = @inID or DependsOnQuestionsID = @inID
        delete {[SchemaName]}.Playbooks_Answer_Options       where Playbooks_QuestionsID = @inID
        delete {[SchemaName]}.Playbooks_Question_RACI        where Playbooks_QuestionsID = @inID
        delete {[SchemaName]}.Playbooks_Question_Categories  where Playbooks_QuestionsID = @inID
        delete {[SchemaName]}.Playbooks_Question_Reports     where Playbooks_QuestionsID = @inID
        update {[SchemaName]}.Playbooks_Questions set ParentQuestionsID = null where ParentQuestionsID = @inID
        delete {[SchemaName]}.Playbooks_Questions            where Playbooks_QuestionsID = @inID
    END
    if @inWhat = 'Option' BEGIN
        delete {[SchemaName]}.Playbooks_Question_Conditions where Playbooks_Answer_OptionsID = @inID
        delete {[SchemaName]}.Playbooks_Answer_Options       where Playbooks_Answer_OptionsID = @inID
    END
    if @inWhat in ('RACI', 'Category', 'Condition', 'Report') BEGIN
        set @Sql = N'delete {[SchemaName]}.' + quotename(@Table) + N' where ' + quotename(@Key) + N' = @ID'
        exec sp_executesql @Sql, N'@ID nvarchar(20)', @inID
    END
END
update {[SchemaName]}.Playbooks set Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @PB
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
select What = @inWhat, ID = @ID, PlaybooksID = @PB
return 0
GO
