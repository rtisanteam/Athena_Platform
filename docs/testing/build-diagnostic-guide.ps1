# Builds "Athena-CE guide - building a diagnostic.docx" (and .pdf): a step-by-step guide, in the test-script layout
# (Action / Response: what you will see, what you need to enter), to building a Change Blockers style diagnostic in the
# forms builder for the ACE demo organisation, with its questions, answer options, scores, bands, feedback, the scoring
# (pillars and an overall score) and the charts, then taking it and reading the results. Word COM. Keep ASCII.
#   powershell -ExecutionPolicy Bypass -File build-diagnostic-guide.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'Athena-CE guide - building a diagnostic.docx'
$url = 'the Athena-CE portal'
$title = 'Building a diagnostic in the forms builder'
$version = 'Athena-CE 6.12.07.002 (7 Dec 2026)'

$sections = [ordered]@{
'1. Get ready' = @(
  @("Sign in to Athena-CE as yourself. Check the version at the foot of the side menu",
    "'Athena-CE 6.12.07.002' (or later). In the side menu, under Dashboard: 'Courses and apps' and 'My results' (new in this version).", ''),
  @("Open Organisations and choose ACE-DemoClient (company code ACEDEMO)",
    "The ACE-DemoClient record; the top bar now shows ACE-DemoClient. Everything you make from here belongs to ACE-DemoClient, the organisation that authors the demo playbooks.", ''),
  @("Have your question sheet to hand",
    "For each pillar: the Pillar (e.g. Governance & Accountability), the Scenario, and six answers A to F, each with its Answer Points (2, 4 or 6), Scoring Interpretation (Recognising, Exploring, Engaging), What This Means and What You Could Do Better. This guide builds the first pillar from your sheet and a second one to test the sums; the other six are the same steps again.", '')
)
'2. Create the diagnostic' = @(
  @("Open Courses and apps and press 'New course or app'",
    "A dialog 'A new course or app' with Name, Kind and 'Summary (one line, on its card)'.", ''),
  @("Fill it in and press 'Create and open the builder'",
    "The forms builder for your diagnostic: its name at the top, 'Forms builder - App - version 1.0 - 0 questions on 0 page(s)', buttons 'Settings' and 'Its playbook page', and five tabs: Questions, Scoring, Summaries, Preview, Workbooks.",
    "Name: Cyber Leadership Readiness. Kind: App (a form, a diagnostic). Summary: Eight short scenarios on how your leadership team handles cyber risk. Your summary shows where you are strongest and where to focus first."),
  @("Press 'Settings', write the longer description and press 'Save settings'",
    "'Saved.' The description is what 'More about it' shows on its card.", "Description (More about it): a paragraph about the diagnostic, e.g. who it is for and that it is a reflection, not an audit.")
)
'3. The pillars (Scoring tab)' = @(
  @("Open the Scoring tab and press 'Add one'",
    "A 'New' panel on the right: Name, Short name (charts), Set, How it scores (Score formula, with a green tick and what it means), Top of the scale, Colour, Bands (optional), About it, A helpful response.", ''),
  @("Make the first pillar and press Save",
    "It appears on the left under 'Pillars', reading '{AVG} - 0 question(s) - out of 6'. With one question per pillar, {AVG} is simply that question's points. Leave Bands empty: the band then comes from the answer the person chose (Recognising, Exploring or Engaging), as on your sheet.",
    "Name: Governance & Accountability. Short name: Governance. Set: Pillars. Score formula: leave empty (or press the {AVG} chip). Top of the scale: 6. About it: what this pillar covers (the summary shows it). A helpful response: one line on what good looks like."),
  @("Press 'Add one' again and make a second pillar",
    "Two pillars under 'Pillars'.", "Name: Incident Readiness. Short name: Incidents. Set: Pillars. Top of the scale: 6. (Later, the other six pillars the same way.)"),
  @("Press 'Add one' and make the overall score",
    "Under 'How it scores', open 'Others' scores' and choose 'Average of Pillars': the formula becomes {DAVG:Pillars} and the green tick reads that it is the average of the Pillars. Save: it appears under its own set, 'Overall'.",
    "Name: Overall readiness. Short name: Overall. Set: Overall. Formula: {DAVG:Pillars}. Top of the scale: 6. Bands: Recognising: <= 2.5 | Exploring: <= 4.5 | Engaging: otherwise"),
  @("Try a wrong formula: type {AVG} + hello in a pillar's formula",
    "A red error under the formula (only scores, numbers and sums are allowed) and Save is switched off. Put it back to empty.", "{AVG} + hello, then clear it.")
)
'4. The questions (Questions tab)' = @(
  @("Open the Questions tab and click 'Information' on the left",
    "An Information block on the form (text to read, no answer), selected, with its settings on the right.", ''),
  @("Fill in the welcome and press Save",
    "The block shows its heading on the form.", "Heading: Before you start. The text to read: e.g. there are no right or wrong answers; choose the response most like what you would actually do."),
  @("With the welcome selected, click 'Single choice'",
    "A single-choice question added after it, with two options to start from, selected. (Drag a type onto the form to put it exactly where you want.)", ''),
  @("Fill in the first scenario and press Save",
    "On the form: '1. You're chatting with another business leader...', and under it 'Single choice - 2 options - Governance'.",
    "The question, as people see it: the Scenario from your sheet. Number: 1. Section: Governance & Accountability. Its own name: Governance & Accountability. Counts towards: Governance & Accountability. Required: on. Starts a new page: on."),
  @("Options: type answer A in the first option and its points, then answer B in the second",
    "Each changed option is highlighted and the button reads 'Save options (2)'.", "A. You make a mental note of what they have said... / 2. B. You mention the conversation to a fellow business leader... / 2."),
  @("Press 'Add an option' four times and fill in C to F",
    "Six options in order. Use the up and down arrows to reorder them if needed.", "C / 4, D / 4, E / 6, F / 6 with their wording from your sheet."),
  @("Open answer A's details (the arrow at its right) and fill them in",
    "Band (e.g. Emerging), Tendency, 'What it says about the person (pattern)', 'What to try (strategy)', and 'Delete this option'.",
    "Band: Recognising. What it says about the person: your 'What This Means' text. What to try: your 'What You Could Do Better' text. Tendency: leave empty, or a short label."),
  @("Do the same for B to F, then press 'Save options'",
    "'Saved.' The button goes back to 'Save options'. Bands: A and B Recognising, C and D Exploring, E and F Engaging.", "Each answer's band, pattern and strategy from your sheet."),
  @("Add the second question the same way, for Incident Readiness",
    "'2. ...' on its own page, counting towards Incident Readiness, with its options, points and texts.", "A scenario and six answers of your own (or from your sheet when ready); Counts towards: Incident Readiness."),
  @("Optional: add a Long text question at the end, and save it",
    "A box for comments; what people write shows on their summary as their comments, and in All answers.", "The question: Any comments on this diagnostic? Required: off. Starts a new page: on."),
  @("Back on the Scoring tab",
    "Governance & Accountability and Incident Readiness each read '1 question(s)'.", '')
)
'5. Try it (Preview tab)' = @(
  @("Open the Preview tab",
    "'Exactly what people see, page 1 of 4. Nothing you answer here is saved.' The welcome on page 1, with Next.", ''),
  @("Press Next and look at the first scenario",
    "The section heading Governance & Accountability, the scenario, and the six answers to pick one from (scores are never shown to people).", ''),
  @("Go to the last page",
    "'Submit (not in a preview)', greyed out. To change anything, go back to the Questions tab; 'Start again' clears the preview.", '')
)
'6. The charts (Summaries tab)' = @(
  @("Open Summaries and press 'New personal summary'",
    "A preview with a made-up person: a radar chart (Your results), At a glance, and One by one (the result cards); on the right: Name, For (Each person), 'The one shown', and Items.", ''),
  @("Click the radar in the preview and set 'Which' to Pillars",
    "The radar shows the two pillars only (Overall is left out of it, as it is the average of them).", "Which: Pillars."),
  @("Add a tile: under Items press 'Tile', choose 'The overall (average) score', Which: Overall, width a quarter",
    "A tile showing the made-up person's overall score out of 6.", ''),
  @("Try other charts: click the radar and change Chart to Bars, then 'Bands, donut'",
    "The preview changes with each. Choose the one you like (Radar (filled) is the Change Blockers look).", ''),
  @("Optional: on any item switch 'Show the scores' off",
    "That item shows bands and wording only, no numbers.", ''),
  @("Name it and press 'Save the summary'",
    "'Saved.' It appears as a chip at the top with a star (the one shown).", "Name: Your cyber leadership summary. The one shown: on."),
  @("Press 'New group summary', set the radar's Which to Pillars, and save it",
    "The administrators' view on Responses: People, Overall, Strongest and Where to focus first tiles, the average radar and how people spread across the bands.", "Name: Leadership team overview. For: The group (administrators). The one shown: on.")
)
'7. Offer it and take it' = @(
  @("Press 'Its playbook page', then Actions, 'Create workbook'",
    "A workbook made from the design (what people actually take). It shows on Courses and apps with Start.", ''),
  @("Open Courses and apps, press Start on Cyber Leadership Readiness, tick the box and press Begin",
    "The first page (Before you start); Next takes you through each scenario.", "Tick 'I agree to my answers being kept...'."),
  @("Answer: choose A (2 points) for Governance and F (6 points) for Incident Readiness, and Submit",
    "Your summary. Check the sums: Governance & Accountability 2, band Recognising, with A's pattern and strategy; Incident Readiness 6, Engaging, with F's texts; Overall readiness (2 + 6) / 2 = 4, band Exploring.", "A, then F."),
  @("Take it again (Start again on its card) and choose C (4) and C (4)",
    "Governance 4 Exploring, Incidents 4 Exploring, Overall 4 Exploring. My results lists both attempts.", '')
)
'8. Read the results (Responses)' = @(
  @("On its card press Responses",
    "The counts, the 'Whose results are shown' panel, the group summary, Each person, and All answers.", ''),
  @("Pick yourself under 'Whose results are shown'",
    "Your own chart and cards, and your comments if you wrote any.", ''),
  @("Look at All answers, then press 'Download to Excel'",
    "Your two attempts with each answer in words; the Excel file has Answers, Results (each pillar and Overall, with score and band) and Questions.", '')
)
'9. Changing it later' = @(
  @("In the forms builder change an option's wording or points and save",
    "Saved in the design. The workbook people take is not changed yet.", ''),
  @("Open the Workbooks tab, tick 'Bring them up to date' and press the button",
    "The workbook takes the change: people taking it from now on see it. Results already worked out stay as they were (an administrator can work them out again).", ''),
  @("Optional: show it on the public page (Workbooks tab, 'On the public page')",
    "Settings to show it on ACE-DemoClient's public page (needs a public page on the Organisation record, a group and what its card says).", '')
)
}

$summary = 'How to build a diagnostic like Change Blockers in the forms builder, for the ACE-DemoClient organisation: its pillars and an overall score (Scoring), scenario questions with six answers A to F, each with points, a band and supportive feedback (Questions), what people see (Preview), the charts on each person''s summary and the group summary (Summaries), then offering it, taking it, checking the sums and reading everyone''s answers. Your question sheet maps on to it like this: Pillar = a pillar on the Scoring tab and the question''s Section; Scenario = the question; Answer text = an option; Answer Points = its score; Scoring Interpretation = its Band; What This Means = What it says about the person (pattern); What You Could Do Better = What to try (strategy).'

$before = @(
  'Sign in as yourself (Portal Admin) and work in ACE-DemoClient, the organisation that authors the demo playbooks.',
  'Build two pillars first and test them end to end (sections 2 to 8); then add the other six pillars and questions the same way.',
  'Each change in the builder is saved as you press Save; nothing reaches people until you create a workbook, and later changes reach it when you bring it up to date.',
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
