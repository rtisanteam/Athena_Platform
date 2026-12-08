# Fills a copy of the Excel playbook template (playbook-template.xlsx) with an existing playbook from the database, so it
# can be changed in Excel and imported again (Library > Import from Excel). Headings are read from the template and
# matched to fields by the column definitions in build-playbook-template.ps1, so the two never drift apart.
# Optionally runs Playbook_Import CHECK on the result (read-only).
#
#   powershell -ExecutionPolicy Bypass -File export-playbook-to-template.ps1 -PlaybooksID TZK1U3350772542 -Out C:\x\cyber.xlsx
#
# Keep this file ASCII.
param(
    [Parameter(Mandatory)][string]$PlaybooksID,
    [Parameter(Mandatory)][string]$Out,
    [string]$Schema = 'ACE',
    [string]$Server = 'tcp:192.168.4.3,50176',
    [string]$Database = 'Rtisan_Live',
    [string]$NewName,                # the name it imports under (a Library cannot hold two playbooks of the same name)
    [string]$CheckOrg                # run Playbook_Import CHECK as this organisation
)
$ErrorActionPreference = 'Stop'
$Template = Join-Path $PSScriptRoot '..\..\shared\Rtisan.Shared\wwwroot\templates\playbook-template.xlsx'
$Template = (Resolve-Path $Template).Path

function Compact($s) { if ($null -eq $s) { '' } else { ($s -replace '[^A-Za-z0-9]', '').ToLowerInvariant() } }

# ---------------------------------------------------------------------------------------------- heading -> field, per sheet
$fieldMap = @{}
$sheet = $null
foreach ($line in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'build-playbook-template.ps1'))) {
    if ($line -match "^\s*'([A-Za-z ]+)' = @\(") { $sheet = $Matches[1]; $fieldMap[$sheet] = @{}; continue }
    if ($line -match '^\s*\)\s*$') { $sheet = $null; continue }
    if ($sheet -and $line -match "\(Col '([^']+)' '([^']+)'") { $fieldMap[$sheet][(Compact $Matches[1])] = $Matches[2] }
}

# ---------------------------------------------------------------------------------------------- the playbook from the database
$S = $Schema
$yes = { param($c) "case when $c = 1 then 'Yes' end" }
$num = { param($c) "format(cast($c as float), '0.####')" }
$queries = [ordered]@{
  Playbook = "select ShortName as Name, Summary, Description, StandardName, StandardVersion, PlaybookKind as Kind, RunMode from $S.Playbooks where PlaybooksID = @p"
  Questions = @"
select QuestionKey, SectionName, cast(DisplayOrder as varchar) DisplayOrder, QuestionNumber, Title, QuestionFormal, Question, Guidance,
       $S.KWName(RequirementBasisID) RequirementBasis, RequirementText, WhyItMatters, $(& $num 'Weighting') Weighting, $S.KWName(ImpactID) Impact,
       RiskStatement, $(& $yes 'CommentRequired') CommentRequired, ResponsibleGroup, AccountableGroup, ConsultedGroup, InformedGroup, QuestionType,
       DimensionKey, $(& $yes 'IsRequired') IsRequired, $(& $yes 'PageBreak') PageBreak, ShowWhen, cast(MaxAttempts as varchar) MaxAttempts
from   $S.Playbooks_Questions where PlaybooksID = @p and IsIncluded = 1 order by DisplayOrder, QuestionKey
"@
  Answers = @"
select q.QuestionKey, a.AnswerKey, cast(a.AnswerOrder as varchar) AnswerOrder, a.AnswerFormal, a.Answer, a.Description, $(& $num 'a.Score') Score,
       $S.KWName(a.RiskLevelID) RiskLevel, $(& $yes 'a.RequiresComment') RequiresComment, a.Band, a.Feedback, a.Advice, a.NextStepKey, a.SelectWhen
from   $S.Playbooks_Answers a join $S.Playbooks_Questions q on q.Playbooks_QuestionsID = a.Playbooks_QuestionsID
where  a.PlaybooksID = @p and a.IsIncluded = 1 and q.IsIncluded = 1 order by q.DisplayOrder, a.AnswerOrder
"@
  Items = @"
select q.QuestionKey, a.AnswerKey, d.DataKey, cast(d.DataOrder as varchar) DataOrder, d.Prompt, d.Name, $S.KWName(d.ResponseTypeID) ResponseType,
       $(& $yes 'd.IsRequired') IsRequired, d.HelpText, d.LinkUrl, d.Options, d.DataSetKind
from   $S.Playbooks_AnswerData d join $S.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
join   $S.Playbooks_Questions q on q.Playbooks_QuestionsID = a.Playbooks_QuestionsID
where  d.PlaybooksID = @p and d.IsIncluded = 1 and a.IsIncluded = 1 and q.IsIncluded = 1 order by q.DisplayOrder, a.AnswerOrder, d.DataOrder
"@
  Dimensions = @"
select DimensionKey, DimensionSet, Name, ShortName, cast(DisplayOrder as varchar) DisplayOrder, Description, Guidance, ScoreFormula,
       $(& $num 'MaxScore') MaxScore, Bands, Colour
from   $S.Playbooks_Dimensions where PlaybooksID = @p and IsIncluded = 1 order by DisplayOrder
"@
  Rules = @"
select q.QuestionKey, a.AnswerKey, d.DataKey, r.RuleKey, cast(r.RuleOrder as varchar) RuleOrder, $S.KWName(r.RuleKindID) RuleKind, r.Name, r.Description,
       $S.KWName(r.RequirementID) Requirement, $(& $yes 'r.AllowEmpty') AllowEmpty, $S.KWName(r.ResultTypeID) ResultType, cast(r.MaxLength as varchar) MaxLength,
       r.Expression, r.KeyFields, $S.KWName(r.ActionID) Action, $(& $num 'r.Score') Score, $S.KWName(r.RiskLevelID) RiskLevel,
       cast(r.RiskValue as varchar) RiskValue, r.Message, $(& $yes 'r.IsMandatory') IsMandatory, $(& $yes 'r.IsPersonalData') IsPersonalData
from   $S.Playbooks_Rules r join $S.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
join   $S.Playbooks_Answers a on a.Playbooks_AnswersID = d.Playbooks_AnswersID
join   $S.Playbooks_Questions q on q.Playbooks_QuestionsID = a.Playbooks_QuestionsID
where  r.PlaybooksID = @p and r.IsIncluded = 1 order by r.RuleOrder
"@
  RuleLines = @"
select r.RuleKey, cast(l.LineOrder as varchar) LineOrder, l.FieldRef, $S.KWName(l.OperatorID) Operator, l.Value1, l.Value2, l.ValueRef, l.ResultLabel,
       $(& $num 'l.Score') Score, $S.KWName(l.RiskLevelID) RiskLevel, cast(l.RiskValue as varchar) RiskValue
from   $S.Playbooks_RuleLines l join $S.Playbooks_Rules r on r.Playbooks_RulesID = l.Playbooks_RulesID
where  l.PlaybooksID = @p and r.IsIncluded = 1 order by r.RuleOrder, l.LineOrder
"@
}

$cn = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=$Database;Integrated Security=true;Encrypt=true;TrustServerCertificate=true"
$cn.Open()
$data = @{}
try {
    foreach ($k in $queries.Keys) {
        $cmd = $cn.CreateCommand(); $cmd.CommandText = $queries[$k]; [void]$cmd.Parameters.AddWithValue('@p', $PlaybooksID)
        $t = New-Object System.Data.DataTable; [void](New-Object System.Data.SqlClient.SqlDataAdapter $cmd).Fill($t)
        $rows = @()
        foreach ($r in $t.Rows) {
            $o = [ordered]@{}
            foreach ($c in $t.Columns) { if ($r[$c] -isnot [DBNull] -and "$($r[$c])".Trim() -ne '') { $o[$c.ColumnName] = "$($r[$c])".Trim() } }
            $rows += , $o
        }
        $data[$k] = $rows
    }
    if ($data.Playbook.Count -eq 0) { throw "No playbook $PlaybooksID in $Schema." }
    if ($NewName) { $data.Playbook[0]['Name'] = $NewName }
}
finally { if (-not $CheckOrg) { $cn.Close() } }

# ---------------------------------------------------------------------------------------------- fill a copy of the template
$Out = [IO.Path]::GetFullPath($Out)
Copy-Item $Template $Out -Force
$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false; $xl.DisplayAlerts = $false; $xl.ScreenUpdating = $false
try {
    $wb = $xl.Workbooks.Open($Out)
    $pb = $data.Playbook[0]
    $wp = $wb.Worksheets.Item('Playbook')
    $pbFields = @{ name = 'Name'; summary = 'Summary'; description = 'Description'; standardname = 'StandardName'; standardversion = 'StandardVersion'; kind = 'Kind'; runmode = 'RunMode' }
    for ($r = 2; $r -le 20; $r++) {
        $f = $pbFields[(Compact $wp.Cells($r, 1).Value2)]
        if ($f -and $pb[$f]) { $wp.Cells($r, 2).Value2 = $pb[$f] }
    }
    foreach ($name in @('Questions', 'Answers', 'Items', 'Dimensions', 'Rules', 'Rule lines')) {
        $ws = $wb.Worksheets.Item($name)
        $rows = $data[($name -replace ' ', '')]
        $cols = @{}
        for ($j = 1; $j -le 40; $j++) {
            $h = $ws.Cells(1, $j).Value2
            if (-not $h) { break }
            $f = $fieldMap[$name][(Compact $h)]
            if ($f) { $cols[$j] = $f }
        }
        for ($i = 0; $i -lt $rows.Count; $i++) {
            foreach ($j in $cols.Keys) { $v = $rows[$i][$cols[$j]]; if ($v) { $ws.Cells(2 + $i, $j).Value2 = $v } }
        }
        if ($rows.Count -gt 0) { $ws.Range($ws.Cells(2, 1), $ws.Cells(1 + $rows.Count, $cols.Count)).VerticalAlignment = -4160 }
        "{0,-11} {1} rows" -f $name, $rows.Count
    }
    $wr = $wb.Worksheets.Item('Read me')
    $wr.Cells(1, 1).Value2 = "Playbook template: $($pb['Name'])"
    [void]$wr.Activate()
    $wb.Save()
    $wb.Close($false)
    "Wrote $Out"
}
finally {
    $xl.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl)
    [GC]::Collect(); [GC]::WaitForPendingFinalizers()
}

# ---------------------------------------------------------------------------------------------- CHECK (read-only)
if ($CheckOrg) {
    try {
        $root = [ordered]@{ Playbook = $data.Playbook[0] }
        foreach ($k in @('Questions', 'Answers', 'Items', 'Dimensions', 'Rules', 'RuleLines')) {
            $n = 2; $list = @()
            foreach ($r in $data[$k]) { $o = [ordered]@{ Row = $n++ }; foreach ($f in $r.Keys) { $o[$f] = $r[$f] }; $list += , $o }
            $root[$k] = $list
        }
        $json = $root | ConvertTo-Json -Depth 5 -Compress
        $cmd = $cn.CreateCommand(); $cmd.CommandText = "$S.Playbook_Import"; $cmd.CommandType = 'StoredProcedure'
        [void]$cmd.Parameters.AddWithValue('@inCmd', 'CHECK'); [void]$cmd.Parameters.AddWithValue('@inJson', $json)
        [void]$cmd.Parameters.AddWithValue('@inOrg', $CheckOrg)
        $t = New-Object System.Data.DataTable; [void](New-Object System.Data.SqlClient.SqlDataAdapter $cmd).Fill($t)
        $t | Format-Table Severity, Sheet, RowNo, Problem -AutoSize | Out-String -Width 250
    }
    finally { $cn.Close() }
}
