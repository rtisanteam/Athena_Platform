# Builds "Athena-CE demo - CMMC 2.0.docx" (and .pdf), in the test-script layout (Action / Response: what you will see,
# what you need to enter). Rab, 8 Dec 2026: "not a complete demo, just a couple of areas with file uploads and
# prefilled questions so the summary can be seen ... just for the CMMC playbook". With The Firm Ltd: a CMMC 2.0
# workbook pre-filled from an ISO 27001 workbook (through CMMC's link to NIST SP 800-171 and the ISO-to-NIST mappings),
# evidence uploaded on ten requirements from the sample files, then the summary. Steps that show the NIST work are
# shaded gold and marked NIST. Numbers checked on the laptop on 8 Dec 2026 (rolled back). Word COM. Keep ASCII.
#   powershell -ExecutionPolicy Bypass -File build-ace-demo-test.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'Athena-CE demo - CMMC 2.0.docx'
$title = 'Athena-CE demo: CMMC 2.0 pre-filled, with evidence'
$version = 'Athena-CE 6.12.07.005 (8 Dec 2026)'
$s = 'Demo Client - '

$sections = [ordered]@{
'1. Get ready' = @(
  @("Sign in to Athena-CE as yourself, in the detailed view (the menu under your name), then Organisations, The Firm Ltd",
    "The top bar shows The Firm Ltd (company code ACEFIRM).", ''),
  @("Have the evidence files to hand (docs\testing\samples\ace)",
    "Ten made-up files for 'Demo Client': policies (Acceptable Use IS-02, Password Policy IS-07, Standard Device Build IT-03, as PDF) and system reports (device inventory, admin accounts, MFA registration, device configuration, firewall rules, anti-malware status, as CSV).", '')
)
'2. The playbooks' = @(
  @("Store: open CMMC 2.0",
    "CMMC Level 1 and 2: scope and level, the 110 NIST SP 800-171 requirements family by family (AC Access Control, IA Identification and Authentication, CM Configuration Management ...), the 17 Level 1 practices marked L1, and the annual affirmation. Each requirement is answered Met, Partly met (on the POA&M), Not met or Not applicable.", ''),
  @("Look at a requirement, e.g. AC.L1-3.1.1 Authorised access only",
    "A link chip 'NIST SP 800-171 3.1.1': 110 of CMMC's questions are linked to the NIST SP 800-171 playbook, not copied, so when NIST changes CMMC takes it in a new version. 'Also covers:' lists the ISO 27001 and Cyber Essentials controls mapped to the requirement.", '', 'NIST'),
  @("Download CMMC 2.0 and ISO/IEC 27001:2022 to the Library (each: Actions, 'Download to your Library')",
    "Both in The Firm Ltd's Library.", ''),
  @("ISO 27001 in the Library, 'Create workbook', tick 'Fill it with sample answers'",
    "All 121 questions answered (sample answers): the ISO 27001 work the client has already done, to reuse for CMMC.", "Workbook name: ISO 27001 - 2026 review. Fill it with sample answers: ticked.")
)
'3. Pre-filled answers' = @(
  @("CMMC 2.0 in the Library, 'Create workbook', sample answers NOT ticked",
    "An empty CMMC workbook: 118 questions, none answered.", "Workbook name: CMMC 2.0 - The Firm Ltd.", 'NIST'),
  @("In the CMMC workbook, Actions, 'Pre-fill from other workbooks'",
    "'Pre-fill from your other workbooks': 105 of the 118 can be proposed from the ISO 27001 workbook, each with its Proposed answer and From (the ISO control and its answer). They arrive through CMMC's link to NIST SP 800-171 and Athena-CE's ISO-to-NIST mappings; those marked 'the same requirement' match exactly, the rest are partial matches (at most the half-way answer). E.g. AC.L2-3.1.4 Separation of duties: Met, from A.5.3 Segregation of duties.", '', 'NIST'),
  @("Press 'Propose these answers'",
    "'105 answer(s) proposed: confirm each one in the workbook.' They show in amber, unfolded, each with 'Proposed from ISO 27001 - 2026 review. Confirm it, or choose another answer.'", '', 'NIST'),
  @("Confirm a few in AC Access Control (press Confirm on each)",
    "'Answer confirmed.' Each is now answered and counts. A proposed answer never counts until someone confirms it: the assessor stays in charge.", '', 'NIST'),
  @("Look at what is left",
    "The scope and affirmation questions and the requirements no ISO control covers have nothing proposed: those are the gaps to work on.", '', 'NIST')
)
'4. Evidence uploads' = @(
  @("S4 Assets in scope: choose the answer that gives them, upload the asset inventory",
    "The file is kept on the answer, with a link to open it. (The network diagram can wait.)", "File: ${s}Device inventory 2026-11-28.csv"),
  @("AC.L1-3.1.1 Authorised access only: choose Met (or confirm a proposed Met), upload the evidence",
    "'Upload evidence (a document, report or screenshot)': the file is kept on the answer, with a link.", "File: ${s}Acceptable Use Policy IS-02.pdf"),
  @("AC.L2-3.1.5 Least privilege: Met, upload", "As above.", "File: ${s}Admin accounts 2026-11-28.csv"),
  @("AC.L2-3.1.8 Limit failed sign-ins: Met, upload", "As above (the policy locks an account after 5 failed attempts).", "File: ${s}Password Policy IS-07.pdf"),
  @("IA.L2-3.5.3 Multi-factor authentication: Met, upload", "As above.", "File: ${s}MFA registration 2026-11-28.csv"),
  @("IA.L2-3.5.7 Password complexity: Met, upload", "As above.", "File: ${s}Password Policy IS-07.pdf"),
  @("CM.L2-3.4.1 Baselines and inventory: Met, upload", "As above.", "File: ${s}Standard Device Build IT-03.pdf"),
  @("CM.L2-3.4.2 Security settings enforced: Met, upload", "As above.", "File: ${s}Device configuration 2026-11-28.csv"),
  @("SC.L1-3.13.1 Boundary protection: Met, upload", "As above.", "File: ${s}Firewall rules 2026-11-28.csv"),
  @("SI.L1-3.14.2 Malicious code protection: Met, upload", "As above.", "File: ${s}Anti-malware status 2026-11-28.csv"),
  @("Open one of them and press the file's link",
    "The file opens (or downloads): the evidence stays with the answer for the assessor.", '')
)
'5. The summary' = @(
  @("Open the CMMC workbook's Executive summary",
    "The workbook's score and risk by family (AC, IA, CM, SC, SI ...) from the confirmed answers, the requirements not met or partly met (the POA&M to work on), and those still to answer. Proposed answers not yet confirmed do not count.", ''),
  @("Confirm more proposed answers, then open the summary again",
    "The scores move as each is confirmed.", '', 'NIST'),
  @("Open the workbook's Grid tab",
    "Every requirement and its answer in one table.", '')
)
}

$summary = 'A short Athena-CE demo with CMMC 2.0, for The Firm Ltd: download CMMC 2.0 and ISO 27001; fill an ISO 27001 workbook with sample answers; create a CMMC workbook and pre-fill it from ISO (105 of 118 proposed, to confirm); upload evidence on ten requirements from the sample files; then the Executive summary and the Grid. Gold rows marked NIST show the NIST work: CMMC built on NIST SP 800-171 by link, and answers carried over through the ISO-to-NIST mappings.'

$before = @(
  'Work in The Firm Ltd, never a client: what is made here stays in its Library and Workbooks.',
  'Gold rows marked NIST are the NIST highlights. The number (105 of 118 proposed for CMMC) was checked on the laptop with the same playbooks on 8 Dec 2026.',
  'To run it again from clean, delete the two workbooks (Workbooks, Actions, Delete workbook).',
  'Mark each step Pass or Fail. For a Fail, note what you saw (a screenshot helps).'
)

# the look of the earlier test scripts: Calibri, dark blue headings, a light blue table heading row, dark grey text;
# what you see on the screen (written 'like this' above) in bold, without the quote marks
$Blue = 31 + 78 * 256 + 121 * 65536        # #1F4E79
$Ink  = 0x222222
$Grey = 0x666666
$Head = 220 + 230 * 256 + 241 * 65536      # #DCE6F1
$Gold = 0xDDF5FF      # #FFF5DD, a light gold (BGR)
$Amber = 0x00639A     # #9A6300 (BGR)
$open = [char]0x00AB; $close = [char]0x00BB
function Mark([string]$s) { [regex]::Replace($s, "(?<=^|[\s(])'([^']+?)'(?=[\s.,;:)!?]|$)", "$open`$1$close") }


$word = New-Object -ComObject Word.Application
$word.Visible = $false
try {
    $doc = $word.Documents.Add()
    $doc.Styles.Item('Normal').Font.Name = 'Calibri'
    $doc.Styles.Item('Normal').Font.Size = 10.5
    $doc.Styles.Item('Normal').Font.Color = $Ink
    $doc.Styles.Item('Normal').ParagraphFormat.SpaceAfter = 4
    foreach ($h in @(@('Heading 1', 20), @('Heading 2', 14))) {
        $st = $doc.Styles.Item($h[0]); $st.Font.Name = 'Calibri'; $st.Font.Size = $h[1]; $st.Font.Bold = 1; $st.Font.Color = $Blue
        $st.ParagraphFormat.SpaceBefore = 14; $st.ParagraphFormat.SpaceAfter = 6
    }
    $sel = $word.Selection
    function Para($text, $style) {
        $sel.Style = $doc.Styles.Item($style)
        $sel.TypeText($text)
        $sel.TypeParagraph()
    }
    Para $title 'Heading 1'
    Para "$version   Tester: ____________________   Date: ____________" 'Normal'
    Para 'Summary' 'Heading 2'
    Para (Mark $summary) 'Normal'
    Para 'Before you start' 'Heading 2'
    foreach ($b in $before) { $sel.Range.ListFormat.ApplyBulletDefault(); $sel.TypeText($b); $sel.TypeParagraph() }
    $sel.Range.ListFormat.RemoveNumbers()

    foreach ($name in $sections.Keys) {
        Para $name 'Heading 2'
        $sel.Style = $doc.Styles.Item('Normal')
        $steps = $sections[$name]
        $t = $doc.Tables.Add($sel.Range, $steps.Count + 1, 2)
        $t.Borders.Enable = 1
        $t.Borders.InsideColor = 0xBFBFBF; $t.Borders.OutsideColor = 0xBFBFBF
        $t.Range.Font.Size = 9.5
        $t.Range.ParagraphFormat.SpaceAfter = 2
        $t.TopPadding = 2; $t.BottomPadding = 2
        $t.PreferredWidthType = 2; $t.PreferredWidth = 100
        $t.Columns.Item(1).PreferredWidthType = 2; $t.Columns.Item(1).PreferredWidth = 36
        $t.Columns.Item(2).PreferredWidthType = 2; $t.Columns.Item(2).PreferredWidth = 64
        $t.Cell(1, 1).Range.Text = 'Action'
        $t.Cell(1, 2).Range.Text = 'Response'
        $t.Rows.Item(1).Range.Font.Bold = 1
        $t.Rows.Item(1).Shading.BackgroundPatternColor = $Head
        $t.Rows.Item(1).HeadingFormat = -1
        for ($i = 0; $i -lt $steps.Count; $i++) {
            $s = $steps[$i]
            $num = ($name -split '\.')[0] + '.' + ($i + 1)
            $t.Cell($i + 2, 1).Range.Text = "$num   $(Mark $s[0])"
            $nr = $t.Cell($i + 2, 1).Range; $nr.SetRange($nr.Start, $nr.Start + $num.Length); $nr.Font.Bold = 1; $nr.Font.Color = $Blue
            # a step that shows the NIST work: the row shaded gold and marked NIST after its number
            if ($s.Count -gt 3 -and $s[3] -eq 'NIST') {
                $t.Rows.Item($i + 2).Shading.BackgroundPatternColor = $Gold
                $nt = $t.Cell($i + 2, 1).Range; $nt.SetRange($nt.Start + $num.Length, $nt.Start + $num.Length); $nt.InsertAfter('  NIST')
                $nt.SetRange($nt.Start, $nt.Start + 6); $nt.Font.Bold = 1; $nt.Font.Color = $Amber
            }
            $text = "What you will see`r$(Mark $s[1])"
            if ($s[2]) { $text += "`rWhat you need to enter`r$(Mark $s[2])" }
            $text += "`rResult:   Pass  /  Fail      Notes:"
            $t.Cell($i + 2, 2).Range.Text = $text
            foreach ($p in $t.Cell($i + 2, 2).Range.Paragraphs) {
                $pt = $p.Range.Text.Trim([char]13, [char]7, ' ')
                if ($pt -eq 'What you will see' -or $pt -eq 'What you need to enter') {
                    $p.Range.Font.Bold = 1; $p.Range.Font.Color = $Blue; $p.Range.Font.Size = 9
                    if ($pt -eq 'What you need to enter') { $p.SpaceBefore = 4 }
                }
                if ($pt -like 'Result:*') { $p.Range.Font.Color = $Grey; $p.Range.Font.Italic = 1; $p.SpaceBefore = 6 }
            }
        }
        $sel.EndKey(6) | Out-Null   # after the table
    }

    # what is on the screen: bold, and the marks taken away
    $f = $doc.Content.Find
    $f.ClearFormatting(); $f.Replacement.ClearFormatting()
    $f.Replacement.Font.Bold = 1
    [void]$f.Execute("$open(*)$close", $false, $false, $true, $false, $false, $true, 1, $true, '\1', 2)

    if (Test-Path $out) { Remove-Item $out -Force }
    $doc.SaveAs2([string]$out, 16)
    $pdf = [IO.Path]::ChangeExtension($out, '.pdf')
    if (Test-Path $pdf) { Remove-Item $pdf -Force }
    $doc.SaveAs2([string]$pdf, 17)
    $doc.Close(0)
    "Wrote $out"
    "Wrote $pdf"
}
finally {
    $word.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
