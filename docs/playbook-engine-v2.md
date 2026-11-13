# Playbook engine v2: design for review

Status: **draft for Rab's approval** (12 Nov 2026). Nothing has been built or cleared yet.

Built on Rab's template ("Athena-CE playbook structure") and on what Athena-CE and CFGC have today. One set of tables
serves every use case: the ISO 27001 / Cyber Essentials checklists, the risk register, and CFGC's data collection and
validation. New use cases should mostly need new **keywords** and playbook content, not new tables.

## 1. How it works

```
LIBRARY (the store)                          COLLECTION (an organisation's own playbooks)          WORKBOOK (where the work happens)
owned by the product's admin organisation    copied from the library, or written from scratch       pushed from a collection playbook
(Athena-CE: AthenaCE), each with its          customised: include / exclude (with a reason),         questions answered, evidence uploaded,
publisher's name                              local questions, scores, RACI, notes                   reviews, notes; can add its own questions
        |                                              |                                                    |
        |-- download (copy) ------------------------->|-- copy ("Playbook for quick checks") -->|          |
        |                                              |-- push (create a workbook) ---------------------->|
        |<-- publish (only playbooks that did not      |<-- new version -- sync ------------------------->|
             come from the library)                    |
```

- **Library** = the store. Every entry is owned by the product's admin organisation (Athena-CE: *AthenaCE*) and shows
  its **publisher** (organisation and name), so buyers know who made it available.
- **Collection** = an organisation's playbooks. A playbook gets there by **downloading** from the library (its
  `OriginPlaybooksID` records the library entry), by **copying** another collection playbook, or by being written from
  scratch. The org admin copies the master and names the copy (e.g. *Playbook for quick checks*); the copy brings every
  question and related row, and then the **playlist** is customised: include / exclude each section or question with a
  reason. Excluding a question excludes its answers, reports and conditions with it.
- **Workbook** = a playbook pushed into use. It is a snapshot: later edits to the playbook never change it silently.
  It can add its own questions, mark questions not applicable (with a reason), and **sync** to pick up the playbook's
  newer version.
- **Publishing:** an organisation can publish a collection playbook to the library **only if it did not come from the
  library** (`OriginPlaybooksID` is empty), even if customised.
- **Locking:** a playbook (library or collection) can be amended **only while nothing depends on it**: it has not been
  downloaded or copied, and no workbook has been pushed from it. Once locked, "Edit" creates a **new version** (a draft
  copy). Copies and workbooks move to the new version by **upgrade / sync**, never automatically.

## 2. Shared structure (CodeStore)

The tables and modules are written once, with the `{[SchemaName]}` placeholder (backticks for quotes), and stored in
`CodeStore` (category `Schema`, name `Playbooks`, versioned). An installer, `CodeStore_Install @inCategory, @inName`,
replaces the placeholders and runs it for its own schema, so ACE, CFG and premium schemas get identical engines. The
master text lives in the repo (`sql/shared/`), and a setup script loads it into each schema's CodeStore.

## 3. Keywords (the lists)

Every list is a keyword category on the System organisation, as today. Planned categories (values are examples):

| Category | Values |
|---|---|
| `PlaybookKind` | Library, Collection |
| `PlaybookState` | Draft, Published, Superseded, Retired |
| `ListingStatus` | Published, Private, Withdrawn |
| `AnswerType` | Choice, MultiChoice, Number, Text, Date, YesNo, Document, Report (data upload), Action (system step), Review, Mapping, SignOff, Risk |
| `AnswerDimension` | Likelihood, Impact (for Risk; others later) |
| `RiskLevel` | Low, Medium, High, Critical |
| `Impact` | Low, Medium, High |
| `Direction` | Higher, Lower |
| `RACI` | R, A, C, I |
| `ConditionOperator` | Equals, NotEquals, GreaterThan, LessThan, Contains, Answered |
| `ConditionAction` | Show, Hide, Require, RequireEvidence |
| `ReportType` | CSV, XLSX, PDF, DOCX, Screenshot, API |
| `FieldType` | Text, Number, Date, Money, Boolean |
| `CheckType` | Missing, NotDate, NotNumber, DateBefore, ZeroOrNegative, Negative, Outlier, Duplicate (Data Harvester) |
| `OnDetection` | Reject, Warn |
| `ValidationStatus` | Pending, Valid, Rejected |
| `WorkbookState` | Draft, In progress, In review, Approved, Closed |
| `ResponseStatus` | Not started, Answered, In review, Accepted, Not applicable |
| `ResponseField` | InherentLikelihood, InherentImpact, ResidualLikelihood, ResidualImpact, Treatment, NextReview, SourceColumn ... |
| `ResponseSet_*` | the standard answer sets (YesNo, Implementation, Conformity, Measured, Document, Likelihood, Impact ...) |
| `InclusionBasis` | as today (SoA) |

## 4. Tables

Common to every table (as today): `ID` identity, `<Table>ID` text key from `GETUniqueID`, `StatusID` (RecordState),
`OrganisationsID`, `Created/CreatedBy/Modified/ModifiedBy`, a `Transactions_` archive and the MasterTrigger.
**N** = also has `Notes` + `Notes_History` (the journal, saved by `Notes_Save`).

### 4.1 Definition: playbooks (library and collection in the same tables)

**Playbooks** (N): one row per playbook version.

| Column | Purpose |
|---|---|
| `KindID` | Library / Collection |
| `Name`, `Title`, `Description` | e.g. *ISO/IEC 27001:2022*, the collection's own title |
| `StandardName`, `StandardVersion` | ISO 27001, 2022 |
| `Version`, `StateID`, `PreviousVersionID` | version chain; Draft / Published / Superseded / Retired |
| `SourcePlaybooksID` | the playbook it was copied from (library entry or another collection playbook) |
| `OriginPlaybooksID` | the **library entry** it was first downloaded from; empty = the organisation's own |
| `PublisherOrganisationsID`, `PublisherName` | library: who made it available |
| `PublishedFromPlaybooksID` | library entry published from a collection: which one |
| `ValidFrom`, `ValidTo` | effective dates |

`Playbook_IsLocked(id)` (function): downloaded or copied (another playbook has it as `SourcePlaybooksID`) or pushed to a workbook.

**Playbooks_Listing**: the store page of a library entry: `ListingStatusID`, `Summary`, `Listing`, `DownloadPrice`,
`ExecutionPrice`, `UpgradePrice`, `Currency`, `Published`, `PublishedBy`. (Purchases, executions, notifications and
feedback stay as they are, pointing at `PlaybooksID`.)

**Playbooks_Sections** (N): nested sections. `ParentSectionsID`, `SectionKey` (stable across copies), `Code` (A.5),
`Name`, `Description`, `SortOrder`, `Weighting`, `IsIncluded`, `ExclusionReason`.

**Playbooks_Questions** (N): the requirement.

| Column | Purpose |
|---|---|
| `SectionsID`, `SortOrder` | where it sits |
| `QuestionKey` | **stable across copies and versions**: what sync matches on |
| `ParentQuestionsID` | key questions under a document (today's `ParentReference`) |
| `Reference`, `Code` | control reference (A.5.17), question code (SEC-PWD-001) |
| `Title`, `Question`, `QuestionPlain`, `Guidance` | wording |
| `AnswerTypeID` | see keywords |
| `Unit`, `DirectionID`, `PassValue`, `WarnValue`, `MinValue`, `MaxValue` | number targets (today's rules table) |
| `Weighting`, `MaxScore`, `PassScore` | scoring |
| `AllowNA`, `CommentRequired`, `EvidenceRequired` | answering rules |
| `ImpactID`, `RiskStatement` | the executive summary |
| `DefaultGroupName` | the team it goes to |
| `IsIncluded`, `ExclusionReason` | the playlist |
| `InclusionBasisIDs`, `InclusionJustification` | Statement of Applicability |
| `IsLocal` | added in this playbook (not from its source); a sync never removes it |

**Playbooks_Answer_Options**: the permitted answers. `OptionKey` (stable), `DimensionID` (empty, or Likelihood /
Impact for Risk), `SortOrder`, `AnswerText`, `AnswerValue`, `KeywordsID` (standard set), `Score`, `RiskLevelID`,
`RequiresComment`, `RequiresEvidence`, `IsFailCondition`, `TriggersAction`, `IsIncluded`.

**Playbooks_Question_Categories**: tags (the spider chart axes): `QuestionsID`, `CategoryName`.

**Playbooks_Question_RACI**: one row per role: `QuestionsID`, `RACIID`, `GroupName` / `GroupsID` / `RoleName` / `UsersID`, `IsRequired`.

**Playbooks_Question_Conditions**: `QuestionsID`, `DependsOnQuestionsID`, `OperatorID`, `OptionsID` or `Value`, `ActionID`.

### 4.2 Definition: reports (the evidence and data a question needs)

**Reports** (N), owned by the organisation that defines them (library reports by the admin organisation), versioned
like playbooks: `ReportKey`, `Code`, `Name`, `Description`, `SourceSystem`, `ReportTypeID`, `Instructions`,
`MaxAgeDays`, `MinAgeDays`, `MaxFileSizeMB`, `AllowedExtensions`, `ContainsPersonalData`, `ContainsSensitiveData`,
`ValidationInstructions`, `ExampleFileName`, `ProcessTaskType` (automatic analysis, e.g. the AD password check).

**Reports_Fields**: the columns a data report must have: `SortOrder`, `FieldName`, `FieldTypeID`, `IsRequired`,
`Aliases` (column names it is often called), `Description`. *(CFGC: the Data Harvester's desired columns.)*

**Reports_Rules**: validation: `RuleCode`, `RuleName`, `CheckTypeID`, `Field1`, `Field2`, `Value`, `OnDetectionID`,
`UnlessCheckTypeID`, `UnlessField1`, `RuleStateID`. *(CFGC: `DHS_ConfigValidationRules` 3.00 - 3.09.)*

**Playbooks_Question_Reports**: `QuestionsID`, `ReportsID`, `IsRequired`, `Purpose`, `SortOrder` (many to many).

### 4.3 Execution: workbooks

**Workbooks** (N): as today, plus `PlaybooksID` (the collection playbook), `PlaybookVersion`, `StateID`,
`PeriodStart`, `PeriodEnd`, `ApprovedBy`, `ApprovedDate`, `LastSynced`, `IsLive` (a standing workbook such as the
risk register, reviewed rather than completed).

**Workbooks_Questions** (N): the snapshot of each question in this workbook, with its current answer.

| Column | Purpose |
|---|---|
| `QuestionsID`, `QuestionKey`, `SourceHash` | where it came from; the hash tells sync whether the playbook changed it |
| section, reference, title, wording, answer type, targets, weighting, max score, impact, risk statement | snapshot |
| `IsLocal` | added in this workbook only |
| `IsApplicable`, `NotApplicableReason` | per workbook |
| `OptionsID`, `AnswerText`, `Score`, `ResultID` | the answer, and its text and score **as they were when answered** |
| `TextValue`, `NumberValue`, `DateValue`, `Comment` | other answer types |
| `ResponseStatusID`, `AnsweredBy`, `AnsweredDate` | |
| `ReviewedBy`, `ReviewedDate`, `ReviewerComment` | reviewer sign-off |
| `GroupsID` | the team doing it |

**Workbooks_Answer_Options**: the options snapshot for each workbook question (so local questions have answers, and
history never changes).

**Workbooks_Response_Values**: extra or multiple values: `WorkbookQuestionsID`, `FieldID` (ResponseField keyword) or
`OptionsID`, `TextValue`, `NumberValue`, `DateValue`, `SortOrder`. Multi-choice, the risk dimensions, column mapping.

**Workbooks_RACI**: the actual people: `WorkbookQuestionsID`, `RACIID`, `GroupsID` / `UsersID`, `AssignedBy`,
`AssignedDate`, `DueDate`, `CompletedDate`.

**Workbooks_Evidence** (replaces `Evidence_Uploads`): `WorkbookQuestionsID`, `ReportsID`, `FileName`, `StorageURI`,
`MimeType`, `FileSizeBytes`, `FileHash` (SHA-256), `ReportGeneratedDate`, `UploadedBy`, `UploadedDate`,
`IsWithinAgeLimit`, `ValidationStatusID`, `ValidatedBy`, `ValidatedDate`, `ValidationComments`, `ImportRunID`
(the Data Harvester run), `RowsProcessed`, `Summary`, `OverallRisk`.

**Workbooks_Evidence_Findings**: what checking the evidence found: `EvidenceID`, `RuleCode`, `Category`, `ItemCount`,
`Severity`, `Detail`. *(CFGC: the rows per rule now in `DHS_LogValidation`.)*

**Workbooks_Reviews**: periodic review snapshots of a live workbook or of one question in it: `WorkbookQuestionsID`
(optional), `ReviewDate`, `ReviewedBy`, `Score`, `Rating`, `StateID`, `Values` (JSON of the response values),
`Note`, `NextReview`. *(Replaces `Risk_Reviews`.)*

## 5. Processes (procedures)

Built 12 Nov 2026 in `sql/shared/modules` (installed by `install-shared.ps1`; tested end to end in ACE).

| Procedure | Commands | Who (portal) |
|---|---|---|
| `Playbook_Manage` | `DOWNLOAD` library -> collection (records `OriginPlaybooksID`; free only for now; refuses a second copy) · `COPY` collection -> collection with a new name · `NEWVERSION` a draft of a locked playbook · `RELEASE` draft -> Published, the previous version Superseded · `RETIRE` · `PUBLISH` own playbook -> library (owner = `Library_OwnerID()`, publisher = the organisation; later publishes are new versions) · `UPGRADE` to the source's newer version as a new draft, keeping the organisation's changes, own rows, RACI and notes | Org Admin |
| `Playbook_Edit` | `ADD` / `UPDATE` / `DELETE` / `INCLUDE` / `EXCLUDE` (with a reason) on Playbook, Section, Question, Option, RACI, Category, Condition, Report; fields as JSON by column name (keywords by name); refused once locked | Org Admin |
| `Workbook_Create` | push a collection playbook into a workbook (`@inIsLive` for a standing one); excluded questions go in Not applicable + `AdminOnly`; locks the playbook | Org Admin |
| `Workbook_Sync` | `PREVIEW` / `APPLY`: Add, Update (answers kept; answered ones `NeedsReview`), Exclude, Include, Remove (kept as Not applicable); own questions untouched | preview: Write; apply: Org Admin |
| `Workbook_Question` | `ADD` / `UPDATE` / `DELETE` a workbook's own question (answers as JSON; a Risk question gets the standard ratings and 1-5 scales); `SETAPPLICABLE` with a reason | Write; delete and applicability: Org Admin |
| `Workbook_Answer` | `ANSWER` every type (Choice, Number -> Pass/Warn/Fail, Text, Date, MultiChoice, Risk = likelihood x impact -> Low/Medium/High/Critical, plus any ResponseField value); `CLEAR`; `REVIEW` accept / send back | Write; review: Org Admin |
| `Workbook_Review` | a review snapshot of a workbook or one question (score, rating, status, values, note, next review) | Write |
| `Workbook_Evidence` | `ADD` (hash, age check against the report's MaxAgeDays) · `VALIDATE` Valid / Rejected · `FINDINGS` (system only) | Write; validate: Org Admin |
| `Notes_Save` v2 | a note on any record of any table, into its journal | per record type |

Internal (no portal access): `Playbook_CopyContent` (by key), `Playbook_CopyInternal`, `Workbook_AddQuestions`, `Workbook_Recount`,
`CodeStore_InstallTable`. Helpers: `KW`, `KWName`, `Library_OwnerID`, `Playbook_IsLocked`, `Playbook_QuestionHash`, `Risk_Level`,
`Playbook_VersionChain`; views `Playbooks_View`, `Playbooks_Questions_View`, `Workbooks_Questions_View`.

Security is as today: every procedure checks `Session_Check`; the portal reads only `Portal_` views.

## 6. The three use cases

- **ISO 27001 / Cyber Essentials:** library masters; the organisation downloads, copies to *Quick checks*, excludes
  what it does not need (reason recorded); workbooks pushed from it; the SoA and executive summary as today.
- **Risk register:** the master holds the standard **areas of risk** as questions with answer type **Risk**:
  likelihood and impact options (`DimensionID`), before and after controls, stored in `Workbooks_Response_Values`,
  rolling up to a normal scored answer (Low / Medium / High / Critical) so scores, progress, RACI and reports work as
  for any playbook. One **live** workbook per organisation; new risks are added in the playbook (and synced) or as local
  questions in the workbook; reviews are `Workbooks_Reviews`. The workbook shows a Risks view: register grid, heat map,
  review log.
- **CFGC AR model:** questions with answer types Report, Mapping, Action, Review, SignOff; question 2.5 links to the
  report *AR ledger export*, whose fields and rules are the Data Harvester's column list and rules 3.00 - 3.09; the
  client's mapping is stored as response values; each upload is evidence with its hash and import run, and the
  validation counts are its findings.

## 7. Data reset and demo

All playbook, collection, workbook, evidence and store data is cleared (both products), then:

- **Library (Athena-CE, owned by AthenaCE, publisher AthenaCE):** ISO/IEC 27001:2022 (121 questions), Cyber Essentials
  Readiness Check (22), Risk Register (standard areas of risk).
- **ACE-DemoClient:** all three downloaded into its collection as if from the store; workbooks *ISO 27001 Readiness
  Assessment* and *Cyber Essentials Readiness 2026* in progress, and *Risk Register* live with the demo risks and
  reviews, so the reports (operational, executive summary, SoA, risk view) show realistic figures.
- **CFGC:** the Accounts Receivable Model in its library; Nova Forge's copy and its workbook *AR review Q4 2026*
  answered to step 4.1 as now.
- Other demo organisations (TF-DemoClient, The Firm Ltd) start with empty collections unless you want them seeded too.

## 8. Build order

1. Shared script in CodeStore + installer; keywords.
2. Tables and procedures (copy, edit / lock / version, publish, upgrade, push, sync, answer, review, evidence).
3. Portal views and pages: library, collection playlist editor, workbook (document / grid, local questions,
   applicability, sync preview, notes), risk view, evidence.
4. Data reset and demo seed (Athena-CE, then CFGC).
5. CFGC: move the Data Harvester configuration under Reports.

## 9. Decisions (Rab, 12 Nov 2026)

1. **CFGC's library** is owned by **Cash for Growth Club**, which is also the publisher of the sample playbooks.
   (CFGC Administration keeps platform-admin access to everything.) Athena-CE's library is owned by AthenaCE.
2. **Excluded questions** go into the workbook as *Not applicable* with the reason, **assigned to the Org Admins**:
   only Org Admins see them (in the workbook too), and they can bring them back in, e.g. for a future version.
3. **Risk answers** as described, as long as the register can be maintained and added to over time (it can: new areas
   via the playbook and sync, or as local questions in the live workbook; reviews keep the history).
4. **TF-DemoClient and The Firm Ltd** are seeded too.
5. **Every record has `Notes` + `Notes_History`**, so changes to notes, and who made them, are kept for audit, on top
   of the `Transactions_` archive of every change to the record.
6. **The table definitions themselves live in CodeStore** (category `Table`), with `{[SchemaName]}`, backticks for
   quotes, and two tokens the installer expands so every table has the same standard columns:
   - `{@KeyColumns}` = `ID` (identity), `<Table>ID`, `StatusID`, `OrganisationsID`
   - `{@AuditColumns}` = `Notes`, `Notes_History`, `Created`, `CreatedBy`, `Modified`, `ModifiedBy`

   `CodeStore_InstallTable` creates the table, its `Transactions_` archive (same columns, same order) and its
   MasterTrigger; when the template gains a column later, it adds it to both the table and the archive.
