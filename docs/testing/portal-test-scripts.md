# Portal test scripts

Status: version 1 (26 Nov 2026) for the restructured engine. Use one copy per tester per portal. Tick each step, and note anything odd with the time it happened.

**Where to sign in**

| Portal | Laptop (published) | Server, from another PC on the network |
|---|---|---|
| Athena-CE | http://localhost:5222 | http://192.168.4.3:5222 |
| Cash for Growth Club | http://localhost:5232 | http://192.168.4.3:5232 |
| QwikWins | http://localhost:5252 | http://192.168.4.3:5252 |

On the server itself, use `http://localhost:<port>`. Signing in takes the **Company code** (your organisation's code), your **User ID** and **password**, then the sign-in code shown on screen.

**Result codes:** ✔ works · ✘ fails (write what happened) · – not tried.

---

## Common to every portal (run first)

| # | Step | Expected | Result |
|---|---|---|---|
| C1 | Open the sign-in page | The product's logo and name; a version number at the bottom | |
| C2 | Sign in with a wrong password | "Sign-in failed"; nothing says whether the user exists | |
| C3 | Sign in properly | The sign-in code page, then the home page | |
| C4 | New user only: first sign-in | You're asked to set a new password before going on | |
| C5 | Open the side menu and visit each item | Every page opens; no "Something went wrong" | |
| C6 | Organisation record: details, Users tab | Your organisation's details; its people listed | |
| C7 | Org admin: **Add person** (name, email, user ID, temporary password) | The person appears marked "Invited"; they can sign in (C3, C4) | |
| C8 | Org admin: lock or unlock a person, reset their password | The change shows; it's recorded in the notes | |
| C9 | Screen instructions (the "i" or help icon on a page) | The instructions open; an admin can edit and save them | |
| C10 | Sign out, then use the browser's Back button | You're sent back to sign-in; no data shows | |

## Playbook journey (every portal)

The same steps in each product. Only the organisations differ (see each portal below).

| # | Step | Expected | Result |
|---|---|---|---|
| P1 | **Library** (author organisation) | Its own playbooks, with status (Draft, Submitted, Published) | |
| P2 | Open a playbook | Questions, answers, data items and rules; the notes panel | |
| P3 | Add a note | The note shows with your name and the time | |
| P4 | Rules: exclude one rule, give a reason, then include it again | The rule's state changes; both changes are in the notes | |
| P5 | **Submit** a Draft playbook to the Store (pick Configure or Customise) | Status Submitted; the Library copy becomes read-only | |
| P6 | Store owner: open the **Store**, find the submission, **Reject** with a reason | Status Rejected; the reason shows to the author | |
| P7 | Author: resubmit; Store owner: **Approve** | Status Published; it's listed in the Store | |
| P8 | Another organisation: Store, **Download** | The playbook appears in that organisation's Library | |
| P9 | That organisation: **New workbook** from the downloaded playbook | The workbook is listed under Workbooks | |
| P10 | Store owner: Store usage | Download and workbook counts went up; no answers are shown | |
| P11 | Author: **New version** of a published playbook | A Draft version 1.1 (or 2.0) in the Library; the old one is kept | |

Not built yet, so don't test these: answering questions in a workbook, editing question or answer wording, the rule editor, reports and charts, CFGC data upload and import.

---

## Athena-CE

Organisations: **ACEDEMO** (ACE-DemoClient, the author), **ACEADMIN** (AthenaCE, runs the Store), **ACETFDE** (TF-DemoClient, has downloaded), **ACEFIRM** (The Firm Ltd, empty).

| # | Step | Expected | Result |
|---|---|---|---|
| A1 | ACEDEMO Library | ISO 27001, Cyber Essentials Readiness Check, Cyber Essentials Demo, Risk; published by ACE-DemoClient | |
| A2 | ACEADMIN Library | Empty (AthenaCE runs the Store and authors nothing) | |
| A3 | ACEADMIN Store | All 4 playbooks published | |
| A4 | ACETFDE Library | ISO 27001 and Cyber Essentials Demo only | |
| A5 | ACEFIRM Library | Empty; download one playbook from the Store (P8), then create a workbook (P9) | |
| A6 | Open the ISO playbook | Requirement wording, "why it matters" and requirement basis on each question | |
| A7 | Run the playbook journey (P1–P11), ACEDEMO authoring and ACEADMIN approving | As in the journey table | |

## Cash for Growth Club (CFGC)

Organisations: **CFGCLUB** (Cash for Growth Club Client Manager, runs the Store and authors), **CFGADMIN** (Cash for Growth Platform Design), clients **CFGEXN**, **CFGNOVA**, **CFGSEISMIC**.

| # | Step | Expected | Result |
|---|---|---|---|
| F1 | CFGCLUB Library | Account Receivable Analysis Model | |
| F2 | Open it: Fields, Checks, Calculations, Score | 18 fields (all Must), 10 checks, 24 calculations, 1 score; each rule's text is readable | |
| F3 | Exclude a check that a calculation depends on | You're asked whether to exclude the dependants too | |
| F4 | Footer version | No "CFGC engine" after the version (CFG runs the new engine itself) | |
| F5 | A client (e.g. CFGEXN): Store, Download, New workbook | As in P8 and P9 | |
| F6 | Admin > App settings (Portal Admins only) | The settings open; secret values are hidden | |
| F7 | Run the playbook journey (P1–P11), CFGCLUB authoring and approving | As in the journey table | |

## QwikWins

Organisations: **QWSADMIN** (QWS_Admin, runs the Store), **QWSSHARE** (QwikWins Public Share, a Wayfinder), **QWSPUBLIC** (QwikWins Public Community, its subscribers), **QWSACME** (Acme Cafes Ltd, a client).

| # | Step | Expected | Result |
|---|---|---|---|
| Q1 | Sign-in page | The QwikWins logo, the tagline, navy and gold colours | |
| Q2 | QWSADMIN Store | The tea Diagnostic, the tea Course and the Brew planner app | |
| Q3 | QWSPUBLIC Library | All three | |
| Q4 | QWSACME Library | The Course and the app (no Diagnostic) | |
| Q5 | Open the Diagnostic | 10 questions, each with 4 answers | |
| Q6 | Organisations: open QwikWins Public Share | Opens (no error); Public Community is listed below it | |
| Q7 | A subscriber (e.g. anewbrew in QWSPUBLIC): what can they see? | Their organisation's playbooks and workbooks; no admin pages | |
| Q8 | Run the playbook journey (P1–P11), QWSSHARE authoring and QWSADMIN approving | As in the journey table | |
