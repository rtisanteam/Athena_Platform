-- Code: Procedure  Playbook_Edit  v2.2  Changes to a playbook's content: include or exclude its rules (with what depends on them); notes
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Edit (
        @inCmd              varchar(20),            -- RULEDEPENDANTS | RULEEXCLUDE | RULEINCLUDE | NOTE
        @inPlaybookID       nvarchar(20),
        @inRuleKey          varchar(40) = null,     -- the rule (its stable key); NOTE: the rule the note is on (none: the playbook)
        @inReason           nvarchar(2000) = null,  -- RULEEXCLUDE: why (required); RULEINCLUDE: a note (optional); NOTE: the note
        @inWithDependants   bit = 0,                -- RULEEXCLUDE: also exclude the rules that use it; RULEINCLUDE: also include the rules it uses
        @inBy               varchar(60) = 'System'
)
as
--[Purpose : changes to a playbook's content. For now: include or exclude a rule (a field, check, calculation, band or the
--[          score), in a Library playbook that can still be changed, or in a workbook nobody has started (so results
--[          already worked out never change underneath anyone).
--[          Rules use each other ({R:key} in a formula, the key fields or a simple rule's lines), so:
--[    RULEDEPENDANTS  what excluding the rule would also take out (the rules that use it, and those that use them ...),
--[                    and what including it needs (the rules it uses, which are excluded)
--[    RULEEXCLUDE     refused while included rules use it, unless @inWithDependants = 1 (they are excluded too, same reason)
--[    RULEINCLUDE     refused while a rule it uses is excluded, unless @inWithDependants = 1 (those are included too)
--[    NOTE            adds a note to the playbook's (or a rule's) notes history: allowed at any level, as it changes nothing
--[          Every change is written to the top of the notes history: an entry on each rule changed, and one on the
--[          playbook listing them, with the reason (the Notes_Log format).
--[1.0              24/11/26    Rab / Claude    Initial release (the CFGC restructure): rules
--[2.1              24/11/26    Rab / Claude    every change logged in the notes history; NOTE
--[2.2              24/11/26    Rab / Claude    a Must have rule (IsMandatory) can never be excluded
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @ReadOnly bit, @Started datetime, @Now datetime = getdate(), @Msg nvarchar(2000)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('RULEDEPENDANTS', 'RULEEXCLUDE', 'RULEINCLUDE', 'NOTE') BEGIN raiserror('Use RULEDEPENDANTS, RULEEXCLUDE, RULEINCLUDE or NOTE.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @ReadOnly = IsReadOnly, @Started = StartedDate
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Playbook_Edit', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

if @inCmd = 'NOTE' BEGIN
    if nullif(trim(@inReason), '') is null BEGIN raiserror('Write the note first.', 16, 1); return 1; END
    declare @NoteOn nvarchar(20) = (select Playbooks_RulesID from {[SchemaName]}.Playbooks_Rules where PlaybooksID = @inPlaybookID and RuleKey = @inRuleKey)
    if @inRuleKey is not null and @NoteOn is null BEGIN raiserror('Rule not found.', 16, 1); return 1; END
    if @NoteOn is null exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, null, @inReason, @inBy
    else exec {[SchemaName]}.Notes_Log 'Playbooks_Rules', @NoteOn, null, @inReason, @inBy
    select Notes_History from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
    return 0
END
if not exists (select 1 from {[SchemaName]}.Playbooks_Rules where PlaybooksID = @inPlaybookID and RuleKey = @inRuleKey)
BEGIN raiserror('Rule not found.', 16, 1); return 1; END

-- every rule and the rules it uses (the {R:key} it mentions)
declare @Uses table (RuleKey varchar(40), UsesKey varchar(40), primary key (RuleKey, UsesKey))
insert @Uses
select distinct r.RuleKey, u.RuleKey
from   {[SchemaName]}.Playbooks_Rules r
join   {[SchemaName]}.Playbooks_Rules u on u.PlaybooksID = r.PlaybooksID and u.RuleKey <> r.RuleKey
where  r.PlaybooksID = @inPlaybookID
and   (charindex(concat('{R:', u.RuleKey, '}'), isnull(r.Expression, '') + isnull(r.KeyFields, '')) > 0
       or exists (select 1 from {[SchemaName]}.Playbooks_RuleLines l where l.Playbooks_RulesID = r.Playbooks_RulesID
                  and concat('{R:', u.RuleKey, '}') in (l.FieldRef, l.ValueRef)))

-- the rules that use it, directly or through others (excluding takes them out too)
declare @Down table (RuleKey varchar(40) primary key, Depth int)
insert @Down select RuleKey, 1 from @Uses where UsesKey = @inRuleKey
while @@rowcount > 0
    insert @Down select distinct u.RuleKey, 2 from @Uses u join @Down d on d.RuleKey = u.UsesKey
    where  u.RuleKey <> @inRuleKey and not exists (select 1 from @Down x where x.RuleKey = u.RuleKey)
-- the rules it uses, directly or through others (including needs them)
declare @Up table (RuleKey varchar(40) primary key)
insert @Up select UsesKey from @Uses where RuleKey = @inRuleKey
while @@rowcount > 0
    insert @Up select distinct u.UsesKey from @Uses u join @Up d on d.RuleKey = u.RuleKey
    where  u.UsesKey <> @inRuleKey and not exists (select 1 from @Up x where x.RuleKey = u.UsesKey)

if @inCmd = 'RULEDEPENDANTS' BEGIN
    select Direction = 'UsedBy', r.RuleKey, r.Name, Kind = {[SchemaName]}.KWName(r.RuleKindID), r.IsIncluded, r.RuleOrder
    from   @Down d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey
    union all
    select 'Uses', r.RuleKey, r.Name, {[SchemaName]}.KWName(r.RuleKindID), r.IsIncluded, r.RuleOrder
    from   @Up d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey
    order  by 1 desc, 6
    return 0
END

-- only where nothing already worked out can change: a Library playbook that can still be changed, or a workbook not started
if @Level = 'Store' BEGIN raiserror('A Store entry cannot be changed: change your Library playbook and submit a new version.', 16, 1); return 1; END
if @Level = 'Library' and @ReadOnly = 1 BEGIN raiserror('This playbook is read-only (submitted or published): make a new version to change it.', 16, 1); return 1; END
if @Level = 'Workbook' and @Started is not null BEGIN raiserror('Work has started in this workbook, so its rules stay as they are.', 16, 1); return 1; END

declare @Verb nvarchar(20)
declare @Changed table (Playbooks_RulesID nvarchar(20), RuleKey varchar(40), Name nvarchar(100), RuleOrder int)
BEGIN TRY
if @inCmd = 'RULEEXCLUDE' BEGIN
    if nullif(trim(@inReason), '') is null throw 50000, N'Give the reason it is excluded.', 1
    if exists (select 1 from {[SchemaName]}.Playbooks_Rules where PlaybooksID = @inPlaybookID and RuleKey = @inRuleKey and isnull(IsMandatory, 0) = 1)
        throw 50000, N'This is a Must have field: it can never be excluded.', 1
    select @Msg = string_agg(cast(r.Name as nvarchar(max)), ', ') within group (order by r.RuleOrder)
    from   @Down d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey and r.IsMandatory = 1
    if @Msg is not null BEGIN
        set @Msg = concat(N'Must have rules use it, so it cannot be excluded: ', @Msg, N'.')
        ;throw 50000, @Msg, 1
    END
    select @Msg = string_agg(cast(r.Name as nvarchar(max)), ', ') within group (order by r.RuleOrder)
    from   @Down d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey and r.IsIncluded = 1
    if @Msg is not null and @inWithDependants = 0 BEGIN
        set @Msg = concat(N'These rules use it, so they would stop working: ', @Msg, N'. Exclude them too, or keep it.')
        ;throw 50000, @Msg, 1
    END
    BEGIN TRAN
    update r set IsIncluded = 0, ExclusionReason = trim(@inReason), Modified = @Now, ModifiedBy = @inBy
    output inserted.Playbooks_RulesID, inserted.RuleKey, inserted.Name, inserted.RuleOrder into @Changed
    from   {[SchemaName]}.Playbooks_Rules r
    where  r.PlaybooksID = @inPlaybookID and r.IsIncluded = 1
    and   (r.RuleKey = @inRuleKey or (@inWithDependants = 1 and r.RuleKey in (select RuleKey from @Down)))
    set @Verb = N'excluded'
END

if @inCmd = 'RULEINCLUDE' BEGIN
    select @Msg = string_agg(cast(r.Name as nvarchar(max)), ', ') within group (order by r.RuleOrder)
    from   @Up d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey and r.IsIncluded = 0
    if @Msg is not null and @inWithDependants = 0 BEGIN
        set @Msg = concat(N'It uses rules that are excluded: ', @Msg, N'. Include them too.')
        ;throw 50000, @Msg, 1
    END
    BEGIN TRAN
    update r set IsIncluded = 1, ExclusionReason = null, Modified = @Now, ModifiedBy = @inBy
    output inserted.Playbooks_RulesID, inserted.RuleKey, inserted.Name, inserted.RuleOrder into @Changed
    from   {[SchemaName]}.Playbooks_Rules r
    where  r.PlaybooksID = @inPlaybookID and r.IsIncluded = 0
    and   (r.RuleKey = @inRuleKey or (@inWithDependants = 1 and r.RuleKey in (select RuleKey from @Up)))
    set @Verb = N'included'
END

-- the notes history: an entry on each rule changed, and one on the playbook listing them (the Notes_Log format)
declare @Header nvarchar(400) = {[SchemaName]}.Notes_Header(@inBy), @Main nvarchar(200), @Others nvarchar(max), @Count int,
        @Note nvarchar(2000) = nullif(trim(@inReason), '')
select @Main = concat(RuleKey, N' ', Name) from @Changed where RuleKey = @inRuleKey
select @Others = string_agg(cast(concat(RuleKey, N' ', Name) as nvarchar(max)), N', ') within group (order by RuleOrder), @Count = count(*)
from   @Changed where RuleKey <> @inRuleKey
update r set Notes_History = concat(@Header, nchar(10), N'Rule ', c.RuleKey, N' ', c.Name, N' ', @Verb,
                 case when c.RuleKey <> @inRuleKey then concat(N' with ', @Main, case when @Verb = N'excluded' then N', which it uses' else N', which uses it' end) end, N'.',
                 case when @Note is not null then concat(nchar(10), case when @Verb = N'excluded' then N'Reason: ' else N'Note: ' end, @Note) end,
                 case when nullif(trim(r.Notes), '') is not null then concat(nchar(10), N'Note: ', trim(r.Notes)) end,
                 nchar(10), replicate(N'-', 40), nchar(10), r.Notes_History),
             Notes = null
from   {[SchemaName]}.Playbooks_Rules r join @Changed c on c.Playbooks_RulesID = r.Playbooks_RulesID
set @Msg = concat(N'Rule ', @Main, N' ', @Verb,
                  case when @Count > 0 then concat(N', with ', @Count, case when @Verb = N'excluded' then N' rule(s) that use it: ' else N' rule(s) it uses: ' end, @Others) end, N'.',
                  case when @Note is not null then concat(nchar(10), case when @Verb = N'excluded' then N'Reason: ' else N'Note: ' end, @Note) end)
if @Main is not null exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Msg, null, @inBy
COMMIT
select r.RuleKey, r.Name, r.IsIncluded, r.ExclusionReason from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inPlaybookID order by r.RuleOrder
return 0
END TRY
BEGIN CATCH
    if @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH
