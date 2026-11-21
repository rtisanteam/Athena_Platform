# Changelog

## 6.11.13.003 (21 November 2026)

**Sub-headings say what each part shows, as in CFGC 6.11.13.023.** Each one is a bold title over a grey line, with a short line under it.

- A question's **Answers**, **Evidence** and **Notes**: in the playbook outline, the question browser and the question editor (which also points to the bin on the left). Also the **Notes** on a workbook question, and the notes **History**.
- **The user page:** the Sign-in card's buttons sit under **Actions** (reset the password, unlock, two-factor every time). The Groups card's add row sits under **Add to a group** (choose the group and the RACI role).
- `SubHeader` takes a caption.

## 6.11.13.002 (21 November 2026)

**The layout standard CFGC adopted (21 Nov), now in Athena-CE too: in every list the status comes first, then what to do, then what the row is; and pages are split into chapter-style sections.**

- **Status and actions first:**

  | List | New first columns |
  |---|---|
  | Workbooks | Status |
  | Collection | Status: retired / new version |
  | Collections | State |
  | A collection's workbooks | Status |
  | My tasks | Answer |
  | Task queue | Status |
  | Users | Status |
  | Sign-ins | Password and Locked |
  | Evidence uploads | Status |
  | Partner access | Status |
  | Workbook questions | Status, after the section grouping |
  | Workbook evidence | Checked, Accept / Reject |
  | Risks | Now, Next review, the own / not scored markers |
  | Risk reviews | Rating |
  | Playbook grids | Included |
  | Answers in the question editor | Remove |

  The organisation tree tables keep the organisation first, because the indented tree has to lead.
- **Section headings** (`SectionHeader`, as in CFGC) are a larger bold title in the brand colour with a rule across the page. They are used for:
  - Workbooks on the home page;
  - the organisation's sub-organisations and roll-up;
  - Details, Sign-in policy and Logo in the organisation settings;
  - the executive report's cards;
  - Sign-in and Groups on a user;
  - Notes.
  
  The parts inside a section (Answers, Evidence, Notes, History) use the smaller `SubHeader`.
- **The evidence date shows the time** (21 Nov 2026 18:37).
- **Garbled characters fixed:**
  - `Â·` instead of ·, and `â‰¤` / `â‰¥` instead of ≤ / ≥, in the playbook outline;
  - `â””` instead of the └ tree line on the organisation page.

## 6.11.13.001 (13 November 2026)

**Playbook engine v2: the switch-over.** One playbook structure for checklists (ISO 27001, Cyber Essentials), the risk register and CFGC's data collection, shared by Athena-CE and CFGC. The design and decisions are in `docs/playbook-engine-v2.md`.

- **Shared and built from CodeStore** (`sql/shared`, `install-shared.ps1 -Schema ACE|CFG`):
  - The table definitions are CodeStore templates (`{[SchemaName]}`, `{@KeyColumns}`, `{@AuditColumns}`).
  - `CodeStore_InstallTable` creates each table, its `Transactions_` archive and its MasterTrigger, and adds any columns a template gains.
  - **Every record has Notes and a Notes history.**
- **Library → collection → workbook:**
  - The library (the store) is owned by AthenaCE and shows each playbook's publisher. A download records where it came from.
  - In your collection you **copy** a playbook (e.g. a shorter one for quick checks) and choose its questions. Each section or question can be **included or excluded, with the reason**.
  - A playbook is **locked once it is in use**. To change it you make a **new version**, then release it and **sync** the workbooks; the sync shows a preview first.
  - Upgrading to a newer library version keeps your changes.
  - You can publish your own playbooks to the library, but not ones that came from it.
- **Workbooks:**
  - Document and Grid views.
  - Answers of every type: choice, multi-choice, number against target, text, date, and **risk (likelihood × impact before and after controls)**.
  - Comments, reviewer accept or send back, and questions of the workbook's own.
  - Questions excluded from the playbook are Not applicable and **seen by Org Admins only**.
  - Notes on every question, reviews over time, and evidence.
- **Risk register = one playbook, one live workbook per organisation.**
  - It has 12 standard areas of risk. You can add your own, in the playbook or in the workbook.
  - The workbook's **Risks** tab has the register, a heat map and the review log.
  - The separate Risk register page and its one-workbook-per-risk data are removed.
- **Reports:**
  - The Operational and Executive summary reports, My tasks and the organisation roll-up now read the new engine, with the same layout.
  - Configurable reporting follows in a later release.
- **Data:**
  - ISO 27001, Cyber Essentials and the Risk Register are in the library (`sql/46`).
  - ACE-DemoClient, TF-DemoClient and The Firm Ltd have them in their collections, with their workbooks and answers as before, and a live risk register each.
  - The version 1 playbook data is cleared (`sql/47`); its empty tables are removed once CFGC has switched over too.
- **Brand:**
  - The new ACE logo (an ace card with the Athena shield) sits at the foot of the side bar.
  - The tagline is "Where Checklists Become Workflows".
  - The menu now reads Library and Collection.

## 6.11.11.002 (11 November 2026)

**Risk register** (`sql/45_ACE_risk_register.sql`), built as a playbook: each risk is a workbook of the new **Risk Register** playbook (free in the library store, published by AthenaCE), so assigning, answering, notes and history work as for any workbook. It follows ISO/IEC 27001 6.1.2, 6.1.3 and 8.2.

- **The playbook:** 15 questions in five steps.
  1. **Identify the risk:** what kind, what is affected, C/I/A, owner.
  2. **Assess before controls:** likelihood and impact, 1 to 5.
  3. **Treat the risk:** existing controls, treatment decision (reduce, accept, avoid, transfer), and how far the actions have got.
  4. **Residual risk:** likelihood and impact now, and the owner's acceptance.
  5. **Monitor:** status, trend, incidents and near misses.
- **Scoring:** score = likelihood × impact. 1–4 is Low, 5–9 Medium, 10–16 High and 20–25 Critical.
- **Mapping to the workbook:** the workbook name is the risk's title, its start date is when the risk was identified, its due date is the next review, and its notes are the review journal.
- **Risk register page** (`/risks`, in the menu):
  - **Stat tiles:** open risks, high or critical now, reviews overdue, and actions not finished.
  - **Register:** an Excel-style grid with the ratings before and after treatment, the owner, treatment, status, trend and next review (overdue in red). You can search it, filter it, include closed risks and download it for Excel. Selecting a risk opens its workbook.
  - **Heat map:** 5 × 5, before controls or now. Selecting a square lists its risks.
  - **Review log.**
- **Log a risk:** anyone who can edit can log one, not only Org Admins. The first time, the Risk Register playbook is added to the organisation's collections. After logging, the risk's workbook opens so it can be described and scored.
- **Record a review:** this takes a snapshot of the scores, status and trend for the review log, sets the next review (1, 3, 6 or 12 months are suggested, by rating), and adds the note to the risk's journal.
- **Database:** `ACE.Risk_Manage` (`LOG`, `REVIEWED`), `ACE.Risk_Reviews`, `Risk_Register_View` / `Portal_Risk_Register` and `Risk_Reviews_View` / `Portal_Risk_Reviews`. `Session_Check` 1.2 lets `Risk_Manage LOG` use the store's copy steps for the session's own organisation, once it has checked the user can edit.
- **Demo:** six risks for ACE-DemoClient, with earlier reviews. One of them (R-002, ransomware) is overdue for review.

## 6.11.11.001 (11 November 2026)

**Grid view of a playbook in the store.** On a playbook's **Questions** tab, a **Document / Grid** toggle (`?view=grid`). Grid shows the playbook as spreadsheet-style tabs:

- **Questions**: step, reference, title, question, kind of answer, number of answers, group, category, RACI owners, full wording and guidance.
- **Answers**: every answer option with its score, whether it needs a comment, and its answer set.
- **Rules**: kind of answer, unit, direction, pass/warn/min/max values, evidence, impact and risk.

Columns sort, filter and resize; the step and search filters apply to every tab; **Download for Excel** saves the open tab as a CSV. New views `Library_Rules_View` / `Portal_Library_Rules` (`sql/44_ACE_library_rules_view.sql`). The same grid as CFGC 6.11.11.005.

## 6.11.9.003 (9 November 2026)

**Fix: the background task queue was not running.** The always-on portal runs with the Development settings (for its user secrets), and those switch the task worker off, so the daily session and task purges had not run since 1 November. `portal/tools/start-portal.ps1` now turns the worker on for the always-on copy (`Worker__Enabled=true`); development previews still leave it off.

## 6.11.9.002 (9 November 2026)

**Fix: adding an organisation failed.** The defaults on the organisation sign-in policy (password expiry 90 days, two-factor every 30 days, two-factor at every sign-in off) had gone from the live database, so **Add customer**, **Add organisation below** and new premium-client directory entries failed with "Cannot insert the value NULL into column 'oPasswordExpiryDays'". `sql/43_ACE_organisation_policy_defaults.sql` puts them back.

## 6.11.9.001 (9 November 2026)

**Company codes start with the product prefix.** Every Rtisan product's codes now begin with its own three letters (`ACE` Athena-CE, `CFG` CFGC, `QWK` QwikWins, `LOC` Locus), so a code can never belong to two products and the coming hub can send people to the right product from the code alone (`sql/42_ACE_login_code_prefix.sql`).

| Organisation | Was | Now |
|---|---|---|
| AthenaCE | ATHE | ACEAdmin |
| ACE-DemoClient | ACED | ACEDemo |
| The Firm Ltd | THEF | ACEFirm |
| TF-DemoClient | TFDE | ACETFDE |
| System | SYST | ACESys |

- Codes ignore case: `ACEDemo` and `ACEDEMO` are the same.
- **The old codes still work**, at sign-in and in old links such as `/org/TFDE`, which now open the organisation at its new address. Each organisation's previous code is kept in `oLoginCodeOld`; clearing it retires the old code.
- New organisations get `ACE` + the start of their name (e.g. `ACENOVA`). A code typed in by hand must start with `ACE` and can't reuse another organisation's current or previous code; the database refuses a code without the prefix.
- Premium schemas: `-PremiumOrgCode` now takes the full code, e.g. `ACERVER`.

## 6.11.5.002 (5 November 2026)

**Fix: the always-on portal did not start after a restart.** The Claude desktop app is a packaged Windows app, so the copy published from it to `%LOCALAPPDATA%\AthenaCE\Portal` (and the user secrets) went into the app's private storage, which the sign-in shortcut cannot see. The run folder is now `%USERPROFILE%\AthenaCE\Portal`, and `start-portal.ps1` writes each attempt (and any failure, or missing user secrets) to `logs\start-portal.log`.

## 6.11.5.001 (5 November 2026)

**Fix: leaving a record page with tabs.** Leaving a workbook, collection, playbook (Store) or organisation page could raise an error ("Index was outside the bounds of the array") as the page closed, and could pull the browser back to the page being left. Tab changes are now ignored once the browser has moved to another page. Clicking tabs still updates the address as before.

**CFGC database login.** `sql/admin/fix_AppLogin_CFG.sql` brings `AppLogin_CFG` in line with `create_AppLogin_CFG.sql`: default database Rtisan_Live, default schema CFG, and each product login denied the other product's schema.

## 6.11.2.002 (2 November 2026)

**Admin screens.** Org Admins can now look after their own people and organisation from the portal. Everything is checked by the database (`ACE.Security_Permissions`), so the buttons only work where the signed-in person is allowed.

- **People** (an organisation's page › **Add person**, or select anyone on the Users or Logins tab):
  - **Add a person**: name, email, job title and role, and optionally a sign-in straight away with a temporary password they must change at their first sign-in.
  - **Edit** their details and role. The Portal Admin role is offered only to Portal Admins.
  - **Sign-in panel**: give someone a sign-in, **reset their password** (typed twice, with "must change at next sign-in"), **unlock** after too many failed attempts, and turn on a **two-factor check at every sign-in** for that person.
  - **Groups and RACI roles**: add them to a group as Responsible, Accountable, Consulted or Informed; remove them with the chip's ×.
  - **Deactivate / reactivate**: they can no longer sign in, and their answers and history are kept.
- **Organisation settings** (an organisation's page › **Organisation settings**):
  - Name, address, contact email, website and notes.
  - **Logo**: upload a PNG, JPG or WebP (up to 1 MB); it appears at the top of every screen for people working in that organisation. **Remove** goes back to the Athena-CE logo. Logos are kept in `App_Data/logos` and served from `/org-logo/…`. SVG is not accepted because it can carry script.
  - **Sign-in policy**: password expiry days, how often the two-factor code is asked for, or every sign-in. Organisations below keep their own policy.
- **Add organisation below** (an organisation's page): an Org Admin adds a Customer that reports into their organisation, with its own company code and the standard groups, then opens it.
- **Add customer** (Admin › Organisations, Portal Admins only): a new customer at the top of its own tree.
- **Notes with a history on every record**: organisations, people, groups, collections, workbooks and library listings.
  - Each record has a **Notes** box and a **History** below it.
  - When a new or changed note is saved, it is copied to the top of the history under a line saying who added it and when, followed by a separator line. An unchanged note adds nothing.
  - On the person record and Organisation settings, the note is saved with the record's own **Save**. Collections, workbooks and library listings have a **Notes** tab with a **Save note** button.
  - Who can write notes: Org Admins on organisations, people, groups and library listings; anyone who can work in the organisation on its collections and workbooks.
  - Groups have the notes in the database; they will appear on screen when groups get their own record page.
  - Database script 41 (`41_ACE_record_notes.sql`): the `Notes` / `Notes_History` columns (Organisations keeps `oNotes` and gains `oNotes_History`), `ACE.Notes_Save` and `ACE.Portal_Record_Notes`.
- **Database script 40** (`40_ACE_organisation_admin.sql`, now in the rebuild):
  - `ACE.Organisations_Edit` with ADDCHILD and UPDATE (Org Admin).
  - `ACE.Portal_Organisation_Settings`.


## 6.11.2.001 (2 November 2026)

**Organisations reconfigured** (data and build scripts; no screen changes)
- **AthenaCE** holds the super admins (Portal Admins) only: Rab Bassi (`rbassi`) and **Sunil Samra (`ssamra`, new)**.
- **ACE-DemoClient** (formerly ACEDemo, company code ACED): Rtisan's demo client for prospects. Its earlier demo team and empty workbook were removed, and it is now an exact copy of the TF-DemoClient demo (people, groups, collections, workbooks, answers and evidence), made by the new `ACE.Demo_CopyOrganisation` (database script 38, `clients/13`).
- **TF-DemoClient** (formerly OurClient, company code now **TFDE**): The Firm Ltd's demo client.
- **Organisations form trees** (database script 39). Each organisation can report into one parent, to any depth: a company, its clients, their divisions, and divisions of divisions. Today:
  - AthenaCE (Admin) › ACE-DemoClient
  - The Firm Ltd (Customer, no longer a Partner) › TF-DemoClient

  The organisation at the top of a tree is the **account** (an AthenaCE client); everything below it is that client's client or a division. Safeguards stop an organisation reporting into itself or into one of its own divisions.
- **Access follows the tree.** An Org Admin can see and work in every organisation below their own, e.g. Gavin in TF-DemoClient. Other people see only their own organisation.
- **Screens:**
  - **Admin › Organisations** shows the trees indented, with what each reports into, its account and your access.
  - An organisation's page has a new **Reports in** tab: the organisations below it, plus a roll-up of every workbook in it and below (answered, achieved, high risks), each linking to its executive summary.
  - The header now refreshes when you switch organisation.
- **Demo people named after their roles**, in both demo clients: Tony Org-Admin (`torgadmin`), Rishi IT-Manager (`ritmanager`), Grace Ops-Director (`gopsdirector`), Amara Office-Manager (`aofficemanager`), Kwame Finance-Manager (`kfinancemanager`), Mei Compliance-Officer (`mcomplianceofficer`) and Liam IT-Support (`litsupport`). Their answers, group roles and evidence moved with them.

## 6.11.1.003 (1 November 2026)

- **Sidebar order:** Dashboard, My tasks, Workbooks, Reports (Operational, Executive summary), **My configurations** (Collections, My organisation, Library store), **Admin** (Organisations, and Task queue for Portal Admins). My organisation and Admin appear for administrators only.
- **Version:** now shown at the foot of the sidebar, on the same line as the signed-in details. When a record is open full screen and the sidebar is hidden, it shows in the footer instead.
- **Footer always visible:** the signed-in details are pinned to the bottom of the window on every screen, not only at the end of long pages. Hovering over the active user at the top right also shows who is signed in.
- **Answer options:** a space before each option's score, e.g. "In place and working (100)".
- **Starts with Windows:** `portal/tools/publish-local.ps1` publishes the released version to `%LOCALAPPDATA%\AthenaCE\Portal`, and a Startup-folder shortcut runs it at sign-in on http://localhost:5222.

## 6.11.1.002 (1 November 2026)

**Feedback on 6.11.1.001**
- **Brand:** the tagline is stacked under the name: Athena-CE / Compliance / Clarity / Confidence, in the header and on the sign-in pages.
- **Header:** "Viewing as" is gone. The active name is red during a persona (with a thin red line under the header) and blue otherwise.
- **Footer:** "Signed in:" is gone; it shows just the name, organisation and role.
- **Collections wording:** the page now says "Your organisation's collection of playbooks. Select one to create a workbook."
- **Collection names:** a collection is named after the organisation and its own description, with the standard shown separately, e.g. *OurClient (charity therapy services)* above *ISO/IEC 27001:2022 Information Security v1.0*. This applies to the collection and workbook lists, dashboard cards and headings. The demo collection's title is now just "charity therapy services" (database script 35 and `clients/11`).

**New: demo of the key features**
- **Cyber Essentials Readiness Check** playbook in the library (free): 22 plain-English questions in 7 areas, owned by Executive, Finance, IT, Security, Security Operations and HR. It is an unofficial readiness check written around the Cyber Essentials themes. Database script 37.
- **New answer types** (database script 36):
  - drop-downs: Yes / Partly / No, the implementation scale, and answers written for a single question
  - **numbers checked against a target**, e.g. "after how many days are unused accounts disabled?" (target 45 or fewer), shown as Meets / Close to / Outside the target
  - **document uploads** with **key questions attached**, e.g. upload your password policy, then "how often do you require password changes?", "after how many days are unused accounts disabled?" and "what is the minimum password length?"

  Uploads are filed as evidence. They are stored outside the website folder for now, and move to Azure Blob Storage later.
- **Reports** in the sidebar:
  - **Operational**: headline figures, then progress by group (Executive, Finance, IT …). A tab per group lists its questions, failures first in red, missing answers in amber, each gap with its risk in plain words, and a "failures and missing answers only" switch.
  - **Executive summary**: % achieved with a red / amber / green rating and a plain-English headline, and a **spider chart** of % achieved per area. Risks are grouped High / Medium / Low, in plain words with their cause, plus an area-by-area table with a one-line verdict each. It can be printed.
- **Demo data:** OurClient's "Cyber Essentials Readiness 2026" workbook, 17 of 22 answered with a realistic mix of results (`clients/12`).
- **Create workbook** from a collection, full screen. Set the name, start and due dates, sections to include, and controls to exclude with the reason. Excluded controls stay in the workbook answered "Not applicable", so the Statement of Applicability stays complete. Workbooks from charged playbooks wait for card payments, which come in a later release.

- **Show / hide password:** an eye button in every password box (sign-in and password change) shows what you are typing.

**Fixed**
- The name menu (End persona, Change password, Sign out) did not open. MudBlazor 9 needs custom menu buttons to open the menu themselves.

**Security**
- The password secret word is no longer stored in database script 32. `rebuild.ps1` passes it from the `ACE_PASSWORD_PEPPER` environment variable, and without it the existing hash function is left unchanged.

## 6.11.1.001 (1 November 2026): first release

**Sign-in**
- Company code, user ID and password. The company code routes to the right schema, standard or premium.
- Two-factor code by email. On a test system the code is shown on screen.
- The forced password change runs as part of sign-in, and you can change your password yourself from the name menu.
- Sign out. The session is held in an HttpOnly cookie, and only a hash of it is stored in the database.

**Layout**
- The organisation's logo, or the Athena-CE logo if it has none. The active user, organisation and role sit top right with the brand ("Athena-CE · Compliance. Clarity. Confidence.").
- The footer shows who is signed in and the version.
- The sidebar changes with the active role. Every record and tab has its own address, with breadcrumbs.

**Screens**
- **Dashboard:** open tasks, workbooks in progress and overdue, workbook progress cards, and notices of new playbook versions.
- **My tasks:** questions assigned to you through your groups, with to-answer and all filters and search.
- **Organisation:** header with tabs for Users, Logins, Groups, Collections, Workbooks, Evidence and Partner access, each with a count. Opening another organisation switches your session to it, and the switch is checked and logged.
- **User record:** full screen, with view and edit modes. View has Back and Edit; edit has Save and Cancel, and Cancel asks before discarding changes.
- **Workbook:**
  - The questions open in a split view. Answer from the playbook's answer options, add a comment and evidence, then Save, Cancel, Clear or Next. A comment is required where the answer needs one.
  - Further tabs: Sections and score, Statement of Applicability, and Evidence.
- **Collection:** questions in a split view, showing answer options, scores, categories, RACI and why each question is included. A Workbooks tab, and retired / new-version notices.
- **Library store:** published playbooks with ratings and prices. Each listing has About, Questions and Reviews tabs. Questions of a priced playbook stay hidden until it's bought. Free playbooks can be added to your collections; card payments come next.
- **Organisations:** for admins and partners, the organisations you can work in.
- **Administration:** the task queue (Portal Admin).
- **Persona:** "View as this user" (Org Admin or Portal Admin) is view-only. Use "Show all" for your own view of a screen, and end the persona from the name menu.

**Background**
- The task worker runs `TaskQ_RunAll` every minute (switched on in production).

**Not in this release (next)**
- Card payments (Stripe Checkout and the payment webhook).
- Sending email (Azure Communication Services) for 2FA codes and notifications.
- Adding users and logins, editing groups and RACI, uploading evidence files, tailoring and starting workbooks (EXECUTE), publishing to the store, and uploading logos.
