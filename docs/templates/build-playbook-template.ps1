<#
.SYNOPSIS
  Builds the Excel playbook template and its two examples (minimum and maximum) with Excel itself (COM).

.DESCRIPTION
  Rab, 4 Dec 2026: "an Excel file that allows them to build a playbook in the sheet and then import it ... a couple of
  controls that have the entries in the least tables (minimum data needed example) and data for all the tables (maximum
  capability) with scoring etc ... identifying datapoint calculations".

  Writes, into shared\Rtisan.Shared\wwwroot\templates (the portals serve them at _content/Rtisan.Shared/templates/):
      playbook-template.xlsx           empty, to fill in
      playbook-template-minimum.xlsx   the least a playbook needs: a name, questions, their answers
      playbook-template-maximum.xlsx   every sheet and column: RACI, data points, dimensions and score formulas,
                                       routes, show-when, and an uploaded file's fields, checks, calculations and bands
  The sheets and headers here are what PlaybookTemplate.cs reads and Playbook_Import (sql/cfgc/code/58) checks: change
  all three together. This file is ASCII only (Windows PowerShell 5.1 reads a BOM-less file as Windows-1252).

      powershell -ExecutionPolicy Bypass -File docs\templates\build-playbook-template.ps1
#>
param([string]$OutFolder = (Join-Path $PSScriptRoot '..\..\shared\Rtisan.Shared\wwwroot\templates'))
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutFolder | Out-Null
$OutFolder = (Resolve-Path $OutFolder).Path

# ---------------------------------------------------------------------------------------------- the sheets
# each column: Header (a * = must be filled in), Field (the JSON name Playbook_Import reads), Width, List (a dropdown), Help
function Col($h, $f, $w, $list, $help) { [pscustomobject]@{ Header = $h; Field = $f; Width = $w; List = $list; Help = $help } }

$Sheets = [ordered]@{
  'Questions' = @(
    (Col 'Question key *' 'QuestionKey' 14 $null 'Unique in the playbook and never changed (sync and the other sheets match on it). Letters, digits and : _ - . e.g. Q1, POL1, ISO:A.5.1'),
    (Col 'Section' 'SectionName' 18 $null 'Groups questions on the screen and in reports, e.g. 1 Policy'),
    (Col 'Order' 'DisplayOrder' 8 $null 'A whole number. Empty: 10, 20, 30 ... in the order of the rows'),
    (Col 'Number' 'QuestionNumber' 8 $null 'Shown before the question, e.g. 1.1'),
    (Col 'Title' 'Title' 28 $null 'Its short name, e.g. Payment policy'),
    (Col 'Question *' 'QuestionFormal' 50 $null 'The formal wording (up to 1,000 characters)'),
    (Col 'Plain wording' 'Question' 40 $null 'The same question in everyday words (shown in the simple view)'),
    (Col 'Guidance' 'Guidance' 40 $null 'Help for whoever answers it'),
    (Col 'Requirement basis' 'RequirementBasis' 16 'RequirementBasis' 'Explicit, Implied or GoodPractice'),
    (Col 'Requirement' 'RequirementText' 30 $null 'What the standard requires, in your own words'),
    (Col 'Why it matters' 'WhyItMatters' 30 $null 'One line'),
    (Col 'Weighting' 'Weighting' 10 $null 'Its share of the score. Empty: 1'),
    (Col 'Impact' 'Impact' 10 'Impact' 'Low, Medium or High, if it is not met'),
    (Col 'Risk statement' 'RiskStatement' 30 $null 'What could go wrong'),
    (Col 'Comment required' 'CommentRequired' 10 'YesNo' 'Yes: every answer needs a comment'),
    (Col 'Responsible' 'ResponsibleGroup' 16 $null 'RACI: the group that does it (e.g. Finance). The organisation puts its people into the groups'),
    (Col 'Accountable' 'AccountableGroup' 16 $null 'RACI: the group that answers for it'),
    (Col 'Consulted' 'ConsultedGroup' 16 $null 'RACI: groups asked, separated by commas'),
    (Col 'Informed' 'InformedGroup' 16 $null 'RACI: groups told, separated by commas'),
    (Col 'Question type' 'QuestionType' 13 'QuestionType' 'Empty or Choice: pick one answer. Courses and apps also use MultiChoice, Ranking, Likert, Rating, Text, LongText, Number, Date, Email, Info, Content'),
    (Col 'Dimension key' 'DimensionKey' 13 $null 'What its score counts towards (the Dimensions sheet)'),
    (Col 'Required' 'IsRequired' 9 'YesNo' 'Courses and apps: cannot be submitted without it'),
    (Col 'Page break' 'PageBreak' 9 'YesNo' 'Courses and apps: a new page starts here'),
    (Col 'Show when' 'ShowWhen' 30 $null "Shown only when this holds, e.g. {Q:PRC1} <> 'PAPER'"),
    (Col 'Max attempts' 'MaxAttempts' 9 $null 'A course step that can be replayed, at most this often')
  )
  'Answers' = @(
    (Col 'Question key *' 'QuestionKey' 14 $null 'The question it answers (Questions sheet)'),
    (Col 'Answer key *' 'AnswerKey' 12 $null 'Unique within its question, e.g. YES, NO, PARTLY'),
    (Col 'Order' 'AnswerOrder' 8 $null 'A whole number. Empty: in the order of the rows'),
    (Col 'Answer *' 'AnswerFormal' 34 $null 'The formal wording (up to 500 characters)'),
    (Col 'Plain wording' 'Answer' 30 $null 'In everyday words'),
    (Col 'Description' 'Description' 30 $null 'More about this answer'),
    (Col 'Score' 'Score' 8 $null 'A number, e.g. 0 to 5'),
    (Col 'Risk level' 'RiskLevel' 10 'RiskLevel' 'Low, Medium, High or Critical, when this is the answer'),
    (Col 'Requires comment' 'RequiresComment' 10 'YesNo' 'Yes: this answer needs a comment'),
    (Col 'Band' 'Band' 12 $null 'The band this answer shows, e.g. Emerging'),
    (Col 'Feedback' 'Feedback' 30 $null 'What the answer says (courses and apps)'),
    (Col 'Advice' 'Advice' 30 $null 'What to do about it'),
    (Col 'Next step key' 'NextStepKey' 12 $null 'The route: a question key to jump to, or FINISH. Empty: the next question'),
    (Col 'Select when' 'SelectWhen' 26 $null 'Chosen automatically when this holds')
  )
  'Items' = @(
    (Col 'Question key *' 'QuestionKey' 14 $null 'The question ...'),
    (Col 'Answer key *' 'AnswerKey' 12 $null '... and the answer that asks for it'),
    (Col 'Item key *' 'DataKey' 14 $null 'Unique within its answer; formulas use it as {A:key}. Timeline: START_ / FINISH_ dates make a bar, DECIDED_ a milestone'),
    (Col 'Order' 'DataOrder' 8 $null 'A whole number. Empty: in the order of the rows'),
    (Col 'Prompt *' 'Prompt' 40 $null 'What the person is asked, e.g. When was it last reviewed?'),
    (Col 'Name' 'Name' 18 $null 'Its short name in formulas and reports'),
    (Col 'Type *' 'ResponseType' 10 'ResponseType' 'Date, Upload, Text, TextLong, Number, Link or Choice'),
    (Col 'Required' 'IsRequired' 9 'YesNo' 'Yes: the answer is not complete without it'),
    (Col 'Help text' 'HelpText' 30 $null 'Shown under the prompt'),
    (Col 'Link URL' 'LinkUrl' 26 $null 'A Link item: where it goes'),
    (Col 'Options' 'Options' 26 $null 'A Choice item: the options, separated by | e.g. Weekly | Monthly'),
    (Col 'Data set kind' 'DataSetKind' 14 $null 'An Upload item whose rows are imported: the kind of file (empty for a document)')
  )
  'Dimensions' = @(
    (Col 'Dimension key *' 'DimensionKey' 14 $null 'Unique; questions point to it, formulas use {D:key}'),
    (Col 'Set' 'DimensionSet' 12 $null 'Dimensions reported together, e.g. Areas'),
    (Col 'Name *' 'Name' 24 $null 'e.g. Policy'),
    (Col 'Short name' 'ShortName' 12 $null 'For chart axes (30 characters)'),
    (Col 'Order' 'DisplayOrder' 8 $null 'A whole number'),
    (Col 'Description' 'Description' 30 $null 'What it measures'),
    (Col 'Guidance' 'Guidance' 30 $null 'What helps'),
    (Col 'Score formula' 'ScoreFormula' 34 $null 'Empty: {AVG}. Its questions: {SUM} {AVG} {MIN} {MAX} {COUNT} {RANK1}; one question {Q:key}; other dimensions {D:key}, {DSUM:set} {DAVG:set}'),
    (Col 'Max score' 'MaxScore' 9 $null 'The top of the scale, for charts'),
    (Col 'Bands' 'Bands' 34 $null 'e.g. Weak: <= 2 | Fair: <= 3.5 | Strong: otherwise'),
    (Col 'Colour' 'Colour' 9 $null 'A hex colour, e.g. #1F8A8A')
  )
  'Rules' = @(
    (Col 'Question key *' 'QuestionKey' 12 $null 'The Upload item whose file the rule checks: its question ...'),
    (Col 'Answer key *' 'AnswerKey' 11 $null '... its answer ...'),
    (Col 'Item key *' 'DataKey' 12 $null '... and its item key'),
    (Col 'Rule key *' 'RuleKey' 14 $null 'Unique; expressions use {R:key}'),
    (Col 'Order' 'RuleOrder' 7 $null 'The order rules run in: a calculation may use the rules before it'),
    (Col 'Kind *' 'RuleKind' 11 'RuleKind' 'Field (a column of the file), Check, Duplicate, Calculation, Band or Score'),
    (Col 'Name *' 'Name' 22 $null 'Unique in the playbook, e.g. Invoice date'),
    (Col 'Description' 'Description' 26 $null ''),
    (Col 'Requirement' 'Requirement' 11 'FieldRequirement' 'A field: Must (the file needs the column) or Nice'),
    (Col 'Allow empty' 'AllowEmpty' 9 'YesNo' 'A field: the column must be there, a value may be blank'),
    (Col 'Result type' 'ResultType' 12 'ResultType' 'A field or calculation: Number, WholeNumber, Date, Text or YesNo'),
    (Col 'Max length' 'MaxLength' 9 $null 'Text: the longest value kept'),
    (Col 'Expression' 'Expression' 40 $null 'A calculation, e.g. datediff(day, {R:INVDATE}, {R:PAYDATE})'),
    (Col 'Key fields' 'KeyFields' 22 $null 'A duplicate: the fields that make a row unique, e.g. {R:INVNO}|{R:SUPPLIER}'),
    (Col 'Action' 'Action' 9 'RuleAction' 'A check or duplicate: Reject the row, or Warn'),
    (Col 'Score' 'Score' 7 $null 'A check: what a failing row scores'),
    (Col 'Risk level' 'RiskLevel' 10 'RiskLevel' 'A check: the risk of a failing row'),
    (Col 'Risk value' 'RiskValue' 9 $null 'A check: 0-100, higher is worse'),
    (Col 'Message' 'Message' 30 $null 'A check: what the row shows'),
    (Col 'Mandatory' 'IsMandatory' 10 'YesNo' 'Yes: can never be excluded'),
    (Col 'Personal data' 'IsPersonalData' 10 'YesNo' 'A field: anonymised for everyone but administrators')
  )
  'Rule lines' = @(
    (Col 'Rule key *' 'RuleKey' 14 $null 'The check, band or score rule the line belongs to'),
    (Col 'Order' 'LineOrder' 7 $null 'Lines are tried in order'),
    (Col 'Field' 'FieldRef' 16 $null 'The field compared: {R:key} or {A:key}; a Score rule may use {S:MAXRISK}, the highest risk of the file''s rows'),
    (Col 'Operator *' 'Operator' 10 'Comparison' 'lt le eq ne ge gt between empty notempty in otherwise'),
    (Col 'Value 1' 'Value1' 12 $null 'The value compared with'),
    (Col 'Value 2' 'Value2' 12 $null 'between: the upper value'),
    (Col 'Compare with' 'ValueRef' 16 $null 'Or compare with another field: {R:key} or {A:key}'),
    (Col 'Result label' 'ResultLabel' 16 $null 'A band or score: the label a match gives'),
    (Col 'Score' 'Score' 7 $null 'A score rule: what a match scores'),
    (Col 'Risk level' 'RiskLevel' 10 'RiskLevel' ''),
    (Col 'Risk value' 'RiskValue' 9 $null 'A check: 0-100 for a row matching this line')
  )
}

$PlaybookFields = @(
  @('Name *', 'Name', 'Up to 80 characters; not the name of a playbook already in your Library'),
  @('Summary', 'Summary', 'One or two lines for its card (500 characters)'),
  @('Description', 'Description', 'What it is for (2,000 characters)'),
  @('Standard name', 'StandardName', 'The standard it follows, if any, e.g. ISO/IEC 27001'),
  @('Standard version', 'StandardVersion', 'e.g. 2022'),
  @('Kind', 'Kind', 'Assessment (empty): answered once per workbook. Course, Form or Check: people take it one by one (courses and apps)'),
  @('Run mode', 'RunMode', 'OneSet: one set of answers per workbook. PerPerson: each person takes it. Empty: from the kind')
)

$Lists = [ordered]@{
  YesNo            = @('Yes', 'No')
  RequirementBasis = @('Explicit', 'Implied', 'GoodPractice')
  Impact           = @('Low', 'Medium', 'High')
  RiskLevel        = @('Low', 'Medium', 'High', 'Critical')
  QuestionType     = @('Choice', 'MultiChoice', 'Ranking', 'Likert', 'Rating', 'Text', 'LongText', 'Number', 'Date', 'Email', 'Info', 'Content')
  ResponseType     = @('Date', 'Upload', 'Text', 'TextLong', 'Number', 'Link', 'Choice')
  RuleKind         = @('Field', 'Check', 'Duplicate', 'Calculation', 'Band', 'Score')
  FieldRequirement = @('Must', 'Nice')
  ResultType       = @('Number', 'WholeNumber', 'Date', 'Text', 'YesNo')
  RuleAction       = @('Reject', 'Warn')
  Comparison       = @('lt', 'le', 'eq', 'ne', 'ge', 'gt', 'between', 'empty', 'notempty', 'in', 'otherwise')
  Kind             = @('Assessment', 'Course', 'Form', 'Check')
  RunMode          = @('OneSet', 'PerPerson')
}

# ---------------------------------------------------------------------------------------------- the examples
# rows as hashtables keyed by Field
$Minimum = @{
  Playbook = @{ Name = 'Team check-in (minimum example)'; Summary = 'Three questions, each with its answers and scores: the least a playbook needs.' }
  Questions = @(
    @{ QuestionKey = 'Q1'; QuestionFormal = 'Does the team have a weekly check-in?' },
    @{ QuestionKey = 'Q2'; QuestionFormal = 'Are actions from the check-in written down with an owner?' },
    @{ QuestionKey = 'Q3'; QuestionFormal = 'Are the actions followed up at the next check-in?' }
  )
  Answers = @(
    @{ QuestionKey = 'Q1'; AnswerKey = 'YES'; AnswerFormal = 'Yes'; Score = 5 },
    @{ QuestionKey = 'Q1'; AnswerKey = 'SOMETIMES'; AnswerFormal = 'Sometimes'; Score = 2 },
    @{ QuestionKey = 'Q1'; AnswerKey = 'NO'; AnswerFormal = 'No'; Score = 0 },
    @{ QuestionKey = 'Q2'; AnswerKey = 'YES'; AnswerFormal = 'Yes'; Score = 5 },
    @{ QuestionKey = 'Q2'; AnswerKey = 'NO'; AnswerFormal = 'No'; Score = 0 },
    @{ QuestionKey = 'Q3'; AnswerKey = 'YES'; AnswerFormal = 'Yes'; Score = 5 },
    @{ QuestionKey = 'Q3'; AnswerKey = 'NO'; AnswerFormal = 'No'; Score = 0 }
  )
}

$Maximum = @{
  Playbook = @{ Name = 'Supplier payment practice (maximum example)'; Summary = 'How well an organisation pays its suppliers: policy, process and the evidence of a year of paid invoices.'
                Description = 'Every sheet and column of the template in use: sections, RACI groups, weighting and impact, answers with scores, risk levels, bands and routes, data points (dates, numbers, choices, links and uploads), dimensions with score formulas and bands, and an uploaded invoice file with its fields, checks, a duplicate rule, calculations, a band and a score.'
                StandardName = 'Good payment practice'; StandardVersion = '2026'; Kind = 'Assessment'; RunMode = 'OneSet' }
  Questions = @(
    @{ QuestionKey = 'POL1'; SectionName = '1 Policy'; DisplayOrder = 10; QuestionNumber = '1.1'; Title = 'Payment policy'
       QuestionFormal = 'Is there a written supplier payment policy, approved by the board and reviewed at least once a year?'
       Question = 'Do you have a written payment policy the board has signed off?'; Guidance = 'The policy should state standard terms, how invoices are approved and how disputes are handled.'
       RequirementBasis = 'Explicit'; RequirementText = 'A documented payment policy, owned at board level.'; WhyItMatters = 'Without one, terms and approvals vary by person.'
       Weighting = 2; Impact = 'High'; RiskStatement = 'Suppliers are paid late or inconsistently.'; CommentRequired = 'No'
       ResponsibleGroup = 'Finance'; AccountableGroup = 'Finance Director'; ConsultedGroup = 'Procurement'; InformedGroup = 'Board'; DimensionKey = 'D_POLICY' },
    @{ QuestionKey = 'POL2'; SectionName = '1 Policy'; DisplayOrder = 20; QuestionNumber = '1.2'; Title = 'Standard payment terms'
       QuestionFormal = 'What are the standard payment terms offered to suppliers?'; Question = 'How many days do you normally take to pay?'
       RequirementBasis = 'GoodPractice'; Weighting = 1; Impact = 'Medium'; ResponsibleGroup = 'Procurement'; AccountableGroup = 'Finance Director'; DimensionKey = 'D_POLICY' },
    @{ QuestionKey = 'PRC1'; SectionName = '2 Process'; DisplayOrder = 30; QuestionNumber = '2.1'; Title = 'Invoice approval'
       QuestionFormal = 'How are supplier invoices approved for payment?'; Question = 'How do invoices get approved?'
       RequirementBasis = 'Implied'; Weighting = 1; Impact = 'Medium'; ResponsibleGroup = 'Accounts Payable'; AccountableGroup = 'Finance'; InformedGroup = 'Budget holders'; DimensionKey = 'D_PROCESS' },
    @{ QuestionKey = 'PRC2'; SectionName = '2 Process'; DisplayOrder = 40; QuestionNumber = '2.2'; Title = 'Disputed invoices'
       QuestionFormal = 'Are disputed invoices logged and resolved within an agreed time?'; Question = 'Do you keep a log of disputed invoices?'
       RequirementBasis = 'GoodPractice'; Weighting = 1; Impact = 'Low'; ResponsibleGroup = 'Accounts Payable'; AccountableGroup = 'Finance'
       DimensionKey = 'D_PROCESS'; ShowWhen = "{Q:PRC1} <> 'PAPER'" },
    @{ QuestionKey = 'DAT1'; SectionName = '3 Evidence'; DisplayOrder = 50; QuestionNumber = '3.1'; Title = 'A year of paid invoices'
       QuestionFormal = 'Provide the purchase ledger of invoices paid in the last 12 months.'; Question = 'Upload last year''s paid invoices'
       Guidance = 'An Excel or CSV export with one row per invoice: number, supplier, invoice date, payment date and value.'
       RequirementBasis = 'Explicit'; Weighting = 3; Impact = 'High'; CommentRequired = 'No'; ResponsibleGroup = 'Accounts Payable'; AccountableGroup = 'Finance Director'; DimensionKey = 'D_EVIDENCE' }
  )
  Answers = @(
    @{ QuestionKey = 'POL1'; AnswerKey = 'YES'; AnswerFormal = 'Yes, approved and reviewed in the last year'; Answer = 'Yes'; Score = 5; RiskLevel = 'Low'; Band = 'Strong' },
    @{ QuestionKey = 'POL1'; AnswerKey = 'PARTLY'; AnswerFormal = 'Written, but not approved or not reviewed'; Answer = 'Partly'; Score = 3; RiskLevel = 'Medium'; RequiresComment = 'Yes'; Band = 'Fair'
       Advice = 'Take the policy to the board for approval and set a yearly review date.' },
    @{ QuestionKey = 'POL1'; AnswerKey = 'NO'; AnswerFormal = 'No written policy'; Answer = 'No'; Score = 0; RiskLevel = 'High'; Band = 'Weak'
       Advice = 'Write a payment policy: terms, approval and disputes.'; NextStepKey = 'PRC1' },
    @{ QuestionKey = 'POL2'; AnswerKey = 'D30'; AnswerFormal = '30 days or fewer'; Score = 5; RiskLevel = 'Low' },
    @{ QuestionKey = 'POL2'; AnswerKey = 'D60'; AnswerFormal = '31 to 60 days'; Score = 3; RiskLevel = 'Medium' },
    @{ QuestionKey = 'POL2'; AnswerKey = 'D90'; AnswerFormal = 'More than 60 days'; Score = 0; RiskLevel = 'High'; RequiresComment = 'Yes' },
    @{ QuestionKey = 'PRC1'; AnswerKey = 'SYSTEM'; AnswerFormal = 'An approval workflow in the finance system'; Answer = 'In the system'; Score = 5; RiskLevel = 'Low' },
    @{ QuestionKey = 'PRC1'; AnswerKey = 'EMAIL'; AnswerFormal = 'By email'; Score = 2; RiskLevel = 'Medium' },
    @{ QuestionKey = 'PRC1'; AnswerKey = 'PAPER'; AnswerFormal = 'Signed on paper'; Score = 1; RiskLevel = 'High'; Description = 'Disputes are not asked about for paper approval (Show when on 2.2).' },
    @{ QuestionKey = 'PRC2'; AnswerKey = 'YES'; AnswerFormal = 'Yes, logged with a target time'; Score = 5; RiskLevel = 'Low' },
    @{ QuestionKey = 'PRC2'; AnswerKey = 'NO'; AnswerFormal = 'No'; Score = 0; RiskLevel = 'Medium' },
    @{ QuestionKey = 'DAT1'; AnswerKey = 'PROVIDED'; AnswerFormal = 'Provided'; Score = 5; RiskLevel = 'Low' },
    @{ QuestionKey = 'DAT1'; AnswerKey = 'NOTYET'; AnswerFormal = 'Not provided yet'; Score = 0; RiskLevel = 'High'; RequiresComment = 'Yes' }
  )
  Items = @(
    @{ QuestionKey = 'POL1'; AnswerKey = 'YES'; DataKey = 'POLICYDOC'; DataOrder = 10; Prompt = 'Upload the approved policy'; Name = 'Policy'; ResponseType = 'Upload'; IsRequired = 'Yes'; HelpText = 'A PDF or Word document.' },
    @{ QuestionKey = 'POL1'; AnswerKey = 'YES'; DataKey = 'REVIEWED'; DataOrder = 20; Prompt = 'When was it last reviewed?'; Name = 'Last review'; ResponseType = 'Date'; IsRequired = 'Yes' },
    @{ QuestionKey = 'POL1'; AnswerKey = 'PARTLY'; DataKey = 'FINISH_POLICY'; DataOrder = 10; Prompt = 'When will it be approved?'; Name = 'Approval due'; ResponseType = 'Date'; HelpText = 'A FINISH_ date shows on the Timeline.' },
    @{ QuestionKey = 'POL1'; AnswerKey = 'NO'; DataKey = 'TEMPLATE'; DataOrder = 10; Prompt = 'A payment policy template'; Name = 'Template'; ResponseType = 'Link'; LinkUrl = 'https://www.example.com/payment-policy-template' },
    @{ QuestionKey = 'POL2'; AnswerKey = 'D90'; DataKey = 'TERMSDAYS'; DataOrder = 10; Prompt = 'How many days, exactly?'; Name = 'Terms (days)'; ResponseType = 'Number'; IsRequired = 'Yes' },
    @{ QuestionKey = 'PRC1'; AnswerKey = 'SYSTEM'; DataKey = 'PAYRUNS'; DataOrder = 10; Prompt = 'How often are payment runs made?'; Name = 'Payment runs'; ResponseType = 'Choice'; Options = 'Daily | Weekly | Fortnightly | Monthly' },
    @{ QuestionKey = 'PRC1'; AnswerKey = 'SYSTEM'; DataKey = 'APPROVERS'; DataOrder = 20; Prompt = 'How many approvers does an invoice need?'; Name = 'Approvers'; ResponseType = 'Number' },
    @{ QuestionKey = 'PRC2'; AnswerKey = 'YES'; DataKey = 'TARGETDAYS'; DataOrder = 10; Prompt = 'Target days to resolve a dispute'; Name = 'Dispute target'; ResponseType = 'Number' },
    @{ QuestionKey = 'PRC2'; AnswerKey = 'NO'; DataKey = 'PLAN'; DataOrder = 10; Prompt = 'What will you put in place?'; Name = 'Plan'; ResponseType = 'TextLong' },
    @{ QuestionKey = 'DAT1'; AnswerKey = 'PROVIDED'; DataKey = 'DATADATE'; DataOrder = 10; Prompt = 'What is the data date for this file?'; Name = 'Data date'; ResponseType = 'Date'; IsRequired = 'Yes'; HelpText = 'The last day the file covers. Checks compare invoice dates with it ({A:DATADATE}).' },
    @{ QuestionKey = 'DAT1'; AnswerKey = 'PROVIDED'; DataKey = 'INVOICES'; DataOrder = 20; Prompt = 'Upload the paid invoices (Excel or CSV)'; Name = 'Invoices'; ResponseType = 'Upload'; IsRequired = 'Yes'; HelpText = 'Its rows are checked by the rules on the Rules sheet.' }
  )
  Dimensions = @(
    @{ DimensionKey = 'D_POLICY'; DimensionSet = 'Areas'; Name = 'Policy'; ShortName = 'Policy'; DisplayOrder = 10; Description = 'A written, approved policy with fair terms.'
       ScoreFormula = '{AVG}'; MaxScore = 5; Bands = 'Weak: <= 2 | Fair: <= 3.5 | Strong: otherwise'; Colour = '#1F8A8A' },
    @{ DimensionKey = 'D_PROCESS'; DimensionSet = 'Areas'; Name = 'Process'; ShortName = 'Process'; DisplayOrder = 20; Description = 'Approval and disputes handled consistently.'
       ScoreFormula = '{SUM} / {COUNT}'; MaxScore = 5; Bands = 'Weak: <= 2 | Fair: <= 3.5 | Strong: otherwise'; Colour = '#3B6FB6' },
    @{ DimensionKey = 'D_EVIDENCE'; DimensionSet = 'Areas'; Name = 'Evidence'; ShortName = 'Evidence'; DisplayOrder = 30; Description = 'A year of paid invoices provided.'
       ScoreFormula = '{MAX}'; MaxScore = 5; Colour = '#C97B2A' },
    @{ DimensionKey = 'D_OVERALL'; DimensionSet = 'Overall'; Name = 'Payment practice overall'; ShortName = 'Overall'; DisplayOrder = 40
       Description = 'Policy counts double; the evidence counts once.'; Guidance = 'Start with the weakest area.'
       ScoreFormula = '({D:D_POLICY} * 2 + {D:D_PROCESS} + {D:D_EVIDENCE}) / 4'; MaxScore = 5; Bands = 'Weak: <= 2 | Fair: <= 3.5 | Strong: otherwise'; Colour = '#5B4B8A' }
  )
  Rules = @(
    @{ RuleKey = 'INVNO'; RuleOrder = 10; RuleKind = 'Field'; Name = 'Invoice number'; Requirement = 'Must'; ResultType = 'Text'; MaxLength = 40; IsMandatory = 'Yes' },
    @{ RuleKey = 'SUPPLIER'; RuleOrder = 20; RuleKind = 'Field'; Name = 'Supplier'; Requirement = 'Must'; ResultType = 'Text'; MaxLength = 100 },
    @{ RuleKey = 'INVDATE'; RuleOrder = 30; RuleKind = 'Field'; Name = 'Invoice date'; Requirement = 'Must'; ResultType = 'Date'; IsMandatory = 'Yes' },
    @{ RuleKey = 'PAYDATE'; RuleOrder = 40; RuleKind = 'Field'; Name = 'Payment date'; Requirement = 'Must'; AllowEmpty = 'Yes'; ResultType = 'Date'; Description = 'Blank while unpaid.' },
    @{ RuleKey = 'INVVAL'; RuleOrder = 50; RuleKind = 'Field'; Name = 'Invoice value'; Requirement = 'Must'; ResultType = 'Number' },
    @{ RuleKey = 'APPROVER'; RuleOrder = 60; RuleKind = 'Field'; Name = 'Approved by'; Requirement = 'Nice'; ResultType = 'Text'; MaxLength = 100; IsPersonalData = 'Yes' },
    @{ RuleKey = 'CHK_INVDATE'; RuleOrder = 100; RuleKind = 'Check'; Name = 'Invoice date missing'; Action = 'Reject'; Message = 'Invoice date missing or not a date' },
    @{ RuleKey = 'CHK_AFTERDATA'; RuleOrder = 110; RuleKind = 'Check'; Name = 'Invoice after the data date'; Action = 'Reject'; Message = 'The invoice is dated after the data date' },
    @{ RuleKey = 'CHK_PAYBEFORE'; RuleOrder = 120; RuleKind = 'Check'; Name = 'Paid before invoiced'; Action = 'Warn'; RiskLevel = 'Medium'; RiskValue = 40; Message = 'Payment date before invoice date' },
    @{ RuleKey = 'DUP_INVOICE'; RuleOrder = 130; RuleKind = 'Duplicate'; Name = 'Duplicate invoice'; KeyFields = '{R:INVNO}|{R:SUPPLIER}'; Action = 'Warn'; Message = 'The same invoice number appears twice for this supplier' },
    @{ RuleKey = 'DAYSTOPAY'; RuleOrder = 200; RuleKind = 'Calculation'; Name = 'Days to pay'; ResultType = 'WholeNumber'; Expression = 'case when {R:PAYDATE} is not null then datediff(day, {R:INVDATE}, {R:PAYDATE}) end' },
    @{ RuleKey = 'ISPAID'; RuleOrder = 210; RuleKind = 'Calculation'; Name = 'Is paid'; ResultType = 'YesNo'; Expression = 'case when {R:PAYDATE} is not null then 1 else 0 end' },
    @{ RuleKey = 'CHK_LATE'; RuleOrder = 220; RuleKind = 'Check'; Name = 'Paid very late'; Action = 'Warn'; Score = 0; RiskLevel = 'High'; RiskValue = 80; Message = 'Paid more than 60 days after the invoice' },
    @{ RuleKey = 'PAYBAND'; RuleOrder = 300; RuleKind = 'Band'; Name = 'Payment band'; Description = 'Groups invoices by days to pay, for the report.' },
    @{ RuleKey = 'PAYSCORE'; RuleOrder = 310; RuleKind = 'Score'; Name = 'Payment score'; Description = 'Each invoice scores by how quickly it was paid.' }
  )
  RuleLines = @(
    @{ RuleKey = 'CHK_INVDATE'; LineOrder = 10; FieldRef = '{R:INVDATE}'; Operator = 'empty' },
    @{ RuleKey = 'CHK_AFTERDATA'; LineOrder = 10; FieldRef = '{R:INVDATE}'; Operator = 'gt'; ValueRef = '{A:DATADATE}' },
    @{ RuleKey = 'CHK_PAYBEFORE'; LineOrder = 10; FieldRef = '{R:PAYDATE}'; Operator = 'lt'; ValueRef = '{R:INVDATE}' },
    @{ RuleKey = 'CHK_LATE'; LineOrder = 10; FieldRef = '{R:DAYSTOPAY}'; Operator = 'gt'; Value1 = '60'; RiskValue = 80 },
    @{ RuleKey = 'PAYBAND'; LineOrder = 10; FieldRef = '{R:DAYSTOPAY}'; Operator = 'between'; Value1 = '0'; Value2 = '30'; ResultLabel = 'On time' },
    @{ RuleKey = 'PAYBAND'; LineOrder = 20; FieldRef = '{R:DAYSTOPAY}'; Operator = 'between'; Value1 = '31'; Value2 = '60'; ResultLabel = 'Late' },
    @{ RuleKey = 'PAYBAND'; LineOrder = 30; FieldRef = '{R:DAYSTOPAY}'; Operator = 'empty'; ResultLabel = 'Unpaid' },
    @{ RuleKey = 'PAYBAND'; LineOrder = 40; Operator = 'otherwise'; ResultLabel = 'Very late' },
    @{ RuleKey = 'PAYSCORE'; LineOrder = 10; FieldRef = '{R:DAYSTOPAY}'; Operator = 'le'; Value1 = '30'; ResultLabel = 'On time'; Score = 5; RiskLevel = 'Low' },
    @{ RuleKey = 'PAYSCORE'; LineOrder = 20; FieldRef = '{R:DAYSTOPAY}'; Operator = 'le'; Value1 = '60'; ResultLabel = 'Late'; Score = 3; RiskLevel = 'Medium' },
    @{ RuleKey = 'PAYSCORE'; LineOrder = 30; Operator = 'otherwise'; ResultLabel = 'Very late'; Score = 0; RiskLevel = 'High' }
  )
}
# every rule belongs to the INVOICES upload item
foreach ($r in $Maximum.Rules) { $r.QuestionKey = 'DAT1'; $r.AnswerKey = 'PROVIDED'; $r.DataKey = 'INVOICES' }

# ---------------------------------------------------------------------------------------------- Excel
$Teal = 0x8A8A1F       # #1F8A8A as BGR
$TealLight = 0xE6E6CF  # #CFE6E6
$Ink = 0x2B2B2B
$Grey = 0x666666
function Rgb($r, $g, $b) { $r + 256 * $g + 65536 * $b }

function Write-Rows($ws, $cols, $rows) {
    if (-not $rows -or $rows.Count -eq 0) { return }
    for ($i = 0; $i -lt $rows.Count; $i++) {
        for ($j = 0; $j -lt $cols.Count; $j++) {
            $v = $rows[$i][$cols[$j].Field]
            if ($null -ne $v) { $ws.Cells(2 + $i, 1 + $j).Value2 = [string]$v }
        }
    }
}

function Build($path, $example, $title) {
    $xl = New-Object -ComObject Excel.Application
    $xl.Visible = $false; $xl.DisplayAlerts = $false; $xl.ScreenUpdating = $false
    try {
        $wb = $xl.Workbooks.Add()
        $wb.Styles.Item('Normal').Font.Name = 'Arial'
        $wb.Styles.Item('Normal').Font.Size = 10
        while ($wb.Worksheets.Count -lt (3 + $Sheets.Count)) { [void]$wb.Worksheets.Add([Type]::Missing, $wb.Worksheets.Item($wb.Worksheets.Count)) }
        $names = @('Read me', 'Playbook') + @($Sheets.Keys) + @('Lists')
        for ($i = 0; $i -lt $names.Count; $i++) { $wb.Worksheets.Item($i + 1).Name = $names[$i] }

        # Lists: the dropdowns' values, each a named range
        $wl = $wb.Worksheets.Item('Lists')
        $c = 1
        foreach ($k in $Lists.Keys) {
            $wl.Cells(1, $c).Value2 = $k
            $wl.Cells(1, $c).Font.Bold = $true
            for ($r = 0; $r -lt $Lists[$k].Count; $r++) { $wl.Cells(2 + $r, $c).Value2 = $Lists[$k][$r] }
            [void]$wb.Names.Add($k, "=Lists!`$$([char](64 + $c))`$2:`$$([char](64 + $c))`$$(1 + $Lists[$k].Count)")
            $wl.Columns.Item($c).ColumnWidth = 16
            $c++
        }
        $wl.Cells(1, $c + 1).Value2 = 'The dropdowns on the other sheets read these lists. Do not change them.'
        $wl.Cells(1, $c + 1).Font.Italic = $true

        # Playbook: one value per field, down the sheet
        $wp = $wb.Worksheets.Item('Playbook')
        $wp.Cells(1, 1).Value2 = 'Field'; $wp.Cells(1, 2).Value2 = 'Value'; $wp.Cells(1, 3).Value2 = 'What to write'
        for ($i = 0; $i -lt $PlaybookFields.Count; $i++) {
            $f = $PlaybookFields[$i]
            $wp.Cells(2 + $i, 1).Value2 = $f[0]
            $wp.Cells(2 + $i, 3).Value2 = $f[2]
            if ($example -and $example.Playbook[$f[1]]) { $wp.Cells(2 + $i, 2).Value2 = [string]$example.Playbook[$f[1]] }
            $wp.Cells(2 + $i, 2).Interior.Color = Rgb 255 249 219
            if ($f[0] -like '*`**') { $wp.Cells(2 + $i, 1).Font.Bold = $true }
        }
        foreach ($pair in @(@(7, 'Kind'), @(8, 'RunMode'))) {
            $v = $wp.Cells($pair[0], 2).Validation; $v.Delete(); [void]$v.Add(3, 1, 1, "=$($pair[1])")
        }
        $hdr = $wp.Range('A1:C1'); $hdr.Font.Bold = $true; $hdr.Font.Color = 0xFFFFFF; $hdr.Interior.Color = $Teal
        $wp.Columns.Item(1).ColumnWidth = 18; $wp.Columns.Item(2).ColumnWidth = 60; $wp.Columns.Item(3).ColumnWidth = 70
        $wp.Range('B2:B8').WrapText = $true
        $wp.Range('C2:C8').Font.Color = $Grey
        $wp.Range('A1:C8').VerticalAlignment = -4160

        # the table sheets
        foreach ($name in $Sheets.Keys) {
            $ws = $wb.Worksheets.Item($name)
            $cols = $Sheets[$name]
            for ($j = 0; $j -lt $cols.Count; $j++) {
                $cell = $ws.Cells(1, $j + 1)
                $cell.Value2 = $cols[$j].Header
                $cell.Font.Bold = $true
                if ($cols[$j].Header -like '*`**') { $cell.Interior.Color = $Teal; $cell.Font.Color = 0xFFFFFF }
                else { $cell.Interior.Color = $TealLight; $cell.Font.Color = $Ink }
                if ($cols[$j].Help) { [void]$cell.AddComment($cols[$j].Help); $cell.Comment.Shape.Width = 220; $cell.Comment.Shape.Height = 70 }
                $ws.Columns.Item($j + 1).ColumnWidth = $cols[$j].Width
                if ($cols[$j].List) {
                    $v = $ws.Range($ws.Cells(2, $j + 1), $ws.Cells(1000, $j + 1)).Validation
                    $v.Delete(); [void]$v.Add(3, 1, 1, "=$($cols[$j].List)")
                    $v.ErrorMessage = "Choose from the list (Lists sheet: $($cols[$j].List))."
                }
            }
            $ws.Rows.Item(1).WrapText = $true
            $ws.Rows.Item(1).RowHeight = 28
            $ws.Rows.Item(1).VerticalAlignment = -4108
            $key = ($name -replace ' ', '')
            # text cells: 1.1 stays 1.1 and 010 stays 010, as typed
            $ws.Range($ws.Cells(2, 1), $ws.Cells(1000, $cols.Count)).NumberFormat = '@'
            if ($example -and $example[$key]) {
                Write-Rows $ws $cols $example[$key]
                $ws.Range($ws.Cells(2, 1), $ws.Cells(1 + $example[$key].Count, $cols.Count)).VerticalAlignment = -4160
            }
            [void]$ws.Activate()
            $xl.ActiveWindow.SplitRow = 1; $xl.ActiveWindow.SplitColumn = 0; $xl.ActiveWindow.FreezePanes = $true
            $ws.Range($ws.Cells(1, 1), $ws.Cells(1, $cols.Count)).AutoFilter() | Out-Null
        }

        # Read me
        $wr = $wb.Worksheets.Item('Read me')
        $lines = @(
            @($title, 'title'),
            @('Build a playbook in this workbook, then import it into your Library: Library > Import from Excel. It arrives as a Draft (version 1.0) to check, change, submit or make workbooks from like any other playbook.', ''),
            @('', ''),
            @('How to fill it in', 'head'),
            @('1. Playbook sheet: give it a name (the only thing it must have), and a summary.', ''),
            @('2. Questions sheet: one row per question. Each needs a key (e.g. Q1) and its wording. The key joins the sheets: never change it once in use.', ''),
            @('3. Answers sheet: the answers people choose from, one row per answer, naming its question key. Give each a score to score the playbook.', ''),
            @('4. The other sheets are optional: Items (data points asked for on an answer), Dimensions (what scores add up to), Rules and Rule lines (checks and calculations on an uploaded file).', ''),
            @('5. Import it: Library > Import from Excel. Check shows every problem with its sheet and row; nothing is written until there are none.', ''),
            @('', ''),
            @('Legend', 'head'),
            @('Dark teal heading with *    must be filled in on every row you use', 'req'),
            @('Light teal heading           optional', 'opt'),
            @('Yellow cell (Playbook sheet) the values to write', 'yel'),
            @('Hover over a heading for what to write. A dropdown (e.g. Risk level) takes only the values on the Lists sheet. Yes / No columns: Yes or No (empty is No).', ''),
            @('', ''),
            @('Examples of a row', 'head'),
            @('Questions:   POL1 | 1 Policy | 10 | 1.1 | Payment policy | Is there a written supplier payment policy, approved by the board? | ... | Explicit | ... | 2 | High | ... | Finance | Finance Director', ''),
            @('Answers:     POL1 | YES | 10 | Yes, approved and reviewed in the last year | Yes | | 5 | Low | No | Strong', ''),
            @('Items:       POL1 | YES | REVIEWED | 20 | When was it last reviewed? | Last review | Date | Yes', ''),
            @('Dimensions:  D_OVERALL | Overall | Payment practice overall | Overall | 40 | ... | ({D:D_POLICY} * 2 + {D:D_PROCESS} + {D:D_EVIDENCE}) / 4 | 5 | Weak: <= 2 | Fair: <= 3.5 | Strong: otherwise | #5B4B8A', ''),
            @('Rules:       DAT1 | PROVIDED | INVOICES | DAYSTOPAY | 200 | Calculation | Days to pay | ... | WholeNumber | | datediff(day, {R:INVDATE}, {R:PAYDATE})', ''),
            @('Rule lines:  PAYSCORE | 10 | {R:DAYSTOPAY} | le | 30 | | | On time | 5 | Low', ''),
            @('', ''),
            @('Two filled-in examples come with this template: the minimum (a name, three questions and their answers) and the maximum (every sheet and column, with scoring, data points and calculations).', ''),
            @('Scores, risk and RACI: a question''s score is its chosen answer''s score x its weighting; its risk level is the answer''s. The Responsible and Accountable groups decide who sees it under My actions.', ''),
            @('Formulas: {Q:key} a question''s score, {D:key} a dimension''s, {A:key} an item''s value, {R:key} a rule''s value in a row of an uploaded file.', '')
        )
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $cell = $wr.Cells(1 + $i, 1)
            $cell.Value2 = $lines[$i][0]
            switch ($lines[$i][1]) {
                'title' { $cell.Font.Size = 16; $cell.Font.Bold = $true; $cell.Font.Color = $Teal }
                'head'  { $cell.Font.Size = 12; $cell.Font.Bold = $true; $cell.Font.Color = $Teal }
                'req'   { $wr.Cells(1 + $i, 1).Interior.Color = $Teal; $wr.Cells(1 + $i, 1).Font.Color = 0xFFFFFF }
                'opt'   { $wr.Cells(1 + $i, 1).Interior.Color = $TealLight }
                'yel'   { $wr.Cells(1 + $i, 1).Interior.Color = Rgb 255 249 219 }
            }
        }
        $wr.Columns.Item(1).ColumnWidth = 150
        $wr.Range("A2:A$($lines.Count)").WrapText = $true
        [void]$wr.Activate()
        $xl.ActiveWindow.DisplayGridlines = $false
        [void]$wr.Cells(1, 1).Select()

        if (Test-Path $path) { Remove-Item $path -Force }
        $wb.SaveAs($path, 51)
        $wb.Close($false)
        "Wrote $path"
    }
    finally {
        $xl.Quit()
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl)
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    }
}

Build (Join-Path $OutFolder 'playbook-template.xlsx') $null 'Playbook template'
Build (Join-Path $OutFolder 'playbook-template-minimum.xlsx') $Minimum 'Playbook template: minimum example'
Build (Join-Path $OutFolder 'playbook-template-maximum.xlsx') $Maximum 'Playbook template: maximum example'
