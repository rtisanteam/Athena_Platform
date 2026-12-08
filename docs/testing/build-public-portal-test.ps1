# Builds "QwikWins test script - public portal.docx" (and .pdf) in Rab's test-script layout: a title, a summary, then per
# area an Action / Response table (Response: "What you will see", "What you need to enter"). Word COM. Keep ASCII.
#   powershell -ExecutionPolicy Bypass -File build-public-portal-test.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot 'QwikWins test script - public portal.docx'
$url = 'https://portal.qwikwins.com'

# each step: Action, what you will see, what you need to enter ('' = nothing)
$sections = [ordered]@{
'1. The public page, as a visitor (not signed in)' = @(
  @("Sign out of QwikWins (or use a private browser window). Open $url/jerls",
    "The JE-Recovery Learning System page in the portal's own style: a white bar across the top with the RLS logo and name on the left and 'Sign in' and 'Register to stay up to date' on the right. Below it the welcome: the title 'Recovery is a process you learn', two paragraphs about recovery being learned, and the Carl Rogers quote in a gold-edged box. Below: 'Browse our public catalogue', the line 'Choose what you would like to develop from the list.' and a dropdown under it, lined up with the banner. No cards yet. Then 'Contact us' (the website) and 'Comments and feedback'. At the foot: 'Powered by QwikWins 6.12.07.001'.",
    ''),
  @("Open $url/welcome/JERLS, then $url/JERLS (capitals)",
    "The same page both times.", ''),
  @("Open $url/nosuchpage",
    "'This page is not available. Check the address, or contact the organisation that gave it to you.'", ''),
  @("In the dropdown, choose 'Change Blockers (16)'",
    "The page reloads with the Change Blockers introduction in a white panel (three paragraphs: change is hard ..., start with the free diagnostic ..., a module for each of the 15 ... is coming soon). Then 16 cards like those under Courses and apps: first 'The Change Blockers diagnostic' (a teal header with App and Free; 19 questions, about 10 minutes, a Start button), then the 15 module courses (a purple header with Course and 'Coming soon - Cost TBC'; an orange 'Coming soon' in place of Start). Long descriptions show five lines and 'Read more'; pressing it shows the whole text and 'Show less' folds it again.",
    "Choose 'Change Blockers (16)'."),
  @("Choose 'Choose what you are interested in...' again",
    "The introduction and the cards disappear.", ''),
  @("Comments and feedback: press Send with nothing typed",
    "A red message: 'Write a comment first.'", ''),
  @("Type an email that is not an address, a comment, and Send",
    "'That email address does not look right.'", "Email: rab-at-test; Comment: anything."),
  @("Type a name, your email and a comment, and Send",
    "'Thank you: we have your comment.' in place of the form.", "Name, email and a short comment (you will see it again in test 4.8)."),
  @("Open the page on a phone, or make the browser window narrow",
    "The logo sits above the title; the cards stack one per row; nothing runs off the side.", '')
)
'2. Registering from the page' = @(
  @("On $url/jerls press 'Register to stay up to date'",
    "A Register card with the JE-Recovery Learning System name at the top, fields First name, Last name, Email address, and a tick box: 'I agree that JE-Recovery Learning System keeps my details and answers, and may contact me about its courses.'", ''),
  @("Press Register with nothing filled in",
    "Messages under each field: 'Your first name.', 'Your last name.', 'Your email address.', 'Tick the box to agree, so we can keep your answers.'", ''),
  @("Fill in the fields but leave the box unticked, and Register",
    "'Tick the box to agree, so we can keep your answers.'", "A test name, and an email address you can use for testing (e.g. one of yours with +test1 before the @)."),
  @("Tick the box and Register",
    "'Confirm it is you': 'Your code for <your email>. It lasts 10 minutes.' and a green box 'Your code is 123456' (six digits; shown on screen until email is set up).", ''),
  @("Type a wrong code (e.g. 000000) and Confirm",
    "'That code is not correct.'", "000000"),
  @("Press 'Show a new code'",
    "A different six-digit code.", ''),
  @("Type the code shown and Confirm",
    "The QwikWins 'Set your password' page.", "The six-digit code."),
  @("Choose a password and save it",
    "Your new member Dashboard: 'Welcome, <first name>'; 0 In progress, 0 Completed, 1 Courses and apps available; 'Not tried yet' lists only the Change Blockers diagnostic; a line '15 more are coming soon: see them.' The top bar shows JE-Recovery Learning System; the side menu has only Dashboard, Courses and apps, My results; at the foot of the side menu the JE-Recovery Learning System logo, then 'QwikWins 6.12.07.001'.",
    "A password of 10 or more characters, twice. Leave 'Current password' empty."),
  @("Open Courses and apps",
    "The diagnostic first (App, Free, Start). The 15 domain courses show 'Coming soon - Cost TBC' at the top of the card, the course text, and an orange 'Coming soon' chip in place of a Start button.", ''),
  @("Start the diagnostic, answer it and submit",
    "Your personal summary (see test 6 for the scores switch).", "Tick the consent, then your answers."),
  @("Sign out. On $url/jerls register again with the same email",
    "'You are already registered with this email address: sign in instead.' with a Sign in link.", "The same names and email, ticked.")
)
'3. Signing in from the page' = @(
  @("On $url/jerls press 'Sign in'",
    "A Sign in card asking for Email address and Password (no company code or user ID). Links: Back, 'Not registered yet? Register'.", ''),
  @("Sign in with the right email and a wrong password",
    "'Sign-in failed.'", "Your test email; a wrong password."),
  @("Sign in with an email that is not registered",
    "'Sign-in failed.' (the same words, so nobody can find out who is registered).", "Any other email; any password."),
  @("Sign in with the right email (try it in capitals) and password",
    "Your member Dashboard.", "Your test email in capitals; the password from test 2."),
  @("While signed in, open $url/jerls",
    "The bar shows one button, 'My courses and apps', in place of Sign in and Register; on the cards, the diagnostic shows Open, which takes you to it under Courses and apps.", ''),
  @("Sign in five times in a row with a wrong password",
    "After the fifth, the account is locked for 15 minutes (as for every QwikWins login).", "Wrong passwords. (Optional: skip if you do not want to wait.)")
)
'4. The administrator: the Public page tab' = @(
  @("Sign in as yourself (QWSADMIN). Open $url/org/QWSJERLS/public",
    "The JE-Recovery Learning System record on its last tab, 'Public page': a switch 'The page is on ...', Address code JERLS ('The page: /welcome/JERLS'), Title, Welcome message, the quote and who said it, contact fields, 'Visitors can register themselves', 'Visitors can leave comments', 'People who register join' (JE-Recovery Learning System). On the right: the address, and 'Registered from the page' with the number of people (at least 1 after test 2). An 'Open the page' button at the top right: it opens the page in a new tab as a visitor sees it, with a yellow note 'This is the page as a visitor sees it. You are signed in ...'", ''),
  @("Change the address code to www and click away from the field",
    "Under the field: 'That address code is kept for the portal itself: choose another.' Try 'store' (same message) and 'JE RLS' ('letters, digits and hyphens only').",
    "www, then store, then JE RLS."),
  @("Put the code back to JERLS, change a word in the welcome message and in the quote, and press 'Save the page'",
    "'The public page is saved.' Open the page: your changes show. Change them back and save again.", "Your edits, then the original words."),
  @("Groups on the page: change a word in the Change Blockers introduction and Save",
    "'Saved.' On the page, choose Change Blockers: the new words show. Change it back.", "Your edit, then the original."),
  @("In 'An introduction for another group', type the group Test group and an introduction, and press Add",
    "'Saved.' Test group now has its own box. (It shows on the page once a workbook is in that group: test 5.9 can use it.)", "Group: Test group; Introduction: a line of text."),
  @("Switch 'The page is on' off and save. Open $url/jerls in a private window",
    "'This page is not available.' Switch it back on and save: the page is back.", ''),
  @("Switch 'Visitors can register themselves' off and save. Open the page and $url/welcome/JERLS/register",
    "No Register button on the page; the register address says 'Registration is closed'. Switch it back on.", ''),
  @("Scroll to 'Comments from visitors'",
    "The heading says '(1 new)' or more; your comment from test 1.8 with its date, name and email. Press 'Mark read': it shows Read and the count goes down.", '')
)
'5. Showing a workbook on the public page (set on the workbook)' = @(
  @("Open $url/org/QWSJERLS/public and scroll to 'What the page offers'",
    "A read-only list: the diagnostic (Shown, Change Blockers, App, Available, Free, order 10) and the 15 module courses (Shown, Change Blockers, Course, Coming soon, Cost TBC). The caption says the settings are on each workbook. Each name is a link.", ''),
  @("Click 'Low Emotional Capacity'",
    "Its workbook record, with a new tab 'Public page' (before Notes). On it: 'Needed to show it' with ticks for 'What its card says' and 'Its group on the page'; 'Where it shows': /welcome/JERLS; the switch 'Shown on the public page'; Group, Title on the card, What its card says (Rab's description), Availability, Free, Price, Order, and Save.", ''),
  @("Untick Free, set the price to 25 and Save",
    "'Saved: it shows on the public page.' On the JERLS page (Change Blockers) the card shows '$([char]0x00A3)25.00' and still Coming soon. Put it back: empty price, Save: 'Cost TBC' again.", "Price: 25, then empty."),
  @("Clear the Group and press Save",
    "'To show it on the public page, give it a group first (e.g. Change Blockers).' Nothing is saved. Put Change Blockers back.", "Group: empty."),
  @("Switch 'Shown on the public page' off, clear 'What its card says', and Save",
    "Saved; the course disappears from the JERLS page (the dropdown says 15). The switch now reads 'Show it on the public page (fill in what is needed first)' and cannot be switched on; 'What its card says' has an empty tick. Paste the description back: the tick fills and the switch can be turned on. Switch it on and Save.", "Then paste the description back (copy it first, or from Rab's email)."),
  @("Set Availability to Closed and Save",
    "It disappears from the JERLS page; a member sees 'Closed' on its card under Courses and apps, with no Start. Put it back to Coming soon.", "Availability: Closed, then Coming soon."),
  @("Open the Library playbook 'Low Emotional Capacity' (Library, then the course) and its Public page tab",
    "'The public page offers workbooks: each workbook made from this playbook, and whether it shows.' Its workbook is listed as Shown, with its group, availability and price, and its settings open below (the same as on the workbook).", ''),
  @("Open the Change Blockers diagnostic in the forms builder (Library, the diagnostic, Forms builder) and its Workbooks tab",
    "Under the workbooks table: 'On the public page', with the diagnostic's workbook (Shown, Change Blockers, Available, Free) and 'Public page settings' to open.", ''),
  @("Make a new course in the forms builder, create a workbook from it (Actions, Create workbook), then open the workbook's Public page tab",
    "Not on the public page; 'What its card says' ticked only if the course has a summary; the switch cannot be turned on until it has a group and a description. Fill them in, switch on, Save: it appears on the JERLS page in its group. (Afterwards switch it off again, or retire it.)", "A test course name; then a group and a description.")
)
'6. Report scores switch (Change Blockers summary)' = @(
  @("Open the Change Blockers diagnostic in the forms builder (Library > its design) and the Summaries tab",
    "'No summaries designed yet: people see the standard one ...' and the buttons New personal summary, New group summary.", ''),
  @("Press 'New personal summary'",
    "A preview with a made-up person: a radar chart, At a glance, then the result cards.", ''),
  @("Click the At a glance block in the preview",
    "Its settings on the right, with a switch 'Show the scores'. Switch it off: the label reads 'Scores hidden: bands and wording only' and the preview loses the 6.6 / 3.2 numbers; the bands (Thriving, Building, Emerging) stay.", ''),
  @("Do the same for the radar chart and the result cards",
    "The radar keeps its shape with no numbers or scale; the result cards lose '3.2 / 7.2' but keep the band, the bar, and the wording.", ''),
  @("Save the summary, then on the Workbooks tab bring the workbook up to date",
    "Saved. As the test member, open My results (or take the diagnostic again): the summary shows bands and wording, no scores.", '')
)
'7. Excel playbook import (Athena-CE, CFGC and QwikWins)' = @(
  @("In Athena-CE, sign in as an organisation administrator and open Library",
    "A button 'Import from Excel' next to 'Go to the Store'.", ''),
  @("Press 'Import from Excel'",
    "A dialog with three downloads (The template, Minimum example, Maximum example) and 'Choose the Excel file'.", ''),
  @("Choose the Cyber Essentials Demo file (cyber-essentials-demo.xlsx, sent earlier)",
    "'Ready to import.' and lines marked Makes: Name: Cyber Essentials Demo (Excel); 22 question(s) in 7 section(s); 71 answer(s); 39 item(s); 0 dimension(s); 12 rule(s), 7 rule line(s). No errors.", "The file."),
  @("Press 'Import into my Library'",
    "'Imported into your Library as a Draft.' and the new playbook opens: Draft, version 1.0, with its 22 questions.", ''),
  @("Import the same file again",
    "An error saying a playbook of that name is already in your Library; nothing is imported.", "The same file."),
  @("Open the file in Excel, delete the wording of one question (Questions sheet, column Question *), save, and choose it again",
    "A red count of problems; an Error line naming the Questions sheet and the row; the Import button stays off.", "The changed file."),
  @("Download the Minimum example and import it",
    "Makes: 3 questions, 7 answers. It imports as 'Team check-in (minimum example)'.", "The downloaded file.")
)
'8. All answers and the Excel download (administrators)' = @(
  @("Sign in as yourself. Open Courses and apps and, on the Change Blockers diagnostic card, press Responses",
    "The Responses page: the counts, the group summary, 'Each person', and below them a new section 'All answers' with a switch 'Latest attempt only' and a 'Download to Excel' button.", ''),
  @("Above the Group summary, find the shaded panel 'Whose results are shown' and open its box",
    "A light blue panel with a teal edge, a people icon and 'Whose results are shown'; the white box reads 'Everyone (average)' and the group summary shows below. The list holds everyone who has submitted, each with the date and time they submitted (e.g. 'Annie User - 3 Dec 2026 21:52'). Beside the box, 'Latest first' (selected) and 'A to Z': with Latest first the newest submissions are at the top; press A to Z and open the list again: it is by name. The search works in either order.", ''),
  @("Type part of a name (or an email), then pick the person",
    "Only matching people are listed. Once picked: '<name>'s summary', 'Attempt 1, submitted <date and time>: what they see.' and their own chart and cards (the personal summary layout), with 'Back to everyone' and 'Their full summary'.", "Part of a name, e.g. ann."),
  @("With a person picked, scroll below their One by one cards",
    "'Their comments': what they typed in the free-text question (19, Your feedback), with the question's title, in a box with a gold line beside it. Someone who left it empty has no comments section. On a person's own summary (Summary, or their full summary) the same section reads 'Your comments' for them.", ''),
  @("Press 'Back to everyone' (or clear the Show box)",
    "The group summary again.", ''),
  @("Look at the All answers table",
    "One row per person and attempt, newest submission first (name, with their email under it; attempt; submitted date and time, e.g. '6 Dec 2026 14:32', or 'In progress'); one column per question, headed with its number and title (e.g. '4 Low Emotional Capacity'). Ranking answers show on three lines in order: '1. ...', '2. ...', '3. ...'. Name, email and work position show as given.", ''),
  @("Scroll the table right and down",
    "The heading row stays at the top and the Person column stays on the left while the answers scroll.", ''),
  @("Hover over a question heading",
    "The whole question appears (e.g. the scenario).", ''),
  @("Switch on 'Latest attempt only'",
    "While nobody has taken it twice the switch is greyed out and reads 'Latest attempt only (nobody has taken it twice yet)'. Once someone has, it reads e.g. '(1 earlier attempt)': switched on, their earlier attempt disappears; off, every attempt shows.", ''),
  @("Press 'Download to Excel' and open the file",
    "A file named 'Change Blockers diagnostic - answers <date>.xlsx'. Three sheets: Answers (a row per person and attempt, a column per question, with Email, Started and Submitted dates), Results (each person's score, out of, and band in each of the 15 areas), Questions (each column's full question). Headings bold on blue and frozen, with filters.", ''),
  @("As the test member (not an administrator), open the Responses address of the diagnostic",
    "'Only an administrator can see everyone's responses.' and no table or download.", "Copy the Responses address from the administrator's browser.")
)
}

$summary = 'Making content held in workbooks available for public consumption by self-registering: an organisation''s public page (JE-Recovery Learning System, JERLS), its catalogue by group, registering with an on-screen code, signing in with an email address, the administrator''s Public page tab, and showing each workbook on the page from its own record (free, priced, Cost TBC, Coming soon, Closed), once what is needed is filled in. Also in this release: the report scores switch, the Excel playbook import, and everyone''s answers on Responses with an Excel download. Version under test: 6.12.07.001.'

# the look of the earlier test scripts: Calibri, dark blue headings, a light blue table heading row, dark grey text;
# what you see on the screen (written 'like this' above) in bold, without the quote marks
$Blue = 31 + 78 * 256 + 121 * 65536        # #1F4E79
$Ink  = 0x222222
$Grey = 0x666666
$Head = 220 + 230 * 256 + 241 * 65536      # #DCE6F1
$open = [char]0x00AB; $close = [char]0x00BB
function Mark([string]$s) { [regex]::Replace($s, "(?<=^|[\s(])'([^']+?)'(?=[\s.,;:)!?]|$)", "$open`$1$close") }

$before = @(
  'Use a private (incognito) browser window for the visitor tests (1 to 3), and your usual window for the administrator (4 to 6). Then you can be a visitor and the administrator at the same time.',
  'Tests that change something say how to put it back, so John''s live page is not left changed.',
  'For registering, use an email address you can spare, e.g. one of yours with +test1 before the @.',
  'Mark each step Pass or Fail. For a Fail, note what you saw (a screenshot helps).'
)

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
    Para 'Public Portal testing' 'Heading 1'
    Para "QwikWins 6.12.07.001 (7 Dec 2026)   Site: $url   Tester: ____________________   Date: ____________" 'Normal'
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
