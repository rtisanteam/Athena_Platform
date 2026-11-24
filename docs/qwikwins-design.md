# QwikWins (schema QWS): design note

Status: **draft for Rab's review** (24 Nov 2026). Nothing has been built.

QwikWins is a platform where experienced people (**Wayfinders**) share how they do things, and learners
(**Pathfinders**) learn to apply it faster. Content comes as **courses** at three levels (Beginner, Intermediate,
Advanced), **diagnostics** that find a learner's level, and **apps**: tools a learner keeps using after the course.

The aim of this design is to **change the existing structure as little as possible**. QwikWins runs on the same
foundation as CFGC and Athena-CE (`build_cfgc.ps1 -Schema QWS`): organisations, users, groups, the Store / Library /
Workbook flow, versions, notes and the rule engine. Most of QwikWins is new *content types and keywords*; the few new
pieces are listed in section 10.

---

## 1. Organisations and roles

The journey is the same one the Athena-CE demo already follows (author → Store → client), with new names.

| QwikWins | What it is | Athena-CE today |
|---|---|---|
| **QWS** (platform admin organisation) | Runs the platform and the Store; approves what is published | AthenaCE |
| **Wayfinder organisation**, e.g. *J's Tuition Club* | Authors courses and tools in its Library and publishes them | ACE-DemoClient |
| **Joe** | The Wayfinder organisation's admin | Organisation admin |
| **Client organisations**, e.g. *J's Community*, *Acme Ltd* | Where the people who use Joe's content sit. Parent = J's Tuition Club | TF-DemoClient, The Firm Ltd |
| **Subscribers** group in each client | The Pathfinders; workbooks only | Groups / Groups_Members |

```
QWS (platform, runs the Store)
 └─ J's Tuition Club (Wayfinder org, admin: Joe)        authors + publishes
     ├─ J's Community (client, type Community)          open to individuals Joe invites
     │    └─ Subscribers group: Pathfinders
     └─ Acme Ltd (client, type Client)                  a business that bought Joe's content
          └─ Subscribers group: Acme's staff
```

- A client's link to its Wayfinder uses the existing `Organisations.ParentOrganisationsID`.
- The organisation's kind uses the existing `Organisations.oTypeID`: new keyword values **Wayfinder**, **Community**,
  **Client**. A *Community* is simply a client organisation made for individuals; there is no separate community concept.
- **Joe can create client organisations, but only under his own organisation** (a new, narrow permission), so he can
  onboard a new buyer without asking the QWS admin each time.
- **Subscriber** is a new role: the person can see and work on **their own workbooks only**. No Library, no editing.

## 2. Content types

Every piece of content is a playbook, distinguished by a new **playbook type** keyword:

| Type | Purpose | How a Pathfinder meets it |
|---|---|---|
| **Course** | A journey: diagnostic → content at the right level → scenario checks → next section | Subscribes, works through it |
| **Diagnostic** | Finds a person's level on a topic; returns a score and a level | Standalone, or called from a course step |
| **App** | A tool kept and used after learning (e.g. a brew planner) | Subscribes, runs it whenever needed |

Diagnostics and apps are **tools**. They are built in QWS by an admin or Wayfinder, and they must work **on their own**:
a tool knows nothing about the courses that use it.

## 3. The Store and who sees what

Joe publishes to the QWS Store, as Athena-CE authors do today. What is new is the **audience** of each Store item:

| Audience | Who can see it |
|---|---|
| Specific client organisations | Only those clients (e.g. *Corporate tea service* for Acme Ltd only) |
| All of the publisher's clients | Every client under J's Tuition Club |
| Public | Anyone on the platform |

A client admin (or Joe on the client's behalf) sees the items offered to that client and makes them available to its
Subscribers.

## 4. Getting people in: invitations

1. Joe (or a client admin) creates an **invitation** for a client organisation: one person by email, or a reusable
   link for a community, with an expiry and an optional limit on uses.
2. The person opens the link, registers (or signs in, if they already have a login), and is added to that client
   organisation and its **Subscribers** group.
3. The link carries a single-use code only, never personal data. Every invitation and acceptance is logged in Notes.

**One login, several organisations.** A person can belong to J's Community *and* get access through their employer,
Acme Ltd. The user portal shows their workbooks from every organisation they belong to.

## 5. Entitlements: bundles and subscriptions

Being allowed to run something is kept separate from each run. An **entitlement** records:

| Field | Meaning |
|---|---|
| Who | A user, or a client organisation (seats bought by a business) |
| What | The Store item (course or tool) |
| Runs allowed / used | e.g. a **bundle** of 5; empty = unlimited |
| Valid from / to | A **subscription for a period**, e.g. 12 months of unlimited runs |
| Source | Bought, given by Joe, included in a course |

- **Bundle:** the first purchase gives N runs; each new workbook uses one.
- **Subscription:** unlimited (or capped) runs until the end date.
- When runs or time run out, *Run again* explains why and links to the Store item.
- **A course includes the tool runs it needs**, so a learner never meets a paywall half-way through a course.
- The prices already have columns (`Playbooks_Listing`: `DownloadPrice`, `ExecutionPrice`, `UpgradePrice`).
  Entitlements are recorded first; taking payment (e.g. Stripe) comes later.

## 6. Workbooks: assigned to a person

Each run of a course or tool is a **workbook**. The person can see the history of everything they have done, and a
diagnostic run several times shows their progress over time.

New on the restructured tables (the old engine had `Workbooks_Assignments`; the new `Playbooks` table has no assignee):

| Addition | Purpose |
|---|---|
| **Assigned user** (+ assigned by, date) on a workbook | Whose workbook it is. A Subscriber sees only workbooks assigned to them |
| **Workbook links** (a small table) | Records that a course step uses a tool workbook (see below) |
| **Entitlement used** | Which bundle or subscription the run counted against |

**Assignment is for every product.** The field sits on the shared `Playbooks` table, so CFGC and Athena-CE get it too.
There it is optional: for example, a Cyber Essentials workbook assigned to the person responsible for it. The
question-level RACI groups stay as they are.

**Workbook links: how a course gets to see a tool's results.** Each link records:
- the course workbook and the step;
- the tool workbook;
- **how** it was linked: *Created by the course*, or *Reused by the learner* (they chose "Use your result from 18 Nov");
- who linked it, and when. It is also logged in Notes.

The rules:
- **A course can see a tool's results only where a link records it.** A standalone run with no link is private to the
  learner, apart from the client admin and the Wayfinder under the visibility rules in section 9.
- **Reusing a result is the learner's choice.** Pressing *Use your result* creates the link, and that is their consent.
- **The course sees only the tool's declared outputs** (score, level, weak areas), not the learner's individual
  answers inside the tool.
- **One run can feed several courses**, each through its own link. A table allows this; a single "parent" field
  would not.

**How a course gets a diagnostic for a learner:** when the learner reaches the diagnostic step, the course **creates
the diagnostic workbook in the client organisation, assigns it to the learner, and links it to the step**. It uses
the course's included runs.

- **If the learner already has a recent result** from the same diagnostic (within a freshness period set on the step,
  e.g. 30 days), the step offers *Use your result from 18 Nov* or *Run it again*.
- A Wayfinder or client admin can also **assign** a tool to someone directly (e.g. "everyone in Acme takes the
  diagnostic before the workshop").

## 7. The course journey

Steps are playbook questions. What makes the playbook a journey is that **each step decides whether it appears**.

| Piece | How it works | Exists? |
|---|---|---|
| **Show-when** on a question or section | e.g. `{R:LEVEL} = 'Intermediate'`; the learner sees only matching steps | New |
| **Band** rule | Turns a score into a level or pass/fail | Yes |
| **Content** answer data | A deck or video link plus a range (slides 8–10, minutes 8–12); marked viewed | New response type |
| **Tool** answer data | Which tool, the parameters passed in, the outputs wanted back | New response type |
| **Repeat section** | Sends the learner back (e.g. to Beginner content) after a failed check, with an attempt limit | New action |
| Scored multiple choice | Scenario checks | Yes |

**Tool handoff, step by step**

1. The learner reaches a Tool step and presses **Start**. A tool workbook is created, assigned to them and linked to
   the step (section 6).
2. They complete the tool. It works exactly as it does on its own.
3. The tool offers **Back to your course**. If they leave and return later, the step shows **Load my results**.
4. The step copies the tool's named outputs (e.g. `SCORE`, `LEVEL`) into its answer data. The rules run, and the
   next step appears.

Results pass through the database, never through the browser or a link.

**A tool's outputs are a contract.** A tool declares what it returns. A change that breaks that contract is a new
version, so courses using the old version keep working.

## 8. The user portal (Pathfinders)

A separate, simple portal for Subscribers:

- **My learning:** courses in progress, with the next step shown.
- **My tools:** apps and diagnostics available to me, with **Run** / **Run again** and the runs left.
- **My results:** every completed workbook, with diagnostic scores over time.
- **My communities:** the organisations I belong to.

A Subscriber always sees **their own results**. They never see anyone else's.

## 9. Who sees a Subscriber's results

| Who | Sees | How |
|---|---|---|
| The Subscriber | Their own workbooks and results | Assigned user |
| The client organisation's admin (e.g. Acme) | Their own people's progress | Same organisation |
| Joe (the Wayfinder) | His clients' Subscribers' progress, for mentoring | The existing **Partner_Access** grants: explicit, per person and per client, ReadOnly or Full, revocable by the client, logged |
| The QWS admin | Support access only | Platform admin |

**Consent:** joining a client organisation through an invitation states who can see results (the client admin, and
the Wayfinder through partner access). To be decided: whether a Subscriber can hide individual results from the
Wayfinder.

## 10. What exists and what is new

| Already exists | New for QwikWins |
|---|---|
| Organisations, parent link, type | Keyword values Wayfinder / Community / Client; Wayfinder may create clients under itself |
| Users, groups, members | Subscriber role (workbooks only); invitations |
| Store / Library / Workbook, SUBMIT, APPROVE, DOWNLOAD, versions | Store item **audience**; **entitlements** (bundle, period) |
| Questions, answers, answer data, rules, Band / Score | **Show-when**; **Content** and **Tool** response types; **Repeat section** with attempt limit |
| Partner_Access (parent org staff into client data) | Applied to Wayfinder → client |
| Notes standard, Screen instructions | User portal for Subscribers |
| | Workbook **assigned user** (all products), **workbook links** (course ↔ tool, the access rule), **entitlement used** |

## 11. What it depends on

- **Stage 2 rule engine:** evaluating rules live (Band, Score, show-when) rather than only storing them.
- **Stage 4 workbook answering:** the screens where a person works through a workbook.

Both are already planned for CFGC and Athena-CE. Show-when, assigned workbooks and tool handoff are useful to them too:
Athena could hide follow-up questions after a *No*, and its evidence reports are really tools.

## 12. Worked example: *Making the perfect cup of tea*

1. **Tea diagnostic** (tool). It returns `SCORE` and `LEVEL`.
2. **Band** rule: below 40 → Beginner, 40–70 → Intermediate, 70+ → Advanced.
3. **Content**, shown by level:
   - Beginner: hot black tea and milk (slides 1–7, video 0–7 min).
   - Intermediate: herbal and fruit tea (slides 8–10, 8–12 min).
   - Advanced: cold brew and iced (slides 11–19, 13–20 min).
4. **Scenario check:** "A guest wants iced fruit tea…" Pass → next section. Fail → repeat Beginner, up to 2 attempts,
   then Joe is notified.
5. **Brew-planner** (app). The learner keeps it after the course, under a 12-month subscription.

## 13. Open questions

1. Can a Subscriber hide individual results from the Wayfinder, or is visibility all-or-nothing on joining?
2. What happens after the last failed attempt: notify Joe, offer a mentoring session, or both?
3. Should a learner's level belong to the **person** across courses, or be worked out fresh in each course?
4. Videos and decks: linked (YouTube, Vimeo, SharePoint) or uploaded? This affects hosting cost.
5. Should Wayfinders build diagnostics from a template (questions, scoring, bands) from day one, or should we build the
   first few?
6. Should a public area exist from the start (open registration under QWS), or only invited client communities?
