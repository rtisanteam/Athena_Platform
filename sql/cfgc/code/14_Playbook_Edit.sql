-- Code: Procedure  Playbook_Edit  v2.0  Changes to a playbook's content: include or exclude its rules (with what depends on them)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Edit (
        @inCmd              varchar(20),            -- RULEDEPENDANTS | RULEEXCLUDE | RULEINCLUDE
        @inPlaybookID       nvarchar(20),
        @inRuleKey          varchar(40),            -- the rule (its stable key)
        @inReason           nvarchar(500) = null,   -- RULEEXCLUDE: why (required)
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
--[1.0              24/11/26    Rab / Claude    Initial release (the CFGC restructure): rules
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @ReadOnly bit, @Started datetime, @Now datetime = getdate(), @Msg nvarchar(2000)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('RULEDEPENDANTS', 'RULEEXCLUDE', 'RULEINCLUDE') BEGIN raiserror('Use RULEDEPENDANTS, RULEEXCLUDE or RULEINCLUDE.', 16, 1); return 1; END
select @Org = OrganisationsID, @Level = {[SchemaName]}.KWName(LevelID), @ReadOnly = IsReadOnly, @Started = StartedDate
from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Playbook_Edit', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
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

BEGIN TRY
if @inCmd = 'RULEEXCLUDE' BEGIN
    if nullif(trim(@inReason), '') is null throw 50000, N'Give the reason it is excluded.', 1
    select @Msg = string_agg(cast(r.Name as nvarchar(max)), ', ') within group (order by r.RuleOrder)
    from   @Down d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey and r.IsIncluded = 1
    if @Msg is not null and @inWithDependants = 0 BEGIN
        set @Msg = concat(N'These rules use it, so they would stop working: ', @Msg, N'. Exclude them too, or keep it.')
        ;throw 50000, @Msg, 1
    END
    update r set IsIncluded = 0, ExclusionReason = trim(@inReason), Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Rules r
    where  r.PlaybooksID = @inPlaybookID and r.IsIncluded = 1
    and   (r.RuleKey = @inRuleKey or (@inWithDependants = 1 and r.RuleKey in (select RuleKey from @Down)))
END

if @inCmd = 'RULEINCLUDE' BEGIN
    select @Msg = string_agg(cast(r.Name as nvarchar(max)), ', ') within group (order by r.RuleOrder)
    from   @Up d join {[SchemaName]}.Playbooks_Rules r on r.PlaybooksID = @inPlaybookID and r.RuleKey = d.RuleKey and r.IsIncluded = 0
    if @Msg is not null and @inWithDependants = 0 BEGIN
        set @Msg = concat(N'It uses rules that are excluded: ', @Msg, N'. Include them too.')
        ;throw 50000, @Msg, 1
    END
    update r set IsIncluded = 1, ExclusionReason = null, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks_Rules r
    where  r.PlaybooksID = @inPlaybookID and r.IsIncluded = 0
    and   (r.RuleKey = @inRuleKey or (@inWithDependants = 1 and r.RuleKey in (select RuleKey from @Up)))
END
select r.RuleKey, r.Name, r.IsIncluded, r.ExclusionReason from {[SchemaName]}.Playbooks_Rules r where r.PlaybooksID = @inPlaybookID order by r.RuleOrder
return 0
END TRY
BEGIN CATCH
    THROW;
END CATCH
