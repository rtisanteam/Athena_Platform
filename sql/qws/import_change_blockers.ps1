<#
.SYNOPSIS
  Builds John Elford's Change Blockers diagnostic as a QwikWins Form playbook from his Excel workbook, and checks the
  new scoring engine against his spreadsheet (docs/qwikwins-journeys-design.md, stages 1-2; Rab, 2 Dec 2026).

.DESCRIPTION
  From johnElford_Org_Change_Blockers_v1.1 Report.xlsx:
    CBDMatrix     the 15 blockers (summary, helpful response, form question number) and every option: score 2/4/6,
                  pattern, tendency, strategy for improvement (column H is the option the form shows, as his XLOOKUPs use)
    CBDomainData  the 32 responses: name, email, work role and each ranking ("first;second;third"), and his scores
  The options on the form are the ones his respondents were shown (the three in each ranking), looked up in the matrix.
  -Build   writes the playbook in the JE-Recovery Learning System's Library (QWSJERLS; John Elford's until 6 Dec 2026) (Draft): Section 1 contact details, Section 2 the 15
           ranking scenarios (one per blocker, score formula {RANK1} + 0.3 * {RANK2}, as his spreadsheet), Q19 feedback. Skipped if it is there.
  -Check   replays every response through Session_Manage on a test workbook, inside a transaction that is rolled back,
           and compares each blocker's score with his spreadsheet's.
#>
param(
  [string]$Workbook = "$env:USERPROFILE\Downloads\johnElford_Org_Change_Blockers_v1.1 Report.xlsx",
  [string]$Server = 'localhost\SQLEXPRESS',
  [switch]$Build,
  [switch]$Check
)
$ErrorActionPreference = 'Stop'
function Q([string]$s) { if ($null -eq $s) { 'NULL' } else { "N'" + $s.Replace("'", "''") + "'" } }
# text compared without case, spaces, hyphens, quotes or punctuation (the form says "side tracked", the matrix "sidetracked")
function Norm([string]$s) { $s.ToLowerInvariant() -replace '[^a-z0-9]', '' }
function Run([string]$sql, [string]$label) {
  $f = Join-Path $env:TEMP "cb_$label.sql"; [IO.File]::WriteAllText($f, "set nocount on`n" + $sql, (New-Object Text.UTF8Encoding $true))
  $out = sqlcmd -S $Server -d Rtisan_Live -E -C -W -h -1 -b -f 65001 -l 300 -i $f 2>&1
  if ($LASTEXITCODE -ne 0) { $out | Select-Object -Last 10 | ForEach-Object { Write-Host $_ }; throw "$label failed" }
  $out
}

# ------------------------------------------------------------------------------------------------ read the workbook
$x = New-Object -ComObject Excel.Application; $x.Visible = $false; $x.DisplayAlerts = $false
try {
  $wb = $x.Workbooks.Open($Workbook, 0, $true)
  $m = $wb.Worksheets.Item('CBDMatrix'); $mu = $m.UsedRange.Value2
  $domains = [ordered]@{}; $options = @{}
  for ($r = 2; $r -le $mu.GetLength(0); $r++) {
    $dom = [string]$mu[$r, 1]; $driver = [string]$mu[$r, 2]
    if (-not $dom -or $driver) { continue }                       # the Drivers block: later, when John confirms it
    $name = ($dom -replace '^\s*\d+\.\s*', '').Trim(); $num = [int](($dom -split '\.')[0].Trim())
    $key = "D$num"
    if (-not $domains.Contains($key)) { $domains[$key] = [ordered]@{ Num = $num; Name = $name; Summary = ''; Helpful = ''; Q = 0; Scenario = '' } }
    $d = $domains[$key]
    if ([string]$mu[$r, 3]) { $d.Summary = ([string]$mu[$r, 3]).Trim() }
    if ([string]$mu[$r, 4]) { $d.Helpful = ([string]$mu[$r, 4]).Trim() }
    if ([string]$mu[$r, 5]) { $d.Q = [int]$mu[$r, 5] }
    if ([string]$mu[$r, 6]) { $d.Scenario = ([string]$mu[$r, 6]).Trim() }
    $opt = ([string]$mu[$r, 8]).Trim()
    if ($opt -and -not $options.ContainsKey((Norm $opt))) {
      $options[(Norm $opt)] = @{ Domain = $num; Score = [decimal]$mu[$r, 7]; Pattern = ([string]$mu[$r, 9]).Trim(); Tendency = ([string]$mu[$r, 10]).Trim(); Strategy = ([string]$mu[$r, 11]).Trim() }
    }
  }
  $dd = $wb.Worksheets.Item('CBDomainData'); $du = $dd.UsedRange.Value2
  $col = @{}; for ($c = 1; $c -le $du.GetLength(1); $c++) { $h = [string]$du[1, $c]; if ($h -and -not $col.ContainsKey($h)) { $col[$h] = $c } }
  $cp = $dd.Range('CP1').Column; $bq = $dd.Range('BQ1').Column
  $responses = for ($r = 2; $r -le $du.GetLength(0); $r++) {
    if (-not [string]$du[$r, $cp]) { continue }
    [pscustomobject]@{
      Row = $r; Date = [double]$du[$r, 2]; Name = $(if ([string]$du[$r, 5]) { [string]$du[$r, 5] } else { [string]$du[$r, $dd.Range('CL1').Column] }); Email = [string]$du[$r, $dd.Range('CN1').Column]; Role = [string]$du[$r, $dd.Range('CO1').Column]
      Rankings = @(for ($i = 0; $i -lt 15; $i++) { ,([string]$du[$r, ($cp + $i)] -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) })
      Scores = @(for ($i = 0; $i -lt 15; $i++) { [decimal]$du[$r, ($bq + $i)] })
    }
  }
} finally { $wb.Close($false); $x.Quit() }
"read: $($domains.Count) blockers, $($options.Count) matrix options, $($responses.Count) responses"

# the form's options today: what the most recent respondent was shown, per question (blocker i = form question i + 3).
# The form has changed over time (earlier respondents saw other options), so only responses made on today's form are
# replayed by -Check.
$latest = $responses | Sort-Object Date | Select-Object -Last 1
$formOptions = @{}
for ($i = 0; $i -lt 15; $i++) {
  $formOptions[$i] = @($latest.Rankings[$i] | Sort-Object { $_ })    # the form's own order is not in the export; ranked order is not shown
  $missing = @($formOptions[$i] | Where-Object { -not $options.ContainsKey((Norm $_)) })
  if ($missing.Count -gt 0) { Write-Warning "Q$($i + 4): not found in the matrix: $($missing -join ' / ')" }
}
# the spreadsheet looks options up by their exact text: where the form's wording differs from the matrix it scores 0
$typos = @(for ($i = 0; $i -lt 15; $i++) { foreach ($o in $formOptions[$i]) {
  $exactHit = $false; for ($r = 2; $r -le $mu.GetLength(0); $r++) { if (([string]$mu[$r, 8]).Trim() -ceq $o) { $exactHit = $true; break } }
  if (-not $exactHit -and $options.ContainsKey((Norm $o))) { "Q$($i + 4): `"$o`"" } } })
if ($typos.Count -gt 0) { "the form's wording differs from the matrix (the spreadsheet scores these 0): " + ($typos -join '; ') }
function OnTodaysForm($resp) {
  for ($i = 0; $i -lt 15; $i++) {
    $given = @($resp.Rankings[$i] | Where-Object { $_ }); if ($given.Count -ne $formOptions[$i].Count) { return $false }
    foreach ($o in $given) { if ($formOptions[$i] -notcontains $o) { return $false } }
  }
  return $true
}
$current = @($responses | Where-Object { OnTodaysForm $_ })
"today's form: answered by $($current.Count) of $($responses.Count) respondents (the latest $([DateTime]::FromOADate($latest.Date).ToString('d MMM yyyy HH:mm')))"
$roles = @($responses | ForEach-Object Role | Where-Object { $_ } | Select-Object -Unique)

# ------------------------------------------------------------------------------------------------ build the playbook
if ($Build) {
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine(@"
set xact_abort on
declare @Org nvarchar(20) = (select OrganisationsID from QWS.Organisations where oLoginCode = 'QWSJERLS'), @Active nvarchar(20) = QWS.KW('RecordState', 'Active'),
        @Now datetime = getdate(), @By varchar(60) = 'Setup', @Name nvarchar(80) = N'Change Blockers diagnostic', @P nvarchar(20), @Lib nvarchar(20) = QWS.KW('PlaybookLevel', 'Library')
if @Org is null begin raiserror('The JE-Recovery Learning System (QWSJERLS) was not found.', 16, 1); return; end
if exists (select 1 from QWS.Playbooks where OrganisationsID = @Org and ShortName = @Name and LevelID = @Lib) begin print 'BUILD|already there'; return; end
declare @Q table (K varchar(40), Sec nvarchar(100), Ord int, Num varchar(20), Title nvarchar(200), Formal nvarchar(1000), Plain nvarchar(1000), QType varchar(20), Dim varchar(40), Req bit, PageBreak bit)
declare @A table (QK varchar(40), K varchar(40), Ord int, Formal nvarchar(500), Score decimal(8,2), Band nvarchar(50), Descr nvarchar(1000), Feedback nvarchar(2000), Advice nvarchar(2000))
declare @D table (K varchar(40), Ord int, Name nvarchar(150), ShortName nvarchar(30), Descr nvarchar(2000), Guid nvarchar(2000))
"@)
  $qrows = New-Object System.Collections.Generic.List[string]; $arows = New-Object System.Collections.Generic.List[string]; $drows = New-Object System.Collections.Generic.List[string]
  $intro1 = "We'll use your name and email address to contact you about your personal summary. Your answers will be reviewed for that purpose."
  $intro2 = "Before you begin, remember that this is not a test and there are no right or wrong answers, and it is not a race: take the time you need. The value of this reflection comes from answering honestly about how you typically behave, think or respond in everyday situations. Use the arrows to order each set of responses from most likely (first) to least likely (last)."
  $qrows.Add("('CB:S1',N'1 Contact information',10,NULL,N'Contact information',$(Q 'The form asks for your contact details and about personal reactions.'),$(Q $intro1),'Info',NULL,0,0)")
  $qrows.Add("('CB:Q1',N'1 Contact information',20,'1',N'Your name',N'Enter your name (first and last name)',NULL,'Text',NULL,1,0)")
  $qrows.Add("('CB:Q2',N'1 Contact information',30,'2',N'Your email address',N'Enter your email address so that we can contact you',NULL,'Email',NULL,1,0)")
  $qrows.Add("('CB:Q3',N'1 Contact information',40,'3',N'Your work position',N'What best describes your work position?',NULL,'Choice',NULL,1,0)")
  $ro = 10; foreach ($role in $roles) { $arows.Add("('CB:Q3','R$ro',$ro,$(Q $role),NULL,NULL,NULL,NULL,NULL)"); $ro += 10 }
  $qrows.Add("('CB:S2',N'2 Before we start',50,NULL,N'Before we start',N'This is not a test',$(Q $intro2),'Info',NULL,0,1)")
  foreach ($d in $domains.Values) {
    $dk = 'CB_D{0:D2}' -f $d.Num; $qn = $d.Q; $i = $qn - 4
    $short = ($d.Name -replace '^(Low|Lack of|Avoidance of)\s+', '' -replace '\s+and\s+.*$', '')
    $drows.Add("('$dk',$($d.Num * 10),$(Q $d.Name),$(Q $short),$(Q $d.Summary),$(Q $d.Helpful))")
    $qrows.Add("('CB:Q$qn',N'3 Your reactions',$(100 + $qn * 10),'$qn',$(Q $d.Name),$(Q $d.Scenario),NULL,'Ranking','$dk',1,$(if ($qn -eq 4) { 1 } else { 0 }))")
    $o = 10; foreach ($opt in $formOptions[$i]) {
      $mo = $options[(Norm $opt)]
      if ($mo) {
        $band = if ($mo.Tendency -match '^(Emerging|Building|Thriving)\s*:') { $Matches[1] } else { @{ 2 = 'Emerging'; 4 = 'Building'; 6 = 'Thriving' }[[int]$mo.Score] }
        $arows.Add("('CB:Q$qn','O$o',$o,$(Q $opt),$($mo.Score),$(Q $band),$(Q $mo.Tendency),$(Q $mo.Pattern),$(Q $mo.Strategy))")
      } else { $arows.Add("('CB:Q$qn','O$o',$o,$(Q $opt),0,NULL,NULL,NULL,NULL)") }
      $o += 10
    }
  }
  $qrows.Add("('CB:Q19',N'4 Thank you',300,'19',N'Your feedback',N'Thank you for completing the reflection. Please feel free to provide any additional feedback below.',NULL,'LongText',NULL,0,1)")
  [void]$sb.AppendLine("insert @Q values`n" + ($qrows -join ",`n") + ";")
  [void]$sb.AppendLine("insert @A values`n" + ($arows -join ",`n") + ";")
  [void]$sb.AppendLine("insert @D values`n" + ($drows -join ",`n") + ";")
  [void]$sb.AppendLine(@"
begin tran
insert into QWS.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Description, Summary, StandardName, VersionMajor, VersionMinor, PublishStatusID,
       PublisherOrganisationsID, Price, Currency, PlaybookKind, RunMode, Created, CreatedBy)
values (@Active, @Org, @Lib, @Name,
        N'Real change isn''t just about knowing what to do: it''s about understanding what gets in the way. The Change Blockers Framework, developed by John Elford, identifies the hidden psychological, emotional and behavioural barriers that repeatedly prevent people from creating lasting change. 15 everyday scenarios; each response is ranked, and a personal summary shows where each blocker stands.',
        N'A reflection on the 15 Change Blockers, with a personal summary.', N'Diagnostic', 1, 0, QWS.KW('PublishStatus', 'Draft'), @Org, 0, 'GBP', 'Form', 'PerPerson', @Now, @By)
select top 1 @P = PlaybooksID from QWS.Playbooks where OrganisationsID = @Org and LevelID = @Lib and ShortName = @Name order by ID desc
insert into QWS.Playbooks_Dimensions (StatusID, OrganisationsID, PlaybooksID, DimensionKey, DimensionSet, Name, ShortName, DisplayOrder, Description, Guidance,
       ScoreFormula, MaxScore, IsIncluded, ChangedInVersion, Created, CreatedBy)
select @Active, @Org, @P, K, N'Blockers', Name, ShortName, Ord, Descr, Guid, '{RANK1} + 0.3 * {RANK2}', 7.2, 1, '1.0', @Now, @By from @D order by Ord
insert into QWS.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, QuestionKey, SectionName, DisplayOrder, QuestionNumber, Title, QuestionFormal, Question,
       Weighting, IsIncluded, ChangedInVersion, QuestionType, DimensionKey, IsRequired, PageBreak, Created, CreatedBy)
select @Active, @Org, @P, K, Sec, Ord, Num, Title, Formal, Plain, 1, 1, '1.0', QType, Dim, Req, PageBreak, @Now, @By from @Q order by Ord
insert into QWS.Playbooks_Answers (StatusID, OrganisationsID, PlaybooksID, Playbooks_QuestionsID, AnswerKey, AnswerOrder, AnswerFormal, Description, Score,
       RequiresComment, IsIncluded, ChangedInVersion, Band, Feedback, Advice, Created, CreatedBy)
select @Active, @Org, @P, q.Playbooks_QuestionsID, a.K, a.Ord, a.Formal, a.Descr, a.Score, 0, 1, '1.0', a.Band, a.Feedback, a.Advice, @Now, @By
from   @A a join QWS.Playbooks_Questions q on q.PlaybooksID = @P and q.QuestionKey = a.QK order by q.DisplayOrder, a.Ord
exec QWS.Notes_Log 'Playbooks', @P, N'Version 1.0 written from John Elford''s workbook (johnElford_Org_Change_Blockers_v1.1 Report.xlsx): 15 blockers, their scenarios and ranked options with score, tendency, pattern and strategy.', NULL, @By
commit
select concat('BUILD|', @P, '|', (select count(*) from QWS.Playbooks_Questions where PlaybooksID = @P), ' questions, ', (select count(*) from QWS.Playbooks_Answers where PlaybooksID = @P),
              ' answers, ', (select count(*) from QWS.Playbooks_Dimensions where PlaybooksID = @P), ' dimensions')
"@)
  Run $sb.ToString() 'build' | Where-Object { $_ -like 'BUILD|*' }
}

# ------------------------------------------------------------------------------------------------ check the scoring
if ($Check) {
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine(@"
set xact_abort on
declare @Org nvarchar(20) = (select OrganisationsID from QWS.Organisations where oLoginCode = 'QWSJERLS')
declare @Lib nvarchar(20) = (select top 1 PlaybooksID from QWS.Playbooks where OrganisationsID = @Org and ShortName = N'Change Blockers diagnostic' and QWS.KWName(LevelID) = 'Library' order by ID desc)
declare @W nvarchar(20), @S nvarchar(20), @Ans nvarchar(max), @Q nvarchar(20)
declare @x table (a int); declare @sess table (c1 nvarchar(20)); declare @res table (DimensionKey varchar(40), Name nvarchar(150), Score decimal(8,2), Band nvarchar(50), Questions int, Feedback nvarchar(2000), Advice nvarchar(2000))
declare @cmp table (Person int, DimensionKey varchar(40), Engine decimal(8,2), Excel decimal(8,2), Band nvarchar(50))
begin tran
exec QWS.Playbook_Manage 'CREATEWORKBOOK', @Lib, @inTitle = N'zz Change Blockers scoring check'
set @W = (select PlaybooksID from QWS.Playbooks where OrganisationsID = @Org and Title = N'zz Change Blockers scoring check')
"@)
  $p = 0
  foreach ($resp in $current) {
    $p++
    [void]$sb.AppendLine("exec QWS.Session_Manage 'START', @inPlaybookID = @W, @inGuestName = $(Q $resp.Name), @inGuestEmail = $(Q ("check$p@example.test")), @inConsent = 1")
    [void]$sb.AppendLine("set @S = (select top 1 Workbook_SessionsID from QWS.Workbook_Sessions where PlaybooksID = @W and GuestEmail = $(Q ("check$p@example.test")) order by ID desc)")
    for ($i = 0; $i -lt 15; $i++) {
      $qn = $i + 4
      $sel = ($resp.Rankings[$i] | ForEach-Object { "(select a.Playbooks_AnswersID from QWS.Playbooks_Answers a join QWS.Playbooks_Questions q on q.Playbooks_QuestionsID = a.Playbooks_QuestionsID where q.PlaybooksID = @W and q.QuestionKey = 'CB:Q$qn' and a.AnswerFormal = $(Q $_))" }) -join ", '|', "
      [void]$sb.AppendLine("set @Q = (select Playbooks_QuestionsID from QWS.Playbooks_Questions where PlaybooksID = @W and QuestionKey = 'CB:Q$qn'); set @Ans = concat($sel, '')")
      [void]$sb.AppendLine("insert @x exec QWS.Session_Manage 'RESPOND', @inSessionID = @S, @inQuestionID = @Q, @inAnswers = @Ans")
    }
    foreach ($k in 'Q1', 'Q2') { [void]$sb.AppendLine("set @Q = (select Playbooks_QuestionsID from QWS.Playbooks_Questions where PlaybooksID = @W and QuestionKey = 'CB:$k'); insert @x exec QWS.Session_Manage 'RESPOND', @inSessionID = @S, @inQuestionID = @Q, @inText = $(Q $(if ($k -eq 'Q1') { $resp.Name } else { "check$p@example.test" }))") }
    [void]$sb.AppendLine("set @Q = (select Playbooks_QuestionsID from QWS.Playbooks_Questions where PlaybooksID = @W and QuestionKey = 'CB:Q3'); set @Ans = (select a.Playbooks_AnswersID from QWS.Playbooks_Answers a where a.Playbooks_QuestionsID = @Q and a.AnswerFormal = $(Q $resp.Role)); insert @x exec QWS.Session_Manage 'RESPOND', @inSessionID = @S, @inQuestionID = @Q, @inAnswers = @Ans")
    [void]$sb.AppendLine("delete @res; insert @res exec QWS.Session_Manage 'SUBMIT', @inSessionID = @S")
    $vals = for ($i = 0; $i -lt 15; $i++) { "('CB_D{0:D2}', {1})" -f ($i + 1), $resp.Scores[$i] }
    [void]$sb.AppendLine("insert @cmp select $p, r.DimensionKey, r.Score, e.Excel, r.Band from @res r join (values $($vals -join ', ')) e (DimensionKey, Excel) on e.DimensionKey = r.DimensionKey")
  }
  [void]$sb.AppendLine(@"
select concat('CHECK|', count(*), ' scores compared, ', sum(case when abs(Engine - Excel) < 0.01 then 1 else 0 end), ' equal, ', sum(case when abs(Engine - Excel) >= 0.01 then 1 else 0 end), ' different') from @cmp
select top 10 concat('DIFF|person ', Person, ' ', DimensionKey, ': engine ', Engine, ', spreadsheet ', Excel) from @cmp where abs(Engine - Excel) >= 0.01 order by Person, DimensionKey
select concat('BANDS|', Band, ' ', count(*)) from @cmp group by Band
rollback
select concat('AFTER|test workbooks left: ', count(*)) from QWS.Playbooks where Title = N'zz Change Blockers scoring check'
"@)
  Run $sb.ToString() 'check' | Where-Object { $_ -match '^(CHECK|DIFF|BANDS|AFTER)\|' }
}
