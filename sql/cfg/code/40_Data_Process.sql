-- Code: Procedure  Data_Process  v1.2  The workbook's calculations on a data set's loaded data, into its processed data table
/*  RUN     reads the data store (DHS_AData_Store_<owner>_<type>: the rows loaded, as text under the column map's names) and
            rebuilds {[SchemaName]}.Data_Processed_<owner>_<type>: one row per stored row with
                File, Row, File data date, Ageing date, Check result, Check notes
                the workbook's fields, typed (Date, Number, Whole number, Yes/No, Text), under the playbook's names
                the workbook's calculations and bands, in rule order (a calculation may use any field or calculation before it)
                the file's other columns, as they are in the store
            The rules are the workbook's own (Playbooks_Rules under the upload item of this kind of file; an item without rules
            uses the Transactions item's, as the checks do for now), so a band or formula changed in the playbook is used on
            the next run. Excluded rules are left out.
            A field is found in the store by its name, ignoring spaces, _ and capitals (Invoice date = Invoice_Date = InvoiceDate);
            a field not found is left empty and listed in the result, so the column map's name can be changed to match.
            Ageing date: ONE date for the whole data set - the latest data date of the files loaded - for every calculation
            that uses the data date ({A:<a Date item>}: overdue days, not due or overdue, aged debt).
            Term taken of an unpaid invoice is blank (the playbook's formula).
            The new table is built beside the old one and swapped in at the end, so the processed data is never half done.
            What the run did (when, who, rows, ageing date, fields not found, calculations that failed) is kept on the table
            (extended property Processed) and logged on the workbook.
    STATUS  the processed data now: when, who, rows, ageing date, what was not found / failed, and whether a load has
            happened since (Stale); also the ageing date the next run would use
    EXEC {[SchemaName]}.Data_Process @inCmd = 'RUN', @inPlaybookID = '...', @inFileKind = 'Transactions'
    A file check (Tools > Check a file: a Data_Sets row with a CheckName) runs with @inDataSetID: its own data set, with the
    rules of the workbook it was made from; it is logged on the check, not on the workbook (1.1).
*/
CREATE OR ALTER PROCEDURE {[SchemaName]}.Data_Process (
        @inCmd          varchar(10)     = 'RUN',                -- RUN | STATUS
        @inPlaybookID   nvarchar(20)    = null,                 -- the workbook (Playbooks, Workbook level)
        @inFileKind     varchar(30)     = 'Transactions',       -- which data set (DataFileKind)
        @inDataSetID    nvarchar(20)    = null,                 -- a file check: its own data set (its workbook and kind are used) (1.1)
        @inBy           varchar(60)     = 'System'
)
as
--[Purpose : the workbook's calculations on a data set's loaded data, into Data_Processed_<owner>_<type>
--[1.0              26/11/26    Rab / Claude    Initial release
--[1.1              28/11/26    Rab / Claude    @inDataSetID: a file check's own data set, logged on the check
--[1.2              28/11/26    Rab / Claude    any schema (Athena-CE reports): checks (each a row's risk value) and the report's risk band (Score); a row's
--[                                              Findings and Risk; {A:} numbers and choices, the answered one; personal fields recorded; any rule
--[                                              kind marks the item (a report may have no calculations)
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Owner varchar(50), @Type varchar(70), @Item nvarchar(20), @Ageing date, @Now datetime = getdate(),
        @Store nvarchar(300), @Table sysname, @Building sysname, @sql nvarchar(max), @n int, @Msg nvarchar(max), @Info nvarchar(max),
        @Started datetime2 = sysdatetime(),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active')
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('RUN', 'STATUS') BEGIN raiserror('Use RUN or STATUS.', 16, 1); return 1; END
if @inDataSetID is not null BEGIN
    select @inPlaybookID = CheckPlaybookID, @inFileKind = FileKind from {[SchemaName]}.Data_Sets where Data_SetsID = @inDataSetID and CheckName is not null
    if @@rowcount = 0 BEGIN raiserror('File check not found.', 16, 1); return 1; END
END
set @inFileKind = coalesce(nullif(trim(@inFileKind), ''), 'Transactions')
select @Org = OrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and {[SchemaName]}.KWName(LevelID) = 'Workbook'
if @Org is null BEGIN raiserror('Workbook not found.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Data_Process', @inCmd, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)

select @Owner = ReportOwner, @Type = ReportType from {[SchemaName]}.Data_Sets
where  (@inDataSetID is null and OrganisationsID = @Org and FileKind = @inFileKind and CheckName is null) or Data_SetsID = @inDataSetID
select @Table = concat('Data_Processed_', @Owner, '_', @Type), @Building = concat('Data_Processed_', @Owner, '_', @Type, '_Building'),
       @Store = concat('{[SchemaName]}.', quotename(concat('DHS_AData_Store_', @Owner, '_', @Type)))
-- the one ageing date: the latest data date of the files loaded
select @Ageing = max(DataDate) from {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type and UploadStatus = 'Loaded'

---------------------------------------------------------------------------------------------- STATUS
if @inCmd = 'STATUS' BEGIN
    declare @Id int = object_id(concat('{[SchemaName]}.', quotename(@Table))), @LastLoad datetime
    select @LastLoad = max(LoadedDate) from {[SchemaName]}.Data_Uploads where ReportOwner = @Owner and ReportType = @Type and UploadStatus = 'Loaded'
    select @Info = cast(value as nvarchar(max)) from sys.extended_properties where major_id = @Id and minor_id = 0 and class = 1 and name = 'Processed'
    select ReportType       = @Type,
           IsProcessed      = cast(iif(@Id is null, 0, 1) as bit),
           ProcessedDate    = try_convert(datetime, json_value(@Info, '$.at'), 126),
           ProcessedBy      = json_value(@Info, '$.by'),
           RowsProcessed    = (select sum(p.rows) from sys.partitions p where p.object_id = @Id and p.index_id in (0, 1)),
           AgeingDate       = try_convert(date, json_value(@Info, '$.ageing'), 23),
           NextAgeingDate   = @Ageing,
           FieldsNotFound   = json_value(@Info, '$.missing'),
           CalcsFailed      = json_value(@Info, '$.failed'),
           Seconds          = try_convert(int, json_value(@Info, '$.seconds')),
           LastLoadedDate   = @LastLoad,
           Stale            = cast(iif(@Id is not null and @LastLoad > try_convert(datetime, json_value(@Info, '$.at'), 126), 1, 0) as bit),
           ReportRisk       = json_value(@Info, '$.risk'),
           MaxRisk          = try_convert(int, json_value(@Info, '$.maxrisk')),
           FindingRows      = try_convert(int, json_value(@Info, '$.findings')),
           PersonalFields   = json_value(@Info, '$.personal')
    return 0
END

---------------------------------------------------------------------------------------------- RUN: what to work out
if @Type is null BEGIN raiserror('No %s file has been loaded yet.', 16, 1, @inFileKind); return 1; END
if object_id(@Store) is null or @Ageing is null BEGIN raiserror('Nothing is loaded yet: load a file first.', 16, 1); return 1; END
-- the rules: those of this kind's upload item (the one carrying the rules, when the item is on more than one answer);
-- otherwise the Transactions item's (the same rules for every CFGC file, for now). Any kind of rule will do: a report may
-- have only fields and checks (1.2)
select top 1 @Item = d.Playbooks_AnswerDataID
from   {[SchemaName]}.Playbooks_AnswerData d
where  d.PlaybooksID = @inPlaybookID and d.DataSetKind in (@inFileKind, 'Transactions')
  and  exists (select 1 from {[SchemaName]}.Playbooks_Rules r where r.Playbooks_AnswerDataID = d.Playbooks_AnswerDataID and r.IsIncluded = 1)
order  by iif(d.DataSetKind = @inFileKind, 0, 1), d.DataOrder, d.ID
if @Item is null BEGIN raiserror('This workbook has no rules for its %s files.', 16, 1, @inFileKind); return 1; END

declare @R table (Seq int identity(1, 1) primary key, RuleID nvarchar(20), RuleKey varchar(40), Kind varchar(20), Name nvarchar(100),
                  RType varchar(20), SqlType varchar(40), Expr nvarchar(max), RV int null, Personal bit not null default 0, Col nvarchar(128) null, Src sysname null, Err nvarchar(2000) null)
insert @R (RuleID, RuleKey, Kind, Name, RType, SqlType, Expr, RV, Personal)
select r.Playbooks_RulesID, r.RuleKey, k.Kind, r.Name, k.RType,
       case when k.Kind = 'Check' then 'int'                                        -- a check's column: the row's risk value (1.2)
            when k.RType = 'Date' then 'date' when k.RType = 'Number' then 'decimal(19,4)' when k.RType = 'WholeNumber' then 'int' when k.RType = 'YesNo' then 'bit'
            else concat('nvarchar(', iif(r.MaxLength between 1 and 4000, r.MaxLength, iif(k.Kind = 'Field', 4000, 200)), ')') end,
       r.Expression,
       coalesce(r.RiskValue, case {[SchemaName]}.KWName(r.RiskLevelID) when 'Critical' then 100 when 'High' then 80 when 'Medium' then 50 when 'Low' then 20 end),
       isnull(r.IsPersonalData, 0)
from   {[SchemaName]}.Playbooks_Rules r
cross  apply (select Kind = {[SchemaName]}.KWName(r.RuleKindID), RType = isnull({[SchemaName]}.KWName(r.ResultTypeID), 'Text')) k
where  r.Playbooks_AnswerDataID = @Item and r.IsIncluded = 1 and r.StatusID = @Active and k.Kind in ('Field', 'Calculation', 'Band', 'Check', 'Score')
-- a check here is a RISK check (a risk value on it or its lines: Athena-CE's reports); a data-quality check (reject / warn, no risk:
-- CFGC's) is the checks' job on tab 2, not the processing's
and   (k.Kind <> 'Check' or r.RiskValue is not null
       or exists (select 1 from {[SchemaName]}.Playbooks_RuleLines l where l.Playbooks_RulesID = r.Playbooks_RulesID and l.StatusID = @Active and l.RiskValue is not null))
order  by r.RuleOrder, r.ID
-- each rule's column: its name; a check named like a field (e.g. Auto-run enabled) is <name> check, so no two columns clash (1.2)
update r set Col = case when r.Kind = 'Check' and exists (select 1 from @R x where x.Name = r.Name and x.Seq <> r.Seq) then concat(r.Name, ' check') else r.Name end from @R r
declare @HasChecks bit = iif(exists (select 1 from @R where Kind = 'Check'), 1, 0)
-- a report's risk (Score) only where there are risk checks
if @HasChecks = 0 delete @R where Kind = 'Score'

-- the store's columns (without the harvester's own), and the fields found among them by name
declare @Cols table (Name sysname primary key, Norm nvarchar(200), Used bit not null default 0)
insert @Cols (Name, Norm)
select c.name, lower(replace(replace(replace(replace(replace(replace(c.name, ' ', ''), '_', ''), '-', ''), '.', ''), '/', ''), '?', ''))
from   sys.columns c
where  c.object_id = object_id(@Store)
  and  c.name not in ('LoadDate', 'TransformDate', 'ReportOwner', 'ReportType', 'SourceTable', 'SourceFileName', 'SourceProcessDate',
                      'SourcePeriodStart', 'SourcePeriodEnd', 'DataPoint1', 'DataPoint2', 'OrganisationsID', 'OrganisationName',
                      'SourceDataDate', 'SourceFileDate', 'DataValidation', 'DataValidationStatus', 'SourceRowNumber', 'RawRowID')
update r set Src = c.Name
from   @R r join @Cols c on c.Norm = lower(replace(replace(replace(replace(replace(replace(r.Name, ' ', ''), '_', ''), '-', ''), '.', ''), '/', ''), '?', ''))
where  r.Kind = 'Field'
update c set Used = 1 from @Cols c where exists (select 1 from @R r where r.Src = c.Name)
-- a column with the same name as a rule or a fixed column is not kept twice
update c set Used = 1 from @Cols c
where  exists (select 1 from @R r where r.Col = c.Name) or c.Name in ('File', 'Row', 'File data date', 'Ageing date', 'Check result', 'Check notes', 'Findings', 'Risk')

-- what a formula's references stand for: {R:key} a field or calculation; {A:key} an answer's item - a date item is the ageing date,
-- a number item its number (e.g. the policy's days), any other its text. An item on more than one answer: the one answered (1.2)
declare @Refs table (Ref varchar(60) primary key, SqlText nvarchar(400), RType varchar(20))
insert @Refs select concat('{R:', RuleKey, '}'), quotename(Col), RType from @R where Kind <> 'Score'
insert @Refs
select x.Ref, x.SqlText, x.RType
from  (select Ref = concat('{A:', d.DataKey, '}'),
              SqlText = case when {[SchemaName]}.KWName(d.ResponseTypeID) = 'Date' then concat('cast(''', convert(char(8), @Ageing, 112), ''' as date)')
                             when d.ValueNumber is not null then cast(d.ValueNumber as varchar(40))
                             when d.ValueText is not null and {[SchemaName]}.KWName(d.ResponseTypeID) = 'Number' and try_convert(decimal(19,4), d.ValueText) is not null
                                  then cast(try_convert(decimal(19,4), d.ValueText) as varchar(40))
                             when d.ValueText is not null then concat('N''', replace(d.ValueText, '''', ''''''), '''')
                             else 'null' end,
              RType = case {[SchemaName]}.KWName(d.ResponseTypeID) when 'Date' then 'Date' when 'Number' then 'Number' else 'Text' end,
              Pick = row_number() over (partition by d.DataKey order by iif(d.ValueNumber is not null or d.ValueText is not null or d.ValueDate is not null, 0, 1), d.DataOrder, d.ID)
       from   {[SchemaName]}.Playbooks_AnswerData d
       where  d.PlaybooksID = @inPlaybookID and d.DataKey is not null) x
where  x.Pick = 1 and not exists (select 1 from @Refs r where r.Ref = x.Ref)

---------------------------------------------------------------------------------------------- RUN: the fields (one pass)
set @sql = concat('if object_id(''{[SchemaName]}.', quotename(@Building), ''') is not null drop table {[SchemaName]}.', quotename(@Building))
exec sp_executesql @sql
declare @Sel nvarchar(max), @Extra nvarchar(max)
select @Sel = string_agg(cast(concat(quotename(r.Col), ' = ',
           case when r.Kind <> 'Field' or r.Src is null then concat('cast(null as ', r.SqlType, ')')
                when r.RType = 'Date' then concat('cast(', {[SchemaName]}.DHS_SqlDateExpr(concat('s.', quotename(r.Src))), ' as date)')
                when r.RType = 'Number' then concat('try_convert(decimal(19,4), ', {[SchemaName]}.DHS_SqlNumberExpr(concat('s.', quotename(r.Src))), ')')
                when r.RType = 'WholeNumber' then concat('try_convert(int, round(', {[SchemaName]}.DHS_SqlNumberExpr(concat('s.', quotename(r.Src))), ', 0))')
                when r.RType = 'YesNo' then concat('case when upper(ltrim(rtrim(s.', quotename(r.Src), '))) in (''Y'', ''YES'', ''TRUE'', ''1'') then cast(1 as bit)',
                                                   ' when upper(ltrim(rtrim(s.', quotename(r.Src), '))) in (''N'', ''NO'', ''FALSE'', ''0'') then cast(0 as bit) end')
                else concat('cast(nullif(ltrim(rtrim(s.', quotename(r.Src), ')), '''') as ', r.SqlType, ')') end) as nvarchar(max)), ', ')
       within group (order by r.Seq)
from   @R r where r.Kind <> 'Score'
-- a report with checks: each row's findings (the checks it failed) and its risk (the highest of them) (1.2)
if @HasChecks = 1 set @Sel = concat(@Sel, ', [Findings] = cast(null as nvarchar(2000)), [Risk] = cast(null as int)')
select @Extra = string_agg(cast(concat(quotename(c.Name), ' = s.', quotename(c.Name)) as nvarchar(max)), ', ')
from   @Cols c where c.Used = 0
set @sql = concat('select [File] = s.SourceFileName, [Row] = s.SourceRowNumber, [File data date] = f.DataDate, [Ageing date] = @a,',
                  ' [Check result] = cast(isnull(s.DataValidationStatus, ''Passed'') as varchar(20)), [Check notes] = s.DataValidation, ',
                  @Sel, isnull(', ' + @Extra, ''),
                  ' into {[SchemaName]}.', quotename(@Building), ' from ', @Store, ' s',
                  ' outer apply (select top 1 u.DataDate from {[SchemaName]}.Data_Uploads u where u.ReportOwner = @o and u.ReportType = @t',
                  '  and u.SourceFileName = s.SourceFileName and u.UploadStatus = ''Loaded'' order by u.LoadedDate desc) f')
exec sp_executesql @sql, N'@a date, @o varchar(50), @t varchar(70)', @Ageing, @Owner, @Type
set @n = @@rowcount

---------------------------------------------------------------------------------------------- RUN: the calculations, bands and checks, in order
declare @Seq int = 0, @Kind varchar(20), @Name nvarchar(100), @SqlType varchar(40), @Expr nvarchar(max), @RuleID nvarchar(20), @RV int, @Ref varchar(60)
while 1 = 1 BEGIN
    select top 1 @Seq = Seq, @Kind = Kind, @Name = Col, @SqlType = SqlType, @Expr = Expr, @RuleID = RuleID, @RV = RV
    from   @R where Seq > @Seq and Kind in ('Calculation', 'Band', 'Check') order by Seq
    if @@rowcount = 0 break
    -- a check without lines but with a formula: the formula is its condition, and a row meeting it has the check's risk (1.2)
    if @Kind = 'Check' and nullif(trim(@Expr), '') is not null
       and not exists (select 1 from {[SchemaName]}.Playbooks_RuleLines ll where ll.Playbooks_RulesID = @RuleID and ll.StatusID = @Active)
        set @Kind = 'Condition'
    if @Kind in ('Calculation', 'Condition') BEGIN
        -- the formula, its references replaced ({R:TERM} never matches inside {R:TERMTAKEN}: the closing brace)
        set @Ref = ''
        while 1 = 1 BEGIN
            select top 1 @Ref = Ref from @Refs where Ref > @Ref order by Ref
            if @@rowcount = 0 break
            set @Expr = replace(@Expr, @Ref, (select SqlText from @Refs where Ref = @Ref))
        END
        if nullif(trim(@Expr), '') is null BEGIN update @R set Err = 'it has no formula' where Seq = @Seq; continue; END
        if @Kind = 'Condition' set @Expr = concat('case when ', @Expr, ' then ', isnull(@RV, 50), ' end')
    END
    else BEGIN
        -- a band or a check: its lines in order, the first that matches gives the label (a check: the row's risk value, from the
        -- line, else its risk level, else the check's own) (1.2)
        if exists (select 1 from {[SchemaName]}.Playbooks_RuleLines ll
                   where ll.Playbooks_RulesID = @RuleID and ll.StatusID = @Active and {[SchemaName]}.KWName(ll.OperatorID) <> 'otherwise'
                     and (not exists (select 1 from @Refs x where x.Ref = ll.FieldRef) or (ll.ValueRef is not null and not exists (select 1 from @Refs x where x.Ref = ll.ValueRef))))
        BEGIN update @R set Err = 'a line uses a field not in this workbook (excluded, or after it)' where Seq = @Seq; continue; END
        select @Expr = concat('case', string_agg(cast(concat(' when ',
                   case l.Op
                        when 'otherwise' then '1 = 1'
                        when 'empty'     then concat(f.SqlText, ' is null')
                        when 'notempty'  then concat(f.SqlText, ' is not null')
                        when 'between'   then concat(f.SqlText, ' between ', v1.Lit, ' and ', v2.Lit)
                        when 'in'        then concat(f.SqlText, ' in (select trim(value) from string_split(N''', replace(l.Value1, '''', ''''''), ''', '',''))')
                        else concat(f.SqlText, case l.Op when 'lt' then ' < ' when 'le' then ' <= ' when 'eq' then ' = ' when 'ne' then ' <> '
                                                         when 'ge' then ' >= ' when 'gt' then ' > ' end, v1.Lit) end,
                   case when @Kind = 'Check'
                        then concat(' then ', coalesce(l.RiskValue, case {[SchemaName]}.KWName(l.RiskLevelID) when 'Critical' then 100 when 'High' then 80
                                                                       when 'Medium' then 50 when 'Low' then 20 end, @RV, 50))
                        else concat(' then N''', replace(isnull(l.ResultLabel, ''), '''', ''''''), '''') end) as nvarchar(max)), '')
                   within group (order by l.LineOrder, l.ID), ' end')
        from   (select ll.*, Op = {[SchemaName]}.KWName(ll.OperatorID) from {[SchemaName]}.Playbooks_RuleLines ll
                where ll.Playbooks_RulesID = @RuleID and ll.StatusID = @Active) l
        left   join @Refs f on f.Ref = l.FieldRef
        left   join @Refs vr on vr.Ref = l.ValueRef
        -- a value is written as the type of the field it is compared with (a number, a date or text)
        cross  apply (select Lit = coalesce(vr.SqlText,
                        case when f.RType in ('Number', 'WholeNumber', 'YesNo') and try_convert(decimal(19,4), l.Value1) is not null then cast(try_convert(decimal(19,4), l.Value1) as varchar(40))
                             when f.RType = 'Date' and try_convert(date, l.Value1) is not null then concat('cast(''', convert(char(8), try_convert(date, l.Value1), 112), ''' as date)')
                             when l.Value1 is null then 'null'
                             else concat('N''', replace(l.Value1, '''', ''''''), '''') end)) v1
        cross  apply (select Lit = case when f.RType in ('Number', 'WholeNumber', 'YesNo') and try_convert(decimal(19,4), l.Value2) is not null then cast(try_convert(decimal(19,4), l.Value2) as varchar(40))
                                        when f.RType = 'Date' and try_convert(date, l.Value2) is not null then concat('cast(''', convert(char(8), try_convert(date, l.Value2), 112), ''' as date)')
                                        when l.Value2 is null then 'null'
                                        else concat('N''', replace(l.Value2, '''', ''''''), '''') end) v2
        if @Expr is null or @Expr = 'case end' BEGIN update @R set Err = 'it has no lines' where Seq = @Seq; continue; END
    END
    if charindex('{R:', @Expr) > 0 or charindex('{A:', @Expr) > 0 BEGIN
        update @R set Err = concat('it uses ', substring(@Expr, charindex('{', @Expr), charindex('}', @Expr + '}', charindex('{', @Expr)) - charindex('{', @Expr) + 1),
                                   ', which is not in this workbook (excluded, or after it)') where Seq = @Seq
        continue
    END
    set @sql = concat('update {[SchemaName]}.', quotename(@Building), ' set ', quotename(@Name), ' = try_convert(', @SqlType, ', (', @Expr, '))')
    BEGIN TRY
        exec sp_executesql @sql
    END TRY
    BEGIN CATCH
        update @R set Err = error_message() where Seq = @Seq
    END CATCH
END

---------------------------------------------------------------------------------------------- RUN: each row's findings and risk, and the report's risk (1.2)
-- a row's findings: the checks it failed (a risk value); its risk: the highest of them. The report's risk: its Score rule's band
-- of the highest risk of any row ({S:MAXRISK}; no findings: 0)
declare @MaxRisk int, @Findings int, @ReportRisk nvarchar(100)
if @HasChecks = 1 BEGIN
    declare @F nvarchar(max), @M nvarchar(max)
    select @F = string_agg(cast(concat('iif(', quotename(Col), ' is not null, N''', replace(Name, '''', ''''''), ''', null)') as nvarchar(max)), ', ') within group (order by Seq),
           @M = string_agg(cast(concat('(', quotename(Col), ')') as nvarchar(max)), ', ') within group (order by Seq)
    from   @R where Kind = 'Check' and Err is null
    if @F is not null BEGIN
        set @sql = concat('update {[SchemaName]}.', quotename(@Building), ' set [Findings] = nullif(concat_ws(N''; '', ', @F, ', null), N''''),',
                          ' [Risk] = (select max(v) from (values ', @M, ') x (v))')
        exec sp_executesql @sql
    END
    set @sql = concat('select @mx = max([Risk]), @fn = count([Risk]) from {[SchemaName]}.', quotename(@Building))
    exec sp_executesql @sql, N'@mx int output, @fn int output', @mx = @MaxRisk output, @fn = @Findings output
END
select top 1 @ReportRisk = l.ResultLabel
from   @R s
join   {[SchemaName]}.Playbooks_RuleLines l on l.Playbooks_RulesID = s.RuleID and l.StatusID = @Active
cross  apply (select Op = {[SchemaName]}.KWName(l.OperatorID), V = try_convert(decimal(19,4), l.Value1), X = isnull(@MaxRisk, 0)) c
where  s.Kind = 'Score'
and   (c.Op = 'otherwise' or (c.Op = 'ge' and c.X >= c.V) or (c.Op = 'gt' and c.X > c.V) or (c.Op = 'le' and c.X <= c.V)
       or (c.Op = 'lt' and c.X < c.V) or (c.Op = 'eq' and c.X = c.V) or (c.Op = 'ne' and c.X <> c.V))
order  by s.Seq, l.LineOrder, l.ID
---------------------------------------------------------------------------------------------- RUN: swap in, and record what was done
-- (an extended property holds at most 3,750 characters: the lists are cut short to fit)
declare @Missing nvarchar(1000) = left((select string_agg(cast(Name as nvarchar(max)), ', ') within group (order by Seq) from @R where Kind = 'Field' and Src is null), 1000),
        @Failed nvarchar(1500) = left((select string_agg(cast(concat(Name, ': ', Err) as nvarchar(max)), '; ') within group (order by Seq) from @R where Err is not null), 1500),
        @Secs int = datediff(second, @Started, sysdatetime()), @Prop nvarchar(3750),
        -- the fields holding personal data (e.g. a user name): shown to administrators only, anonymised for everyone else (1.2)
        @Personal nvarchar(500) = left((select string_agg(cast(Name as nvarchar(max)), '|') within group (order by Seq) from @R where Kind = 'Field' and Personal = 1), 500)
set @Prop = (select [at] = convert(varchar(23), @Now, 126), [by] = @inBy, [rows] = @n, [ageing] = convert(char(10), @Ageing, 23),
                    [missing] = @Missing, [failed] = @Failed, [seconds] = @Secs, [risk] = @ReportRisk, [maxrisk] = @MaxRisk, [findings] = @Findings,
                    [personal] = @Personal for json path, without_array_wrapper)
BEGIN TRAN
    set @sql = concat('if object_id(''{[SchemaName]}.', quotename(@Table), ''') is not null drop table {[SchemaName]}.', quotename(@Table))
    exec sp_executesql @sql
    set @sql = concat('{[SchemaName]}.', @Building)
    exec sp_rename @sql, @Table
    exec sys.sp_addextendedproperty @name = N'Processed', @value = @Prop, @level0type = N'SCHEMA', @level0name = N'{[SchemaName]}',
         @level1type = N'TABLE', @level1name = @Table
COMMIT
set @Msg = concat(@inFileKind, ' data processed: ', format(@n, 'N0'), ' rows, aged to ', format(@Ageing, 'dd MMM yyyy'),
                  ' (the latest data date loaded).',
                  iif(@HasChecks = 1, concat(' Findings: ', isnull(@Findings, 0), ' row(s)', iif(@ReportRisk is null, '', concat('; the report''s risk: ', @ReportRisk)), '.'), ''),
                  iif(@Missing is null, '', concat(' Fields not found in the data (left empty): ', @Missing, '.')),
                  iif(@Failed is null, '', concat(' Not worked out: ', @Failed, '.')))
if @inDataSetID is null exec {[SchemaName]}.Notes_Log @inTable = 'Playbooks', @inID = @inPlaybookID, @inBy = @inBy, @inText = @Msg
else exec {[SchemaName]}.Notes_Log @inTable = 'Data_Sets', @inID = @inDataSetID, @inBy = @inBy, @inText = @Msg
select ReportType = @Type, RowsProcessed = @n, AgeingDate = @Ageing, FieldsNotFound = @Missing, CalcsFailed = @Failed, Seconds = @Secs,
       ReportRisk = @ReportRisk, MaxRisk = @MaxRisk, FindingRows = @Findings, PersonalFields = @Personal
return 0
