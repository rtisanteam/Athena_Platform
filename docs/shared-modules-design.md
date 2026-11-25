# Shared modules: data points, benchmarks, reports and the forms builder

Status: **draft for Rab's review** (25 Nov 2026). Nothing has been built.

The aim is to complete the ecosystem: CFGC, Athena-CE and QwikWins can then collect anything (forms), show anything
(reports), and put it in context (benchmarks). The principle is the one the platform has always followed: **build once,
share the feature, adjust as needed.** Every module here is built once and used by all three products. Each product
adds its own data and settings, not its own copy of the code.

This note builds on:
- `reporting/DESIGN.md`: the reporting module, 2 Nov 2026;
- the reporting process agreed on 13 Nov 2026: chartable data points, saved layouts, nightly snapshots;
- `docs/qwikwins-design.md`: journeys, show-when, apps as answer data, workbook links.

---

## 1. One shared component library

**The problem today.** The database side is already shared: the engine is built from one set of `{[SchemaName]}`
templates into CFGC, ACE and QWS. The screens are not. The QwikWins portal is a copy of the Athena-CE portal, and the
CFGC portal is a third copy. A change to the playbook screens currently means three edits.

**The change.** A Razor Class Library, **`Rtisan.Shared`**, referenced by every portal. It holds:
- the playbook screens and components: Store, Library and Workbook lists, the playbook record, actions, notes, screen
  instructions, dialogs;
- the new modules in this note: charts, the report designer, the forms builder.

Each portal keeps only what is its own: sign-in, branding (logo, colours, tagline), the side menu, and genuinely
product-specific pages such as CFGC's data upload.

**How a portal plugs in.** Each portal provides a small adapter:
- its database access (`{S}` schema and session);
- its product name and branding;
- what its roles may do.

A shared screen never names a product. Where products differ, the difference is a setting, not a code fork.

## 2. Data points: one view per product

Every value that can be charted comes out as a **data point**: a label and a value, plus where it came from.

### The view: `{S}.Portal_DataPoints`

| Column | Meaning |
|---|---|
| OrganisationsID | Whose data |
| PlaybooksID, WorkbookName | The workbook (and so its playbook and version) |
| ContentKey | The stable playbook key (the same across copies and versions) |
| StepKey | The question or step (`QuestionKey`) |
| DataKey | The data item (`DataKey`), e.g. `DIR_PWDAGE`, `INV_VALUE`, `MOOD` |
| SourceKind | `Answer`, `File` or `App` |
| Series | Optional grouping, e.g. account type or section |
| Label | What the value is called, e.g. `Admin`, `DD 10`, `Happy` |
| Value | The number |
| Unit | Days, £, %, points… |
| DataDate | When the value applies (the file's data date, or the answer date) |
| BandLabel | The benchmark band the value falls in (section 3) |
| RiskValue | 0–100, where a rule set one |

### Where the rows come from

| Source | Example | How it becomes rows |
|---|---|---|
| **Answers** | A score, a number, a date | One row per answered value. Today's chartable rule: non-text answers are chartable by default; the playbook can switch a question on or off, and a downloading organisation can override. |
| **Files** | CFGC: invoice value by DD band. Athena: password age by account type. | A **measure** on the data item: Sum, Count, Average, Min, Max or Latest, of one field, grouped by another. E.g. *Average of `pwdage`, by `{R:DIR_TYPE}`* gives Admin 120, Service 91, User 20. |
| **Apps** | QwikWins: Happy 20, Sad −10, Depressed 25 | The app's **declared outputs** (its contract), one row per output, flowing back through the workbook link (`docs/qwikwins-design.md`, section 6). |

**Access.** The view follows the same rules as everything else:
- the session's organisation, and those below it for admins;
- partner grants;
- for app data, only where a workbook link records it.

**Trends.** A nightly task snapshots the view, as agreed on 13 Nov, so reports can show change over time.

## 3. Benchmarks are Band rules

A benchmark gives a value context, e.g. invoice size: Small up to 10,000, Medium up to 100,000, Large up to
10,000,000. **This already exists: it is a Band rule.** It is set on the step where the data is collected, with one
rule line per band.

- **A band limit can be a fixed number or the workbook's own answer.** Rule lines already hold either a value or a
  reference (`ValueRef`). So a playbook can ask a configuration question, e.g. *What is a small, medium and large
  invoice for you?* (answer data `INV_SMALL`, `INV_MEDIUM`, `INV_LARGE`). The band lines then read "up to
  `{A:INV_SMALL}`" and so on. Each workbook is measured against its own configuration, and its charts draw that
  workbook's bands.
- **Scoring and charts read the same lines,** so a value's band in the results always matches the band drawn on the
  chart.
- **Charts draw the bands** as shaded zones or target lines behind the values.
- **Organisations can adjust bands where the playbook allows** (Configure: "set values such as band limits"), and each
  change is logged in Notes.
- **Shared benchmarks:** a band set can be written once and reused by key, e.g. `BAND:INVOICE_SIZE`. Every playbook
  that uses it then agrees on what "Large" means.

## 4. Reports: the designer

A report is a **saved layout** of items, each bound to a data source. It is the Dashboards and Dashboard items design
agreed on 13 Nov.

### Layout: a grid, not free-form

| Concept | Meaning |
|---|---|
| Report | Title, description, owner, whether it travels with a playbook |
| Row | A horizontal band of the page, in order |
| Item | Sits in a row, with a width of 1–12 columns (e.g. a chart at 8 beside a text block at 4) |

A grid keeps every report tidy on screen, on a phone and in print, and it is far simpler to build and use than
drag-anywhere design.

### Item kinds

| Kind | Bound to | Options |
|---|---|---|
| **Chart** | Data points: a DataKey or a measure, a group-by, a series split, filters | Area, bar, stacked bar, column, stacked column, line, pie, donut, radar; band zones; target line; top N; labels; colours |
| **KPI tile** | One value: a total, an average, a latest value, a count | Band colour, trend arrow from the snapshots |
| **Table** | Data points, or answers | Columns, sorting, band colouring |
| **Text** | Fixed text with live placeholders, e.g. `Your level is {A:LEVEL}`, `{S:PASSEDPCT}% of checks passed` | Heading, paragraph, callout |
| **Answer** | A question's answer and comment, e.g. a summary written in the workbook | Show the question or not |

**Filters** are set on the report or on each item: playbook, workbook, section, date range and organisation (for
admins and partners).

**Building one:** pick an item, bind it, see it with live data straight away, then save.

### Reports travel with playbooks
A report can be attached to a playbook. When the playbook is downloaded, its reports come with it. Every organisation
then gets, for example, the Cyber Essentials risk summary or the tea course progress report without building it.
Organisations can copy and adjust a report for themselves.

Who designs reports: Org Admins and Portal Admins. Who sees them: everyone in the organisation, within their access.

## 5. The forms builder is a playbook editor

**A playbook is already a form.** It has questions (fields), answers (choices), answer data (what to collect next:
text, number, date, file, choice, link, app), rules (validation, calculation, scoring) and sections. So the forms
builder is **a visual editor over the playbook structure, not a new engine.** A form built with it gets versions, notes,
the Store, Library, workbooks, rules, apps and reports, with nothing to build twice.

### Branching is show-when
Branching uses the **show-when** condition designed for QwikWins journeys. Each question or section can carry a
condition such as:
- `{A:HAS_STAFF} = 'Yes'`
- `{R:LEVEL} = 'Advanced'`
- `{A:INV_VALUE} > 100000`

A person sees only the steps that apply to them. The order stays the form's order, so a form cannot loop or reach a
dead end. Going back to an earlier section is the limited **repeat section** action, with an attempt limit.

### What the builder offers

| Area | What the author does |
|---|---|
| **Structure** | Add, move and rename sections and questions; a live preview beside the editor |
| **Answers** | Choose a type (single choice, multiple choice, yes / no, number, date, text, file, app), with scores |
| **Follow-on data** | Add what an answer asks for next (the answer data), e.g. *if Yes, upload the policy* |
| **Branching** | Show-when conditions built from drop-downs (question, comparison, value), not typed |
| **Rules** | Validation (required, range, format), calculations and bands, from the rule editor (stage 2) |
| **Checking** | *Test this form*: answer it as a person would, see which steps appear, see the scores and bands |

### Who uses it in each product
- **CFGC:** Club admins build data collection forms and checklists.
- **Athena-CE:** authors build compliance checklists (the ISO and Cyber Essentials playbooks are forms).
- **QwikWins:** Wayfinders build courses, diagnostics and apps.

## 6. What exists and what is new

| Already exists | New |
|---|---|
| The engine in every schema from one set of templates | `Rtisan.Shared`: the screens, built once |
| Questions, answers, answer data, rules, Band rules, risk values | `Portal_DataPoints` per schema; measures on file data items; nightly snapshot |
| Chartable answers (agreed 13 Nov), `reporting/DESIGN.md` | Report layouts (rows and items), the designer, reports attached to playbooks |
| Store / Library / Workbook, versions, notes | Show-when; repeat section; the forms builder screens |
| App outputs and workbook links (designed for QwikWins) | Shared band sets by key |

## 7. Order

Each step is useful on its own and makes the next one easier.

1. **`Rtisan.Shared`.** Move the common playbook screens in, so every later feature is built once.
2. **Stage 2 rule engine.** Evaluate rules live: Field, Calculation, Check, Band, Score, and show-when. Everything
   below depends on it.
3. **Journeys and app steps:** show-when, the App answer data type, workbook assignment and workbook links.
4. **Data points and charts:** `Portal_DataPoints` and the chart component, with a few fixed reports per product
   (e.g. today's Operational and Executive summaries become the first saved layouts).
5. **Report designer** on the grid layout.
6. **Forms builder,** the visual playbook editor.

## 8. Open questions

1. **File measures:** should every uploaded file's data item offer measures, or only those the author marks as
   chartable?
2. **Band sets:** written per playbook only, or also as shared band sets reused across playbooks?
3. **Report sharing:** can a Wayfinder (or a partner) see a combined report across their clients, e.g. average
   diagnostic score across Acme's staff? It needs partner access and consent.
4. **Print and export:** should reports export to PDF from the start, or come later?
5. **Forms builder scope for version one:** structure, answers and branching first, with the rule editor added when
   stage 2 is built?
