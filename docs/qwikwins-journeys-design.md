# QwikWins journeys, forms and charts: design note

Status: **agreed with the defaults** (Rab, 2 Dec 2026: "for now go with the defaults, as the proof will be when we
create a template course"). Stage 1 is under way.

Builds on `docs/qwikwins-design.md` (organisations, Store, entitlements) and `docs/shared-modules-design.md` (data
points, Band rules, the report designer, the forms builder). Where this note differs, it says so.

The first real case is **John Elford's Change Blockers**. Today it is an MS Form plus an Excel workbook
(`johnElford_Org_Change_Blockers_v1.1 Report.xlsx`) that scores the answers and draws a radar.

---

## 1. Agreed so far (Rab, 2 Dec 2026)

1. **The same four playbook tables deliver courses, forms and checks.** Read as a journey:
   - **Playbooks:** the course or form, e.g. *Change Blockers*.
   - **Playbooks_Questions:** the steps in sequence: content to watch, a form to take, or a form's own questions.
   - **Playbooks_Answers:** the outcomes of a step, each pointing to what comes next.
   - **Playbooks_AnswerData:** what a step plays or collects: the media and its range, the form it opens, the values
     typed. Its results drive the next step.
2. **A diagnostic is its own playbook.** A course points to it with a *Form* item, so it can also be used on its own.
3. **No workbook per person.** The **workbook is the active course** (or form) for an audience. Each person who
   takes it has a **session**, and their answers go in a **separate table**. The process is the same for everyone;
   only the results differ.
4. **After a diagnostic or a check, the route is either replay the topic or go to the next topic.** A route can
   also skip a topic the learner is already strong in.
5. **Build the forms builder and the chart designer now.** The form needs laying out, and the charts follow data entry
   as a summary.
6. **Store, Library and Workbook in QwikWins:**
   - the **Store** holds courses available across organisations;
   - the **Library** is the design: courses, diagnostics and forms;
   - a **Workbook** is a course made available to a community's users.
   One of a step's answers can be **taking a payment by Stripe**.
7. **Decisions: the defaults below** (section 8). The proof will be building a template course.

## 2. The words

| Term | Meaning | Example |
|---|---|---|
| **Playbook** | The design: a course, a form (diagnostic, survey, knowledge check) or an assessment | *Change Blockers diagnostic* 1.0 |
| **Workbook** | The playbook **made active** for an audience, fixed at a version | *Change Blockers, Acme Cafés, Spring 2027*, or the public run |
| **Session** | One person's run through a workbook: progress, attempt, results | Imogen's run, started 15 Nov |
| **Response** | One answer given in a session | Q12: ranked option 3 first |
| **Result** | A scored outcome of a session, per **dimension** | *Lack of Structure*: 4, Building |
| **Dimension** | What a form measures; questions and answers count towards it | The 15 blockers, or the 8 drivers |
| **Route** | Where an answer leads | *Emerging* → replay slides 4–12; *Thriving* → next topic |

Athena-CE keeps its current model (one set of answers per workbook). The new tables let it add multi-person
workbooks later, e.g. a staff awareness survey answered by everyone.

## 3. The tables

### Existing tables, in their journey roles (new columns only)

| Table | New columns | Why |
|---|---|---|
| **Playbooks** | `PlaybookKind` (Assessment, Course, Form, Check), `RunMode` (OneSet: Athena-CE today; PerPerson: sessions) | Today QWS keeps the kind in `StandardName`; this makes it a proper field. |
| **Playbooks_Questions** | `QuestionType` (Choice, MultiChoice, Ranking, Likert, Rating, Text, LongText, Number, Date, Email, Content, Form, Info), `DimensionKey`, `IsRequired`, `PageBreak`, `ShowWhen`, `MaxAttempts` | Form question types; scoring per dimension; layout; conditional questions (show-when, from the shared design); a replay limit for course steps. |
| **Playbooks_Answers** | `NextStepKey` (none = next in order; a step key = jump or replay; `FINISH`), `SelectWhen` (the result condition that chooses this answer automatically), `Band`, `Feedback`, `Advice` | Answers are routes. A course step's answer is chosen from a result, as measured questions already choose a band from a figure. Band, Feedback and Advice hold John's Tendency, Pattern and Strategy. |
| **Playbooks_AnswerData** | New item types **Content** (`StorageURI`, `RangeFrom`, `RangeTo`, `RangeUnit` Slides or Seconds), **Form** (`FormPlaybookKey`, the outputs it brings back) and **Payment** (amount, currency, Stripe price) | What a step plays, opens or charges. |

### New tables

| Table | One row per | Holds |
|---|---|---|
| **Playbooks_Dimensions** | Dimension of a playbook | Key, name, order, colour; **its score formula** (e.g. `{SUM}`, `{AVG}`, `{RANK1} + 0.3 * {RANK2}`, `{DSUM:Blockers}`); its bands (Band rules, as in the shared design) |
| **Workbook_Sessions** | Person per run of a workbook | Workbook, person (or guest name and email), attempt, status (Started, Submitted, Complete), current step, started and finished dates, **parent session** (the course that launched the form), consent given |
| **Workbook_Responses** | Answer in a session | Session, question, answer chosen, **rank** (ranking) or selected (multi choice), value typed (text, number, date, file), when |
| **Workbook_Results** | Dimension score in a session | Session, dimension, score, band, the answer that set it (for its Feedback and Advice) |

Results are **worked out once, when a session is submitted**, and stored. Routes, charts and cohort reports then read
them without recalculating, and a later change to a playbook cannot quietly change a past result.

### Score formulas *(3 Dec 2026)*

One diagnostic adds up, another averages, another weights by rank, so **each dimension scores by a formula**
(`ScoreFormula`; none = `{AVG}`). The formula uses plain arithmetic (`+ - * /`, brackets, `round`, `abs`, `iif`,
`case`, `isnull`, …) over these references:

| Reference | What it is |
|---|---|
| `{SUM}` `{AVG}` `{MIN}` `{MAX}` `{COUNT}` | Over the dimension's answered questions. Each question's score: a choice, the answer's; ticked options, their total; a Ranking, the option ranked first; a Number or Rating, the number typed |
| `{RANK1}`, `{RANK2}`, … | The scores of the options ranked 1st, 2nd, … (John's: `{RANK1} + 0.3 * {RANK2}`) |
| `{Q:key}`, `{Q:key#2}` | Any one question's score, or the score of its option ranked 2nd |
| `{D:key}` | Another dimension's score |
| `{DSUM:set}` `{DAVG:set}` `{DMIN:set}` `{DMAX:set}` `{DCOUNT:set}` | Over a set of dimensions, e.g. an overall score `{DSUM:Blockers}` |

**How a formula is worked out**
- Formulas that use other dimensions are worked out last.
- A reference with no answer is empty.
- Anything other than numbers, arithmetic and these references is refused, so nothing else is ever run.
- If a formula fails (e.g. a division by nought), that score is left empty when a person submits; they are never stopped. A rescore reports the problem.

All of these are CodeStore table templates, installed in QWS (and ACE and CFG when wanted), with audit archives,
activity logging and Workbook_Delete covering them.

## 4. Change Blockers, end to end

### The diagnostic playbook *(Form, PerPerson)*

| Step | Type | Notes |
|---|---|---|
| Section 1, Contact information | Info + Text (name), Email, Choice (work position) | Personal data: masked for anyone but the learner and John. Consent text as in the form. |
| Section 2, Before we start | Info | The "this is not a test" text |
| Q4–Q18: 15 scenarios | **Ranking**, one per blocker (`DimensionKey`) | 3 options each, with score 2, 4 or 6 plus Band, Feedback and Advice from John's matrix |
| Q19: Thank you | LongText | Feedback |

**Scoring:** each blocker scores by its **formula**, `{RANK1} + 0.3 * {RANK2}`: the first-ranked option's score plus 30% of the second's
(so 2 to 7.2), exactly as the spreadsheet's formula does; the band and texts come from the first-ranked option. The matrix becomes the playbook's answers: **imported from the
Excel workbook**, so nothing is retyped.

**Summary (the chart designer, section 6):** a filled radar of the 15 scores, then a table per blocker: score,
tendency, pattern, strategy for improvement. This is the *CBDomainsReport* sheet, rebuilt.

### The course playbook *(Course, PerPerson)*

| Step | Answers (routes) | Item |
|---|---|---|
| 1. Welcome | Watched → next | Content: video 0:00–3:20 |
| 2. Take the diagnostic | Completed → next | Form: the diagnostic; brings back the 15 results |
| 3. Lack of Structure | **Emerging** (score 2) → Content slides 4–12, then the check · **Building** (4) → slides 13–20, then the check · **Thriving** (6) → **next topic** | Chosen automatically from the diagnostic's *Lack of Structure* result |
| 4. Check: structure | **Pass** → next topic · **Not yet** → **replay** step 3 (at most 2 attempts) | Form: a short knowledge check |
| … the other topics the same way | | |
| Finish | | The personal summary, and a certificate if wanted |

The learner sees one active course. Behind it, their course session launched a diagnostic session (its parent), and
the diagnostic's results chose their path.

### Taking payment (Stripe)

A course step can charge the learner, e.g. *Step 1: Enrol (£49)*. Its item is a **Payment**: amount, currency and the
Stripe price.
- The learner presses **Pay**. The platform asks Stripe for a **hosted Checkout page** and sends the learner there.
  QwikWins never sees or stores card details.
- Stripe sends a signed confirmation (webhook) back to the platform. The step's answer becomes **Paid**, which routes
  to the next step, and the payment reference is kept on the session.
- Until then the answer is **Not paid**, and the course waits at that step. A failed or abandoned payment can be
  retried.
- Each Wayfinder can be paid directly, if they connect their own Stripe account (Stripe Connect), or QwikWins collects
  and pays out. This is decided when stage 6 starts.
- This is separate from the **Store price**: what an organisation pays to download supplied courses and make them
  available on its community (Rab, 2 Dec 2026). A Payment step is what a person pays to take a course.
- **Both are taken by Stripe** (Rab, 2 Dec 2026): the Store's Download takes the organisation's payment through the same
  hosted Checkout before the copy is made, using the Store price already on each playbook.

Built in stage 6, on Stripe's test mode first.

## 5. The forms builder

One builder for every kind: course, diagnostic, check, survey, and Athena-CE checklists. It is the editor over the
playbook structure from the shared design, now with drag and drop.

**The screen:**
- **Left: the palette.** Question types (choice, multi, ranking, Likert, rating, text, long text, number, date, email,
  info), plus Content and Form for courses.
- **Middle: the canvas.** Sections and their questions, in order. **Drag** from the palette to add; **drag** to
  reorder questions or move them between sections. A page break sits between sections, or wherever placed.
- **Right: properties of the selected item.**
  - wording, help, required;
  - the answers, with score, dimension, band, feedback and advice;
  - the route (next step, replay, finish);
  - show-when;
  - for Content: the file and its range; for Form: the playbook it opens.

**Also:**
- **Preview:** take it as a learner would, page by page, on a computer or a phone.
- **Test with sample answers:** fills sessions with the sample generator built on 2 Dec, so the summary charts can be
  seen at once.
- **Dimensions:** a list on the playbook (name, colour, score formula, bands).
- **Import:** from an Excel matrix like John's, and later from an MS Forms export.
- **Publish:** as now: draft, submit, Store, versions, linked copies.

**The learner's side (the runner):** one page per section, a progress bar, save and come back, a mobile-first layout,
the Wayfinder's logo and colours.

**Built with:** MudBlazor's drag-and-drop containers in Rtisan.Shared, so CFGC and Athena-CE get the same builder.

## 6. The chart designer and summaries

This is the report designer from the shared design (a 12-column grid; Chart, KPI tile, Table, Text with placeholders,
Answer), with two additions for forms:
- **Result items:** a table or cards of each dimension's score, band, feedback and advice, i.e. John's report table.
- **Audience:**
  - **Personal summary:** one session, seen by the learner after submitting;
  - **Cohort summary:** all sessions of a workbook (e.g. Acme Cafés' average per blocker, the spread of bands), seen
    by the Wayfinder and, where agreed, the client.

**Chart types:**
- **First:** radar (filled or line), bar, column, stacked bar, donut and KPI tiles.
- **Then:** line over time (from the nightly snapshot) and distribution.
- Bands are drawn behind the values.

A summary is designed once on the playbook and **travels with it**. Every workbook made from it shows the same
summary. A Wayfinder can adjust their copy.

**Built with:** the radar already in Rtisan.Shared (plain SVG, prints cleanly), plus bar and column charts in the same
style. A chart library (ApexCharts for Blazor) is only needed if we want interactive zoom or tooltips later.

## 7. Order of work

| Stage | Delivers | Shows working when |
|---|---|---|
| **1. Tables and sessions** | The new columns and tables; answering in a session; scoring on submit; routes | A test session of the Change Blockers diagnostic scores 15 dimensions correctly against the spreadsheet (**done 3 Dec**: 59 of 60 match; the one difference is the spreadsheet's typo) |
| **2. Runner and import** | The learner's form runner; the Excel matrix import; a fixed personal summary (radar and table) | John's diagnostic, taken in QwikWins, gives the same report as his workbook (**built 3 Dec**: Courses and forms, the runner and the summary in the QwikWins portal; awaiting Rab's test) |
| **3. Forms builder** | Drag-and-drop editing, properties, preview, sample answers | The diagnostic can be built or changed without scripts (**built 3 Dec**: Courses and apps, Forms builder on the Library page: palette, drag to order, options with score, band and texts, Scoring with a pick-list formula editor, Preview, Workbooks brought up to date; QWS 6.11.13.018) |
| **4. Chart designer** | Saved summaries on the grid; personal and cohort; print | The personal and cohort summaries are designed in the screen, not coded (**built 3 Dec**: Summaries tab in the forms builder, personal and group, grid of charts (radar, bars, columns, stacked bands, donut), tiles, at a glance, result cards, table, text with placeholders; QWS 6.11.13.019) |
| **5. Courses** | Content items (slides, video ranges), Form steps, routes chosen by results, replay with attempts, checks | The Change Blockers course runs end to end, with paths differing by person |
| **6. Reach** | Public link and guest sessions; email of the personal summary; entitlements; **payment steps (Stripe)** | People can take it from a link, as with MS Forms, and pay to enrol |

Stages 1–2 deliver John's diagnostic, then 3–4 the builders on top of it. Each stage is shown to Rab before the next.

## 8. Decisions needed

| # | Question | Suggested default |
|---|---|---|
| 1 | Ranking score: only the top-ranked option, or all three weighted by rank? | **As John's spreadsheet does (checked 2 Dec): the first-ranked option's score plus 0.3 x the second's; the third does not count.** Set per dimension as a score formula, `{RANK1} + 0.3 * {RANK2}`, so it can change without code (3 Dec: every dimension scores by a formula, see "Score formulas") |
| 2 | John's matrix has 12 options per blocker; the form shows 3. The same 3 for everyone, or a random 3 from the 12? | The same 3 as today; random later if John wants variety on retakes |
| 3 | Report by the 15 blockers, the newer 8 drivers, or both? | Both, as two dimension sets, once John confirms which options feed which driver |
| 4 | Who can take a form: signed-in learners only, or a public link too? | Signed in first (stage 2); public link in stage 6 |
| 5 | Who sees a person's results? | The person and the Wayfinder (John), with the consent already in Section 1; a client organisation only with the person's consent |
| 6 | Course media: where are slides and videos kept, and how are they shown? | Uploaded to QwikWins storage. Slides converted to PDF pages on upload and shown x–y. Videos played in the browser from x to y (`#t=x,y`). |
| 7 | Retakes of the diagnostic | Allowed; each a new session; the latest one drives the course; history kept for trends |
