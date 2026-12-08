# Public offers: a front door for each organisation (design, for review)

Rab, 5 Dec 2026: "We need to present certain workbooks for direct public consumption without needing to log in ... as lead
gen to offer short diagnostics to gain business." First case: John Elford's **Change Blockers diagnostic** (QWS), free,
leading on to 15 domain courses. The same works for Athena-CE (e.g. a short Cyber Essentials readiness check) and CFGC.

Nothing here is built. Section 8 lists the decisions, each with a default.

---

## 1. The journey

1. A visitor opens the organisation's **welcome page**, e.g. `qwikwins.../welcome/johnelford`. No sign-in.
2. They see the welcome message, contact details, a feedback box, and the **public workbooks** as cards:
   Free / a price / Coming soon.
3. They pick the Change Blockers diagnostic and **register in the same step**: name, email, a consent tick.
4. An **activation code** is shown on the screen for now; once email is built it is emailed instead. They enter it and
   choose a password.
5. They take the diagnostic and see their results (the summary you design, scores shown or not).
6. They land in the **shop view** we built for QWS members (Courses and apps, My results). The domain courses show
   there: locked until their prerequisite is done, "Recommended for you" where the diagnostic says to focus,
   "Coming soon" until John releases them.
7. Later they sign in with their email and password, take more, and **retake the diagnostic to see their progress**.

---

## 2. The welcome page (configured on the Organisation record)

A new **Public page** section on the Organisation record, for its administrators:

| Setting | Notes |
|---|---|
| Public page on / off | Off by default. Off: the link shows "not available". |
| Address | A short code, e.g. `johnelford`: `/welcome/johnelford`. Unique. |
| Title and welcome message | Formatted text, the organisation's logo above it (`oLogoPath`, already there). |
| Contact details | Name, email, phone, website. Email, phone and website are already on the record. |
| Feedback / comments | On or off. A comment becomes a **support ticket** for the organisation's admins (the Help & support module we have), so they are answered and kept. |
| Where registrants go | The organisation (or community) that new people join, as members with the shop view. |

The page is public, so it reads only through a view that returns what is marked public, and nothing else.

---

## 3. Self-registration

- **Fields:** name, email, consent ("I agree to [org] keeping my answers and contacting me about ..."), then the code.
- **Account:** a member of the "where registrants go" organisation, with the shop view (as Annie has today), and
  nothing else. It is marked *email not yet verified* while the code is only shown on screen.
- **Code:** 6 digits, kept hashed, valid for 30 minutes, 5 tries. Shown on screen now, emailed once email is built.
  Nothing else changes when that happens.
- **Already registered?** "You already have an account: sign in", with no hint as to whether the email exists to
  anyone guessing.
- **Abuse:** limits per email and per IP address (e.g. 5 registrations an hour from one address), a hidden honeypot
  field, and the registration call does nothing but register.
- **The diagnostic's own contact questions** (Elford Q1–3: name, email, work role): name and email come from the
  registration, filled in for them. Work role stays a question.

---

## 4. Public workbooks: a public-facing store

Any **workbook** can be marked public by its organisation's admins, on its Workbooks record:

| Setting | Values |
|---|---|
| Public | Yes / No |
| Availability | Available · Coming soon · Closed |
| Price | Free, a price, or **TBC** (shown as "Cost TBC") |
| Card | Short summary, an image, and the order on the welcome page |
| Prerequisites | See section 5 |

- **Free and Available:** Start.
- **Priced:** Buy (Stripe hosted Checkout, test mode first; stage 6 as planned), which grants an **entitlement**:
  person + workbook + how many runs + expiry. That covers one-offs, bundles and subscriptions later.
- **Coming soon:** the card and its summary show, with no Start. A "Tell me when it is ready" tick is easy to add.

### The Change Blockers placeholders

15 courses, one per domain, made from the diagnostic's dimensions (CB_D01 Low Emotional Capacity ... CB_D15
Inconsistent Effort). Each has:

- **Name:** the domain, e.g. "Low Emotional Capacity".
- **Summary:** the domain's description, which is already in the diagnostic. Then a line about the module, e.g. "This
  module will help you uncover what can affect your emotional capacity, and techniques to notice your default
  behaviours." John can reword each one.
- **Cost:** TBC.
- **Availability:** Coming soon.
- **Prerequisite:** the diagnostic.

---

## 5. Prerequisites

A workbook is unlocked when **any one** of its prerequisite sets is met. A set is met when **all** the workbooks in it
are completed. That covers Rab's example:

| Course | Unlocked by |
|---|---|
| Domain 1 | {Diagnostic} |
| Domain 2 | {Domain 1} **or** {Diagnostic} |
| Domain 3 | {Domain 2} **or** {Diagnostic} |

- A set may also need a **result**, e.g. "the diagnostic, with Avoidance of Discomfort in band Emerging". That lets
  the diagnostic unlock only the domains a person needs.
- **Recommended for you:** without locking anything, the shop view puts the domains from the diagnostic's
  "Where to focus first" at the top.
- Prerequisites point at workbooks in the same organisation, and the builder refuses a loop (A needs B needs A).
- A locked card says what unlocks it: "Complete the diagnostic, or Domain 1".

---

## 6. Retaking the diagnostic to see progress

Sessions already keep each attempt (Attempt 1, 2, ...), so nothing is lost when someone retakes it.

- **When:** a setting on the diagnostic: any time, or at most once every N days, or after each module.
- **Prompted by the course:** a course's last step can be "Retake the diagnostic", the Form step in the journeys
  design. On finishing it they go straight to their progress.
- **Progress, a new summary block:** for each domain, the first result and the latest (or every attempt): arrows up or
  down and the band moving from Emerging to Building to Thriving. As a chart: the radar with the first attempt as an
  outline and the latest filled in, or lines over time. The "Show the scores" switch applies here too.
- **A short check per module (option):** retake only that domain's question rather than all 15, so the course ends
  with "how has this changed?" in a minute, and the full diagnostic is kept for an occasional overall view.

---

## 7. What it adds (tables and pages)

Everything goes in the shared foundation, so all three portals get it.

| Where | What |
|---|---|
| Organisations | Public page on/off, address code, title, welcome text, feedback on/off, where registrants go |
| Playbooks (workbooks) | IsPublic, Availability, PublicPrice (null = TBC, 0 = free), card summary, image, order |
| Users | Email verified; registered from (which welcome page) |
| new **Users_Activation** | Code hash, expiry, tries |
| new **Playbooks_Prerequisites** | Workbook, set number, needed workbook, optional result condition |
| new **Entitlements** (with payments) | Person, workbook, source (Free / Purchase / Grant), runs allowed and used, expiry, payment reference |
| Pages | `/welcome/{code}` (public), registration and code, the Organisation record's Public page section, the Workbooks record's Public section, locks and "Recommended" in the shop view, a Progress summary block |
| Procedures | Public_Page (read), Public_Register (REGISTER, ACTIVATE), prerequisites in the journeys list, plus permissions |

---

## 8. Decisions (default in bold)

1. **When do they register?** **Before the diagnostic** (simple, and their answers are theirs from the start), or
   *answer first, register to see the results* (more people finish, but the answers are held without an account until
   they register).
2. **Sign-in afterwards:** **a password chosen at activation** (as now), or an emailed code every time (needs email
   first).
3. **Where do registrants land?** **The organisation's own public community** (John's: QWSJERLS), kept apart from
   client staff, or the offering organisation itself.
4. **Prerequisites:** **completion, with an optional result condition**, plus "Recommended for you" from the
   diagnostic.
5. **Retake:** **any time, prompted at the end of each module, with progress shown as first vs latest**. The short
   per-module check is an option.
6. **Feedback:** **a support ticket** for the organisation's admins, or a plain list on the Organisation record.

---

## 9. Order of work

| Phase | What | Result |
|---|---|---|
| **1. Front door** | Welcome page and its settings; self-registration with the on-screen code; public flag, availability and "Cost TBC" on workbooks; the 15 Change Blockers placeholders | Anyone can register from John's page, take the diagnostic and see their results; the domains show as Coming soon |
| **2. Paths** | Prerequisites and locks; Recommended for you; retake and the Progress block | The diagnostic unlocks the domains; people see their progress |
| **3. Paying and email** | Stripe hosted Checkout (test mode first) and entitlements; email for the code and a copy of the results | Priced courses can be bought; the code is emailed |

Phase 1 needs no payments and no email, so it can go live for the Change Blockers diagnostic on its own.
