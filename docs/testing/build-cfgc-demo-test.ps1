# Builds "CFGC test script - demo workbook and file import.docx" (and .pdf), in the test-script layout (Action /
# Response: what you will see, what you need to enter): part A a demo customer, the AR model, a demo workbook and the
# demo AR file through the five tabs; part B how merging two part files will work (Check a file, phase 2: not built).
# The files are made by build-cfgc-demo-files.ps1 (samples\cfgc-demo). Word COM. Keep ASCII.
#   powershell -ExecutionPolicy Bypass -File build-cfgc-demo-test.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'CFGC test script - demo workbook and file import.docx'
$title = 'CFGC demo: workbook, file import and merging files'
$version = 'CFGC 6.12.07.002 (7 Dec 2026)'
$ar = 'CFGC demo - AR transactions.xlsx'

$sections = [ordered]@{
'1. Get ready' = @(
  @("Sign in to CFGC as yourself. Check the version at the foot of the side menu",
    "'CFGC 6.12.07.002' (or later).", ''),
  @("Save the three demo files somewhere you can find them",
    "'$ar' (60 invoices, one sheet 'AR ledger'), 'CFGC demo - part 1 invoices.xlsx' and 'CFGC demo - part 2 payments.xlsx'. Open the AR file in Excel and look: headings Invoice_Number, CustomerID, Customer_Name, Country, Invoice_Currency, Invoice_Value, Invoice_Date, Due_Date, Terms_Of_Payment, Payment_Date, Payment_Method, Invoice_Status. Close it again (an open file can block the upload).", '')
)
'2. A demo customer (so the demo never mixes with a client''s data)' = @(
  @("Open Organisations and press 'Add customer'",
    "A dialog: 'A new customer account, at the top of its own tree...' with Organisation name, Town, Post code, Contact email.", ''),
  @("Fill it in and save",
    "CFGC Demo Client in the list, with its own company code (note it). Each organisation has its own data store, so nothing here touches EXN, Nova Forge or Seismic.",
    "Organisation name: CFGC Demo Client. Town and post code: any. Contact email: one of yours."),
  @("Open CFGC Demo Client",
    "Its record; the top bar now shows CFGC Demo Client. Everything from here happens in it.", '')
)
'3. The AR model and a demo workbook' = @(
  @("Open the Store and choose 'Account Receivable Analysis Model' (version 1.0, published)",
    "Its page; Actions include 'Download to your Library'.", ''),
  @("Actions, 'Download to your Library'",
    "It is in CFGC Demo Client's Library.", ''),
  @("In the Library, Actions on it, 'Create workbook'",
    "A dialog with 'Workbook name', 'A standing workbook...' and 'Fill it with sample answers, to see the reports in context'.", ''),
  @("Name it, tick 'Fill it with sample answers' and create it",
    "The workbook opens with its questions answered with sample answers (marked Sample data), so the reports have something to show.",
    "Workbook name: Demo AR workbook. Fill it with sample answers: ticked."),
  @("Look around the workbook: the questions, the Grid tab, the Notes",
    "Each question with its sample answer. Question 1 asks for 'transactional extracts from your financial system'; its answers: 'I have the data and am ready', 'No, I don't', 'I need a template'.", '')
)
'4. Upload the demo file (question 1)' = @(
  @("On question 1 choose 'I have the data and am ready'",
    "The upload appears under it: choose the file, then give its data date.", ''),
  @("Choose the file",
    "'Data date for this file *' asks for the date the data runs to.", "$ar"),
  @("Type the data date and press 'Upload and import'",
    "It reads the file (60 rows). This is CFGC Demo Client's first file, so it has no column map yet: the file shows as needing its columns mapped, with 'Map the columns'.", "Data date: 30/11/2026"),
  @("Press 'Map the columns'",
    "The column map: for each heading In the file, where it Goes to, what it is Stored as (text, date, number), its Length, Duplicate key, Load if empty, and its First values. Invoice_Date, Due_Date and Payment_Date are dates; Invoice_Value a number; the headings are the standard names the checks use, so nothing needs renaming.", ''),
  @("Press 'Import'",
    "The rows are imported into the file's staging area (not yet into the data). The five tabs below show: 1. Files, 2. Checks and rows, 3. Column map and load, 4. File summary, 5. Processed data.", '')
)
'5. The five tabs' = @(
  @("Tab 1. Files",
    "The file with its data date (30/11/2026), file date, status, Rows in file 60, Rows imported 60, and its History (uploaded, mapped, imported). 'Reject this file' would remove it.", ''),
  @("Tab 2. Checks and rows: press 'Run the checks'",
    "The standard checks run on every row. The demo file has one of each problem. Rejected (kept out of the data): 3.00 Due date before invoice date (INV-010004), 3.01a Invoice date missing (INV-010008), 3.04 Invoice value not a number (INV-010020, 'TBC'), 3.06 Payment date unreadable (INV-010028, '31/13/2026'), 3.07 Invoice number missing (sheet row 33), 3.08 Customer ID missing (INV-010036). Warnings (loaded, flagged): 3.02 Payment before invoice (INV-010012), 3.03 Value zero or negative (INV-010016, a credit note), 3.05 Far from the average (INV-010024, 98,500.00), 3.09 Invoice number repeated (INV-010040, two rows). The other rows pass.", ''),
  @("On tab 2, use the Rule filter and 'Go to row'",
    "Pick a rule to list only its rows; Go to row 25 shows INV-010024 and why it was flagged.", "Rule: 3.05; Go to row: 25."),
  @("Change a decision: Include the credit note (INV-010016), then Exclude it, then Include it again",
    "The Decision column changes each time; Undo is possible until the file is loaded. 'Exclude all' and 'Include' work the same for a whole rule.", ''),
  @("Press 'Next: the column map and load'",
    "Tab 3. Column map and load: the map you confirmed, 'Before you load' (what will be loaded), 'Process after loading' (ticked) and Load.", ''),
  @("Press Load",
    "'Loading the data store...', then 'Loaded. Processing: working out the calculations on every row...'. The file's status becomes Loaded and it is read-only (to change it, upload a replacement with the same file name or data date).", ''),
  @("Tab 4. File summary",
    "Rows in file 60, imported 60, loaded 54 (the 6 rejected rows are left out; the warned rows are in). 'Download the cleaned data store (CSV)': open it in Excel and check INV-010004, INV-010008, INV-010020, INV-010028, INV-010036 and the row with no invoice number are not there.", ''),
  @("Tab 5. Processed data",
    "The workbook's calculations on every loaded row (e.g. days to pay, ageing at the data date 30/11/2026, bands). 'Download this file's processed data (CSV)'; 'Process again' after a band or formula is changed in the playbook.", ''),
  @("Go back to question 1",
    "It shows 'Last loaded' with the file and its data date; it is ready for the next file.", '')
)
'6. Upload it again (a replacement)' = @(
  @("On question 1 upload the same file again, with the same data date",
    "It is recognised as the same file name and data date: the old file is shown as 'Being replaced'. Run the checks, then Load: the new copy replaces the old one (the data is not doubled: still 54 rows).", "$ar; Data date 30/11/2026")
)
'7. Merging two part files (Check a file, phase 2) - NOT BUILT YET' = @(
  @("Read this section as the plan, not a test",
    "Phase 1 of Check a file (Tools, Check a file: one file per check, kept apart from the workbook) is built. Merging part files is phase 2, agreed on 28 Nov but not built. These steps are how it will work, so we can agree them before it is built; the two part files are ready for it.", ''),
  @("Tools, Check a file, 'New check': tick 'Part of a series'",
    "A check that takes several part files of one ledger, e.g. invoices from one report and payments from another, and joins them into one file before any checks run.", "Name: Demo merge. Workbook: Demo AR workbook. Kind: Transactions. Part of a series: ticked."),
  @("Upload part 1, then part 2, each with the data date",
    "Each part is kept, not imported: the screen lists the parts and says nothing is merged until you confirm all of them are in. Each part must have both Invoice_Number and Invoice_Value (a part without either is refused).",
    "CFGC demo - part 1 invoices.xlsx (61 rows: Invoice_Number, Invoice_Value, CustomerID, Customer_Name, Country, Invoice_Currency, Invoice_Date, Due_Date, Terms_Of_Payment). CFGC demo - part 2 payments.xlsx (35 rows: Invoice_Number, Invoice_Value, Payment_Date, Payment_Amount, Payment_Method, Payment_Reference). Data date 30/11/2026 for both."),
  @("Confirm 'All the files are in' and merge",
    "Rows are joined on invoice number + invoice value. What the demo files should show: most invoices combine with their payment (one row each with both parts' columns); INV-010007 (3,038.57) has two part-payments: amounts added up (1,519.29 + 1,519.28), the later date kept; the payment written ' inv 010017' still matches INV-010017 (spaces, capitals and leading zeros ignored); INV-010003 -150.00 is a credit note: same number, different value, so its own row; invoices with no payment are kept with the payment columns empty (unpaid); the payment INV-019999 has no invoice: kept and listed as unmatched.", ''),
  @("The merged file then goes through the same tabs",
    "The column map, the checks (rows the merge left incomplete are flagged), load, the file summary, and the processed data, which you download with 'Download this file's processed data (CSV)'.", '')
)
}

$summary = 'Part A takes a demo customer through the CFGC Account Receivable Analysis Model: download it from the Store, create a demo workbook with sample answers, upload a demo AR file on question 1, map its columns, run the checks (the file has one of each standard problem, so every check is seen), load it, read the file summary and the processed data, and replace the file. Part B describes how two part files (invoices, payments) will be merged in Check a file: that is phase 2, not built yet, and the two part files for it are ready.'

$before = @(
  'Use a new demo customer (section 2), never EXN or another client: each organisation has one data store, and the demo file would load into it.',
  'The demo files are made up: customers, invoice numbers and amounts are not real.',
  'Section 7 is a plan for the merge (phase 2 of Check a file), not yet a test: it is there so we can agree how it works before it is built.',
  'Mark each step Pass or Fail. For a Fail, note what you saw (a screenshot helps).'
)

# the look of the earlier test scripts: Calibri, dark blue headings, a light blue table heading row, dark grey text;
# what you see on the screen (written 'like this' above) in bold, without the quote marks
$Blue = 31 + 78 * 256 + 121 * 65536        # #1F4E79
$Ink  = 0x222222
$Grey = 0x666666
$Head = 220 + 230 * 256 + 241 * 65536      # #DCE6F1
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
