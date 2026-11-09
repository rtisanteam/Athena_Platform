# Athena-CE: product and technical documentation

**Compliance. Clarity. Confidence.**

| | |
|---|---|
| Product | Athena-CE (AthenaCE, "Athena Compliance Engine") |
| Owner | Rtisan Ltd |
| Document version | 1.0 · 3 November 2026 |
| Describes release | **6.11.2.002** (git tag `v6.11.2.002`) |
| Audience | Rtisan management and staff, partners, technical reviewers, and teams building sister products on the same platform (e.g. CFGC) |
| Status of contents | Facts describe what is **built** unless marked *planned* |

## Contents

**Part A: the product**
1. Executive summary
2. Product overview: purpose, problem, users
3. Key concepts
4. Features
5. How it is used: the main processes
6. Commercial model

**Part B: the platform**

7. Architecture overview
8. Technology stack
9. Environments and infrastructure
10. Configuration
11. Data structure
12. Security
13. Background processing

**Part C: building and operating**

14. Repository and code structure
15. Development standards
16. Build, release and deployment
17. Operations and support procedures
18. Release history
19. Roadmap and open items
20. Glossary

**Appendices**
- Appendix A: Common modules and the charting engine (Rtisan.Reporting)
- Appendix B: Building a sister product (CFGC) on the same platform
- Appendix C: Database script catalogue
- Appendix D: Brief for a new build conversation

---

# Part A: The product

## 1. Executive summary

**Athena-CE helps organisations reach, prove and keep compliance with security and governance standards**, starting with **ISO/IEC 27001:2022** and a **Cyber Essentials readiness check**. It does three things:

1. **Turns a standard into a workbook of plain-English questions.** The standard is held as a *playbook*. Each organisation tailors its own copy, so it answers only what applies to it, and anything excluded is recorded with the reason.
2. **Gets the right people to answer.** Questions go to teams (Finance, IT, HR …) with RACI roles. Answers can be choices, numbers checked against a target, or uploaded documents with key questions. Evidence such as a directory export is analysed for risk in the background.
3. **Shows where the organisation stands.**
   - Operational reports show progress and gaps by team.
   - The executive summary gives % achieved, a red/amber/green rating and risks in plain words.
   - The **Statement of Applicability** that ISO 27001 auditors ask for is produced automatically.

**Who it is for:**
- organisations preparing for certification or a customer's security questionnaire;
- **partners** (consultancies such as The Firm Ltd) who run compliance for many clients;
- Rtisan, which publishes playbooks and sells them through a built-in **library store**.

**How it is built.** It is a cloud-ready, multi-tenant web application.
- **Database:** SQL Server holds the data, the business rules, the security checks, the settings, a full audit trail and a background job queue.
- **Portal:** a **Blazor (.NET 10) + MudBlazor** web portal provides the screens. It can read only data the signed-in user is entitled to, and can change data only through checked procedures.
- **Rules held as data:** permissions, choice lists and settings are table rows, so behaviour changes without redeployment.
- **Secrets:** never in code. Every database script rebuilds the system from scratch in one command.

**Where it stands (3 November 2026).**
- Six releases in two days, **6.11.1.001 → 6.11.2.002**.
- Running locally (SQL Server 2025 Express, always-on portal at `http://localhost:5222`) with two demo clients.
- In place: sign-in with two-factor authentication, organisation trees for partners and their clients, playbooks and workbooks, answer types, evidence, reports, the store (free items), administration screens, and notes with a history on every record.
- **Next:** email delivery, card payments (Stripe), cloud document storage, Azure deployment and a shared charting engine (Appendix A).

---

## 2. Product overview

### 2.1 Purpose

Compliance work is usually run from spreadsheets and email: the standard is long and written for auditors, nobody knows who owns which control, evidence is scattered, and management cannot see progress or risk until the audit. Athena-CE replaces this with one structured, auditable place where:

- the standard is broken into **questions in plain English**, each with an owner and the answer options that count;
- every answer, change and piece of evidence is **recorded with who and when**;
- progress, gaps and risks are **visible at any moment**, for the team and for the board;
- partners can **run the same process for many clients** with one sign-in.

### 2.2 Who uses it

| User | What they do |
|---|---|
| **Portal Admin** (Rtisan / AthenaCE staff only) | Run the service: create customer accounts, publish library playbooks, manage settings and the task queue, support any organisation |
| **Org Admin** (customer or partner) | Set up their organisation and the organisations below it, add people and sign-ins, organise teams and RACI, create collections and workbooks, see everything below their organisation |
| **User** | Answer the questions assigned to their teams, upload evidence, add notes, view reports |
| **Partner staff** | Work inside a client organisation through an explicit **partner access** grant (Full or Read-only) |
| **Executives** | Read the executive summary and Statement of Applicability (they are usually Users or Org Admins) |

### 2.3 Organisations in the system today

| Organisation | Type | Reports into | Company code | Purpose |
|---|---|---|---|---|
| AthenaCE | Admin | (top) | ACEAdmin | The operator. Holds only the super admins (Rab Bassi, Sunil Samra) and publishes the library. |
| ACE-DemoClient | Customer | AthenaCE | ACEDemo | Rtisan's demonstration client for prospects |
| The Firm Ltd | Customer | (top) | ACEFirm | A customer that runs compliance for its own clients |
| TF-DemoClient | Customer | The Firm Ltd | ACETFDE | The Firm Ltd's demo client ("a customer of the customer") |

Each demo client has seven people named after their roles (e.g. Tony Org-Admin `torgadmin`, Rishi IT-Manager `ritmanager`) and three workbooks with realistic answers.

---

## 3. Key concepts

| Concept | Meaning |
|---|---|
| **Organisation** | A tenant. It has a **type** (Admin = the operator; Customer) and may **report into** a parent, to any depth. The organisation at the top of a tree is the **account**. Every organisation has a **company code** used at sign-in. It starts with the product prefix (`ACE` for Athena-CE, `CFG` for CFGC), e.g. `ACEFirm`; codes ignore case, and an organisation's previous code still works at sign-in. |
| **Playbook (library)** | A published standard or checklist: sections, categories, questions (each with a plain-English version), answer options with scores, default owning team, answer type and risk statement. Example: ISO/IEC 27001:2022 v1.0; Cyber Essentials Readiness Check v1.0. |
| **Collection** | An organisation's own copy of a playbook. It holds its description (e.g. "charity therapy services"), why each control is included, and its question owners. It is named "Organisation (description)" with the standard shown separately. |
| **Workbook** | One assessment run created from a collection, with a name, start date and due date. It may be tailored by section, category or question reference; excluded questions stay in, answered **Not applicable** with the reason. |
| **Answer** | One per workbook question. Its **answer type** is one of:<br>• **Choice**: a list such as Conformity, Implementation, Yes/No;<br>• **Number**: checked against a target (Meets / Close to / Outside);<br>• **Document**: an upload with key questions attached.<br>Each answer maps to a score (0–100). |
| **Group and RACI** | Teams within an organisation (12 standard groups, e.g. Executive, Finance, IT, HR, Security, Security Operations). People belong to groups as Responsible, Accountable, Consulted or Informed, and questions are assigned to groups. |
| **Evidence** | A document or data report proving a control. Data reports (e.g. an Active Directory password-age export) are processed in the background into **findings** with a 0–10 risk score. |
| **Statement of Applicability (SoA)** | The ISO 27001 list of Annex A controls, each marked included or excluded with justification and implementation status. It is built automatically. |
| **Session and persona** | A signed-in session works in one organisation at a time. Admins can **view as** one of their users, read-only. |
| **Notes and history** | Every record has a Notes box. Each new or changed note is copied to the top of its **history** with who and when. |

---

## 4. Features

### 4.1 Sign-in and accounts
- Sign-in with **company code + user ID + password**, e.g. `ACETFDE / torgadmin`. The company code also decides where the organisation's data lives (section 11.1).
- **Two-factor authentication** by emailed code. How often is set per organisation, or it can be forced at every sign-in, per person or per organisation. *Email delivery is planned; on development systems the code is shown on screen.*
- Password expiry, temporary passwords that must be changed, lockout after failed attempts, self-service password change, and a show/hide eye on password fields.
- Sessions time out after 30 minutes idle or 12 hours in total. Every sign-in event is logged.

### 4.2 Workspace and navigation
- **Header:** the organisation's logo, the brand and tagline, and the active user, organisation and role. **Footer:** who is actually signed in, plus the version.
- **Sidebar** (only what the role allows):
  - Dashboard, My tasks, Workbooks;
  - Reports: Operational, Executive summary;
  - My configurations: Collections, My organisation, Library store;
  - Admin: Organisations, Task queue.
- Every record and tab has its own web address. Records open full screen in view mode, with Edit → Save/Cancel.
- **Dashboard:** open tasks, workbooks in progress and overdue, progress cards, and notices of new playbook versions.
- **My tasks:** questions assigned to you through your groups, ordered by RACI role, with filters and search.

### 4.3 Playbooks, collections and workbooks
- **Library:** ISO/IEC 27001:2022 and the Cyber Essentials Readiness Check (22 questions in 7 areas, every answer type).
- **Collections:** questions, answer options, scores, categories, RACI and the justification for each control. A collection is retired when a new version is taken.
- **Create workbook:** name, dates, the sections to include and the controls to exclude, with reasons.
- **Answering:**
  - the split view: question list on one side, answer panel on the other;
  - choice, number or document answers;
  - a comment where required; Save, Cancel, Clear and Next.
- **Workbook tabs:** Questions, Sections and score, Statement of Applicability, Evidence, Notes.

### 4.4 Evidence
- Documents are uploaded against questions and filed as evidence. A document answer carries its own key questions.
- **Data reports:** e.g. a directory user export is processed into findings. Accounts are compliant, or at risk by account type (User 6, Service 8, Admin 10), with an overall risk score.
- *Planned:* AI pre-filling of answers from uploaded policies, as another background task.

### 4.5 Reports
- **Operational:**
  - headline figures and progress by group;
  - a tab per group with failures first, missing answers highlighted, each gap with its risk in plain words;
  - a "failures and missing answers only" switch.
- **Executive summary:**
  - % achieved with a red/amber/green rating and a plain-English headline;
  - a **spider chart** of % achieved per area;
  - risks grouped High/Medium/Low with their cause, and a verdict per area;
  - printable.
- **Statement of Applicability** per workbook.
- **Roll-up:** an organisation's "Reports in" tab lists every workbook in it and below, with answered %, achieved % and high risks.

### 4.6 Library store
- Organisations can **publish** a playbook from their collection (process only, never their answers) with a listing, a download price and a per-use price. Publishing again under the same name creates a new version, and holders are notified.
- **Buy:** free playbooks are copied at once. Priced playbooks use card payment (*Stripe: database side built, payment screens planned*). Upgrades to a newer version use the upgrade price.
- **Per-use charging:** each workbook started from a priced playbook is one use at the execution price.
- Tracking of downloads, uses, revenue, ratings, reviews and referrals. Copy rules stop anyone getting round payment.

### 4.7 Organisation and people administration (6.11.2.002)
- **People:**
  - add (optionally with a sign-in and temporary password), edit, deactivate or reactivate;
  - group memberships and RACI roles.
- **Sign-ins:** create, reset the password, unlock, force two-factor at every sign-in.
- **Organisation settings:** name, address, contact details, **logo upload** (PNG, JPG or WebP, up to 1 MB), and the sign-in policy (password expiry, two-factor frequency).
- **Organisation trees:**
  - Org Admins add organisations below their own;
  - Portal Admins add new top-level customers;
  - the Organisations page shows the trees indented.
- **Partner access:** explicit Full or Read-only grants for a partner's staff in a client organisation.
- **Persona:** "View as this user", read-only, with a "Show all" switch; the active name is shown in red.
- **Notes and history** on organisations, people, groups, collections, workbooks and library listings.

---

## 5. How it is used: the main processes

### 5.1 Onboarding a customer (Portal Admin)
1. **Admin › Organisations › Add customer**: name and contact details. The system gives it a company code and the 12 standard groups.
2. Open the new organisation and choose **Add person** to create its first person with the **Org Admin** role, giving them a sign-in with a temporary password.
3. Send them the company code, user ID and temporary password privately. At first sign-in they pass two-factor and choose their own password.
4. *Optional:* **Organisation settings**: logo and sign-in policy.
5. *Premium clients* who need fully separate data get their own schema (section 11.1; a technical task).

### 5.2 A partner onboarding its own client (Org Admin of the partner)
1. On the partner's organisation page, choose **Add organisation below**. The client reports into the partner, and the partner's Org Admins can manage it.
2. Add the client's people and sign-ins, as in 5.1.
3. Optionally grant named partner staff **Full** or **Read-only** partner access.

### 5.3 Running an assessment (Org Admin, then users)
1. **Library store:** take a playbook into the organisation's **collections** (free, or paid when card payments arrive).
2. In the collection, record why each control applies (justification), and check the owning group per question.
3. **Groups:** place people in groups with RACI roles.
4. **Create workbook:** name, dates, sections, and exclusions with reasons.
5. Users see their questions in **My tasks** and answer them, with comments, numbers, documents and evidence.
6. Data-report evidence is processed in the background into findings and risk.
7. Track it in the **Operational** report. Present the **Executive summary** and the **Statement of Applicability**.
8. Next period: create a new workbook from the same collection. Earlier workbooks remain as history.

### 5.4 Publishing a playbook (publisher's Org Admin; Rtisan for the AthenaCE library)
1. Build and refine the questions in a collection.
2. Publish it with a listing, summary and prices. A new version notifies existing holders.
3. Watch downloads, uses, revenue and reviews in the store.

### 5.5 Everyday administration
Covers adding or deactivating people, resetting passwords, unlocking, changing groups, updating the logo or sign-in policy, and adding notes. Each is a few clicks on the person or organisation record (section 4.7), and every change is audited.

---

## 6. Commercial model

| Revenue line | How it works | Status |
|---|---|---|
| Subscription per customer account | Customers and partners hold accounts (top of a tree) with their organisations below | Commercial terms to be set |
| Playbook downloads | Store purchase at the download price, e.g. £10 | Database built; card payment planned |
| Per-use charges | Each workbook started from a priced playbook, e.g. £50 | Database built; card payment planned |
| Upgrades | Moving to a newer playbook version at the upgrade price | Database built |
| Third-party publishing | Other organisations publish playbooks; sales are tracked per publisher, with referrals | Database built |
| Premium tenancy | A client's data in its own schema (stronger separation, own settings and library) | Built (rebuild option) |

Amounts are held in pounds (GBP). Payments will go through Stripe Checkout, confirmed by a separate payment service (section 12).

---

# Part B: The platform

## 7. Architecture overview

```
        Browser (staff of customers, partners, Rtisan)
                       │  HTTPS, WebSockets (Blazor Server)
                       ▼
 ┌─────────────────────────────────────────────┐
 │  Athena-CE Portal  (ASP.NET Core / Blazor, .NET 10, MudBlazor)
 │   • sign-in pages (server-rendered, set HttpOnly cookie)
 │   • interactive screens (read Portal_* views, call procedures)
 │   • TaskQueueWorker background service
 │   • DocumentStore / LogoStore (files)
 └──────────────┬───────────────────────┬──────┘
   "AthenaCE Portal" connection   "AthenaCE Worker" connection
                │                       │
                ▼                       ▼
 ┌─────────────────────────────────────────────┐
 │  SQL Server  ·  database Rtisan_Live
 │   schema ACE         standard clients + directory of company codes
 │   schema ACE_<CODE>  premium clients (stand-alone copies)
 │   tables · Portal_ views · procedures with security checks
 │   MasterTriggers → Transactions_ audit · Keywords settings
 │   TaskQ background jobs · Sessions · hashed passwords
 └─────────────────────────────────────────────┘
        ▲ planned: Stripe webhook service ("AthenaCE Payments"), Azure Communication Services (email),
          Azure Blob / SharePoint (documents), Azure Key Vault (secrets)
```

**Design principles**
1. **The database is the application.** Business rules and security checks live in procedures. The portal handles presentation and navigation.
2. **One security model, enforced at the data.** The portal cannot read another organisation's data, because the views it reads filter by the session. It cannot change anything without a procedure checking a permission row.
3. **Behaviour as data.** Permissions, choice lists, settings, job schedules and code templates are table rows.
4. **Everything is audited.** Every insert, update and delete is archived automatically.
5. **Rebuildable.** Ordered, idempotent scripts recreate the whole system.
6. **Secrets outside the code.**
7. **Plain English** in screens, messages and documents.

## 8. Technology stack

| Layer | Technology | Version |
|---|---|---|
| Database | Microsoft SQL Server (local: 2025 Express; production: Azure SQL Database) | 17.0 |
| Web framework | ASP.NET Core Blazor Web App, interactive server rendering | .NET 10 (SDK 10.0.401) |
| UI components | MudBlazor | 9.12.0 |
| Data access | Dapper over Microsoft.Data.SqlClient | 2.1.89 / 7.1.1 |
| Charts | Hand-drawn SVG radar today; Blazor-ApexCharts in the planned charting engine | — |
| Scripting and build | PowerShell (`rebuild.ps1`), `sqlcmd` | — |
| Source control | git (local; GitHub remote planned) | — |
| Hosting (planned) | Azure App Service (Linux, UK South), Azure SQL, Key Vault | — |

## 9. Environments and infrastructure

### 9.1 Development and always-on (today)

| Item | Value |
|---|---|
| Machine | Windows 11 build PC |
| Repository | `C:\Users\rabba\Downloads\Claude-working`, branch `main` |
| SQL Server | `localhost\SQLEXPRESS`, database `Rtisan_Live`, login `AppLogin_ACE` (owns schema `ACE`). Local connections use `Encrypt=True;TrustServerCertificate=True`; `sqlcmd` needs `-C`. |
| Always-on portal | Published to `%USERPROFILE%\AthenaCE\Portal`, **http://localhost:5222**. Started at Windows sign-in by the Startup shortcut "Athena-CE Portal" (`portal/tools/start-portal.ps1`). Logs: `%USERPROFILE%\AthenaCE\Portal\logs`. |
| Development portal | `dotnet run` on **http://localhost:5223** for testing a release before it is merged |

### 9.2 Production (planned)

| Component | Plan |
|---|---|
| Database | Azure SQL Database, UK South, same layout. `AppLogin_ACE` created first; an administrator runs `sql/admin/grant_create_schema.sql` once. |
| Web | Linux App Service, UK South, .NET 10, **Always On** (for the worker), **Web sockets** on (for Blazor) |
| Secrets | Azure Key Vault, referenced by App Service settings |
| Deployment | GitHub Actions or zip deploy of `dotnet publish -c Release` |
| Domains | Custom domains and subdomains with managed certificates. Subdomains are branding only. |
| Documents | Azure Blob Storage or SharePoint (Entra app with `Sites.Selected`), replacing local disk behind the same interface |
| Email | Azure Communication Services |
| Payments | Stripe Checkout, plus a webhook service with its own database identity |

### 9.3 Connection identities

The database recognises who is calling by the connection's **Application Name**:

| Application Name | Used by | Treatment |
|---|---|---|
| `AthenaCE Portal` | the portal | Every call is checked against the session; the portal refuses to start without this name |
| `AthenaCE Worker` | the background worker | May run the task queue, which is denied to the portal |
| `AthenaCE Payments` (planned) | Stripe webhook | The only identity that may mark a purchase as paid |
| others (sqlcmd, SSMS) | administrators, build scripts | Trusted: full access |

## 10. Configuration

### 10.1 Application settings

| Setting | Where | Meaning |
|---|---|---|
| `ConnectionStrings:Portal` | user-secrets (local) / Key Vault | Database connection; **must** contain `Application Name=AthenaCE Portal` |
| `ConnectionStrings:Worker` | user-secrets / Key Vault | `Application Name=AthenaCE Worker` |
| `Portal:DirectorySchema` | appsettings.json | `ACE`: where company codes are looked up |
| `Portal:ShowTwoFactorCodeOnScreen` | appsettings.Development.json | Development only, until email is live |
| `Worker:Enabled`, `Worker:IntervalSeconds` | appsettings | Background worker (on, every 60 s; off in Development) |
| `Documents:Root`, `MaxBytes`, `AllowedExtensions` | appsettings | Evidence storage (default `App_Data/uploads`, 10 MB, office/PDF/text/image types) |
| Version | `AthenaCE.Portal.csproj` | `InformationalVersion` (e.g. `6.11.2.002`, shown on screen) and `Version` (e.g. `6.11.2.2`) |

### 10.2 Environment variables (build)

| Variable | Used by | Meaning |
|---|---|---|
| `ACE_SQL_PASSWORD` | `rebuild.ps1` | Password of `AppLogin_ACE`; passed to sqlcmd via `SQLCMDPASSWORD`, never on the command line |
| `ACE_PASSWORD_PEPPER` | `rebuild.ps1` (script 32) | The secret word inside the password-hash function. It must never change once passwords exist. |

### 10.3 Settings held in the database (`ACE.Keywords`)

| Category | Examples |
|---|---|
| `Security` | PortalAppName, SessionIdleMinutes (30), SessionMaxHours (12), PasswordMinLength (10), TaskQRetentionDays (30) |
| `Branding` | Product name, tagline, default logo |
| `Audit` | Archiving on or off |
| Choice lists | RecordState, OrgType, UserRole, RACI, PartnerAccessLevel, EvidenceKind, InclusionBasis, DefaultGroup (the 12 standard groups) |
| Answer sets | ResponseSet_Conformity, _Implementation, _YesNo, _Measured, _Document: each option's text, score and whether a comment is required |
| Risk settings | Risk_PasswordAge: policy days and risk per account type |

Per-organisation settings live on the organisation: password expiry days, two-factor frequency, force two-factor, and logo.

**Permissions** live in `ACE.Security_Permissions` (section 12.5).

## 11. Data structure

### 11.1 Schemas and tenancy

| Schema | Holds |
|---|---|
| `ACE` | All standard clients, separated by organisation. Also the **directory** mapping every company code to its schema. |
| `ACE_<CODE>` (e.g. `ACE_RVER`) | A premium client's complete stand-alone copy: library, people, sign-ins, sessions, task queue, settings. Built with `rebuild.ps1 -Schema ACE_RVER -PremiumOrgName … -PremiumOrgCode RVER`; removed with `sql/admin/remove_premium_schema.sql`. |
| `RPT` (*planned*) | The charting engine (Appendix A) |

At sign-in, `ACE.Directory_Resolve '<company code>'` returns the schema. The session then works only in that schema.

### 11.2 Domain model

```
Organisations (type, reports-into parent, company code, logo, sign-in policy)
 ├── Users ── Logins (sign-in) ── Sessions
 ├── Groups ── Groups_Members (RACI)
 ├── Partner_Access (grants to partner staff)
 │
 Playbooks_Library (+ Questions, Categories, Responses, Workflows, Question_Rules)   ← published playbooks
        │  copy into an organisation (CopyL2C, or buy in the store)
        ▼
 Playbooks_Collection (+ Questions, Categories, Responses, Workflows)                 ← tailored copy, justifications
        │  create workbook (CopyC2W: tailor, exclude as Not applicable)
        ▼
 Workbooks ── Workbooks_Assignments (one answer per question: choice / number / document, comment, who, when)
        ├── Evidence_Requirements · Evidence_Uploads · Evidence_Findings
        └── views: scores, SoA, report items, group progress, category scores, summary
 Library_Purchases · Library_Executions · Library_Feedback · Library_Notifications   ← the store
 TaskQ · TaskQ_Types · TaskQ_Schedules                                               ← background jobs
 Keywords · Security_Permissions · CodeStore · LogEvents · Logins_AuditTrail         ← settings, security, templates, logs
```

The `ACE` schema contains **57 tables, 77 views, 47 procedures, 18 scalar functions, 1 table function and 26 triggers**.

### 11.3 Table conventions

| Column | Purpose |
|---|---|
| `ID bigint IDENTITY` | physical key |
| `<Table>ID nvarchar(20)` | business key used everywhere (e.g. `UsersID`), generated on insert by the MasterTrigger (`GETUniqueID()` + ID) |
| `StatusID` | a RecordState keyword (Active / Inactive) |
| `OrganisationsID` | owning organisation |
| prefixed columns | one prefix per table: `o` Organisations, `u` Users, `g` Groups, `pb`/`pbq` playbooks, `k` Keywords |
| `Notes`, `Notes_History` | on record tables (Organisations: `oNotes`, `oNotes_History`) |
| `Created`, `CreatedBy`, `Modified`, `ModifiedBy` | stamps |

Lookup functions: `GETOrganisationID('GETID', <ID | code | '/Name'>)`, `GETKeywordID('GETID', '/System', <Category>, <Name>)`.

### 11.4 Audit trail
- Every audited table has a **`<Table>_MasterTrigger`**, generated from a template in `ACE.CodeStore`. On every insert, update and delete it copies the row into **`Transactions_<Table>`**: three leading columns (action, date, source) followed by exactly the table's columns.
- **Rule:** a new column is added to the table and its `Transactions_` table in the same order. Scripts check the alignment.
- Archiving can be paused in development (script 12). In production it is on. The transaction tables were cleared before going live.
- Sign-in events go to `Logins_AuditTrail`. Notes keep their own human-readable history (who, when, what).

### 11.5 Views
| Kind | Rule |
|---|---|
| Plain views (`Users_View`, `Workbooks_View` …) | Return all rows; for scripts, admins and other views |
| **Portal views** (`Portal_Users`, `Portal_Workbooks`, `Portal_Record_Notes` …) | Filtered to the signed-in session's organisation; **the only data the portal reads** |

### 11.6 Procedures
All changes go through procedures. Most follow the `<Thing>_Manage @inCmd` pattern, with commands such as ADD, UPDATE and DEACTIVATE. Each procedure:
- checks permission first;
- takes "who did it" from the session;
- refuses with a plain-English message (shown to the user as-is);
- returns the changed row.

## 12. Security

### 12.1 Approach
Security is **enforced in the database**, using settings held in tables:
- no database roles, row-level-security policies or extra database accounts;
- one application login per product;
- every portal call identified, resumed and checked.

The full contract between portal and database is in `sql/PORTAL_SECURITY.md`.

### 12.2 Sign-in and authentication
Sign-in uses **company code + user ID + password**. Each step returns the next stage, and the database enforces the order:
1. **Find the company:** `Directory_Resolve`.
2. **Check the password:** `Session_SignIn`. The database verifies the hash, counts failures and locks out.
3. **Two-factor code:** `Session_Start2FA` / `Session_Verify2FA`. The code is valid for 10 minutes, with 5 tries.
4. **Choose a password:** `Session_SetPassword`, when it is new, temporary or expired.

A failure says only "Sign-in failed".

### 12.3 Passwords and sessions
- **Passwords** are stored only as `S1$<salt>$SHA2-512(secret word + salt + password)`, hashed and checked inside the database. The portal never sees a hash. The secret word is injected at build time from an environment variable. The minimum length is 10.
- **Sessions:**
  - A random 64-character token, kept in an **HttpOnly cookie**. The database stores only its SHA2-256 hash.
  - Idle timeout of 30 minutes, maximum of 12 hours.
  - A session ends if the person is deactivated.

### 12.4 Every request
The portal runs `Session_Resume <token>` on every database call. It loads the user, organisation, role, access level and persona into the connection's session context. Portal views and procedure checks read that context. Nothing the browser sends can change it.

### 12.5 Permissions
Every procedure and command has a row in `ACE.Security_Permissions` with a requirement:

| Requirement | Who |
|---|---|
| Public | anyone (sign-in steps) |
| Any | any signed-in person, within their active organisation |
| Write | as Any, but not with Read-only partner access |
| OrgAdmin | Org Admin, Full partner, or Portal Admin |
| PortalAdmin | Portal Admins only |
| Deny | never from the portal |

- Anything not listed is denied.
- A call that targets another organisation is refused.
- Changing who can do what is an `UPDATE` to this table, not a deployment.

### 12.6 Roles and access
- **Roles:** Portal Admin (AthenaCE super admins only), Org Admin, User.
- **Access to other organisations:**
  - Org Admins have **Full** access to every organisation below their own;
  - partner staff through explicit grants (Full or Read-only, optionally expiring);
  - Portal Admins everywhere.
- Switching organisation is checked and logged.
- **Persona** ("view as") is read-only and logged.

### 12.7 Data protection measures
- Tenancy is enforced at the database: by views and checks for standard clients, by a separate schema for premium clients.
- Full audit of every record change and every sign-in event.
- Uploaded files are stored outside the web root, with extension and size checks. Logos are served only by an exact generated name, and SVG is refused.
- Secrets are never kept in source code, scripts or the repository. Locally they come from .NET user-secrets and environment variables; in production, from Key Vault.
- Encrypted database connections (`Encrypt=True`).
- *Planned:* rotating the database login password; a data retention and backup policy; a client-facing security statement.

## 13. Background processing
- **Task queue** (`ACE.TaskQ`):
  - task types map to procedures;
  - schedules create recurring work;
  - each task has a priority, retries with back-off, and a result or error.
- `TaskQ_RunAll` runs the queue for `ACE` and every premium schema. The portal's **TaskQueueWorker** calls it every 60 seconds on the Worker connection.
- **Current tasks:** session purge, queue purge, and evidence processing (directory password-age analysis).
- *Planned:* nightly compliance snapshots for the charting engine; AI pre-fill of answers from policies; email notices.
- Portal Admins see the queue under **Admin › Task queue**.

---

# Part C: Building and operating

## 14. Repository and code structure

```
Claude-working/
├── sql/                         database: the source of truth
│   ├── 00_ACE_clone_base.sql    clones the base into a premium schema
│   ├── 01 … 41_ACE_*.sql        ordered, idempotent build scripts (Appendix C)
│   ├── 90_ACE_demo_data.sql     demo organisation (ACE-DemoClient)
│   ├── clients/                 client set-up: 00 admins, 10–13 The Firm and the demo clients
│   ├── admin/                   administrator scripts: grant CREATE SCHEMA, remove a premium schema, clear audit
│   ├── rebuild.ps1              builds everything in order
│   ├── PORTAL_SECURITY.md       portal ↔ database contract
│   └── PREMIUM_SCHEMAS.md       premium clients
├── portal/
│   ├── AthenaCE.Portal/
│   │   ├── Components/Layout/   MainLayout, NavMenu, AccountLayout, AceTheme, AppErrorBoundary
│   │   ├── Components/Pages/    screens (Account/ sign-in, records, lists, Reports/, Admin/)
│   │   ├── Components/Shared/   AcePage base, NotesPanel, PasswordField, dialogs, grids, charts
│   │   ├── Data/                AceDb, AceConnections, UserSession, LayoutState, AccountService, Models
│   │   ├── Services/            TaskQueueWorker, DocumentStore, LogoStore
│   │   └── wwwroot/             app.css, js, images
│   ├── tools/                   publish-local.ps1, start-portal.ps1
│   ├── README.md                run, configure, deploy
│   └── CHANGELOG.md             every release, in plain English
├── reporting/DESIGN.md          charting engine design (Appendix A)
└── docs/                        this document
```

**Portal internals**

| Concern | Implementation |
|---|---|
| Rendering | Interactive pages: **InteractiveServer, prerender off**. Sign-in pages: static server rendering, so they can set HttpOnly cookies. |
| Session | `App.razor` reads the cookies (`ace_session`, `ace_schema`) and passes them on. `UserSession` holds the token and the resumed identity (CanEdit, IsOrgAdmin, IsPortalAdmin, persona). |
| Data access | `AceDb`: open connection → `Session_Resume` → query (Dapper). `{S}` in SQL = the session's schema. A database message (error 50000) becomes `AceUserException`; a lost session redirects to sign-in. |
| Page base | `AcePage`: `TryAsync(work, successMessage)` shows database messages as snackbars; `LoadAsync` shows the loading bar. |
| Layout | `LayoutState.Focus` hides the sidebar for full-screen records. `RefreshHeaderAsync` runs after an organisation switch or logo change. |
| Record pattern | Full-screen view → Edit → Save (enabled only when changed) / Cancel (confirms). Related data in tabs with their own addresses. Notes panel with history. |
| Files | `IDocumentStore` (evidence) and `LogoStore` (logos, `GET /org-logo/{name}`) |
| Theme | `AceTheme` (MudBlazor light/dark) and `app.css` (`ace-*` classes, print styles) |

## 15. Development standards
- **The database first:** every rule and check lives in a procedure; every read goes through a `Portal_` view.
- **Procedure template:**
  - purpose and change-log header;
  - the security-check block;
  - "who" taken from the session;
  - plain-English `RAISERROR` messages;
  - return the changed row.
- **Scripts:**
  - one numbered script per feature, with a header explaining it;
  - idempotent (`CREATE OR ALTER`, guarded `ALTER TABLE`, `MERGE` for settings);
  - added to `rebuild.ps1`.
- **Columns:** add to the table **and** its `Transactions_` table in the same order.
- **Choice lists are Keywords.** Never hard-code a list.
- **Plain English** in screens, messages, changelog and documentation.
- **Secrets** never written down.
- **MudBlazor 9 notes:**
  - `MudTabs` uses `TabPanelsClass`;
  - custom `MudMenu` activators call `context.ToggleAsync`;
  - `MudFileUpload` uses `CustomContent` + `OpenFilePickerAsync()` + an empty `SelectedTemplate`;
  - multi-select binds `IReadOnlyCollection<string>`;
  - validate with `MudForm.ValidateAsync()`;
  - use `Immediate="true"` where typing should enable Save.
- **Text encoding:**
  - files are UTF-8; in PowerShell, use `[IO.File]` read/write with UTF-8 rather than `Get-Content`/`Set-Content`;
  - use `sqlcmd -f 65001` for scripts with non-ASCII text.
- **T-SQL pitfalls:** no sub-queries in PRINT; a CTE can't be followed by IF; build dynamic SQL into `@sql` for `sp_executesql`; avoid reserved column names.

## 16. Build, release and deployment

### 16.1 Building the database
```powershell
$env:ACE_SQL_PASSWORD    = '<from the password manager>'
$env:ACE_PASSWORD_PEPPER = '<from the password manager>'
cd sql
.\rebuild.ps1 -IncludeDemo -IncludeClients        # ACE: 01, 03–41, then 02 (library load), 90, clients\*.sql
.\rebuild.ps1 -Schema ACE_RVER -PremiumOrgName 'Resolvers Ltd' -PremiumOrgCode RVER
```
- **Parameters:** `-Server`, `-Database`, `-User`, `-Schema`, `-PlaybookVersion`, `-Regenerate`, `-IncludeDemo`, `-IncludeClients`, `-SkipLoad`.
- It stops at the first error and logs to `sql/logs/`.

### 16.2 Release process
1. **Version:** `year.month.day.release-of-the-day`, e.g. `6.11.2.002`, set in the project file.
2. **Branch:** create `release/<version>` from `main`.
3. **Build:** database script(s), screens, `rebuild.ps1` and `CHANGELOG.md`.
4. **Test:**
   - build, then exercise the release on the development portal (port 5223) with a temporary test session;
   - remove all test data afterwards;
   - periodically rebuild from scratch.
5. **Review:** show the product owner (Rab Bassi) and apply feedback on the same branch.
6. **Merge and tag:** merge to `main` with `--no-ff`, then tag `v<version>`.
7. **Publish:**
   - stop the running portal: the `dotnet.exe` process whose command line contains `AthenaCE\Portal`;
   - run `dotnet publish -c Release -o %USERPROFILE%\AthenaCE\Portal`;
   - start it again from the Startup shortcut.

   In Azure (*planned*), the same step becomes a deployment.

Commit messages are written to a file and committed with `git commit -F`. Author identity: Rab Bassi `rab@rtisan.co.uk`.

### 16.3 Deploying to Azure (planned)
1. Create Azure SQL and the `AppLogin_ACE` login. An administrator runs `grant_create_schema.sql` once.
2. Run `rebuild.ps1` against Azure, with the secrets in environment variables.
3. Create the App Service: .NET 10, Always On and Web sockets enabled.
4. Put the connection strings in Key Vault and reference them from the App Service.
5. Publish and deploy. Add domains and certificates.

## 17. Operations and support procedures

| Task | How |
|---|---|
| Add a customer | Admin › Organisations › Add customer, then Add person (Org Admin) with a sign-in |
| Add a client below a partner | Partner's organisation page › Add organisation below |
| Reset a password | Person record › Reset password (temporary, must change) |
| Unlock a sign-in | Person record › Unlock |
| Force two-factor | Person record (one person) or Organisation settings (everyone) |
| Remove someone's access | Person record › Deactivate. History is kept; Reactivate restores it. |
| Change who can do what | `UPDATE ACE.Security_Permissions` (administrator) |
| Change a choice list or answer score | `ACE.Keywords_Manage 'SETCHOICE'` (administrator) |
| Watch background work | Admin › Task queue |
| Add a premium client | `rebuild.ps1 -Schema ACE_<CODE> …` |
| Remove a premium client | `sql/admin/remove_premium_schema.sql` (permanent; confirmation required) |
| Pause or resume archiving | Script 12 settings (development only) |
| Logs | Portal: `%USERPROFILE%\AthenaCE\Portal\logs`. Rebuilds: `sql/logs/`. Sign-ins: `ACE.Logins_AuditTrail`. Record history: `Transactions_*` tables. |
| Restart the always-on portal | Run the "Athena-CE Portal" Startup shortcut |
| Backups | *To be defined* (Azure SQL automated backups when deployed) |

## 18. Release history

| Release | Date | Contents |
|---|---|---|
| **6.11.1.001** | 1 Nov 2026 | **First portal.**<br>• Sign-in with 2FA and password change.<br>• Header, footer and persona.<br>• Dashboard, My tasks, Workbooks (answering, split view, score, SoA, evidence), Collections, Library store, Organisation record with tabs.<br>• Organisations list, Task queue, background worker. |
| **6.11.1.002** | 1 Nov 2026 | • Stacked tagline; red name in persona.<br>• Collection naming "Organisation (description)".<br>• **Create workbook**.<br>• **Answer types** (number with target, document with key questions).<br>• **Cyber Essentials** playbook.<br>• **Operational** and **Executive summary** reports with spider chart.<br>• Password eye. |
| **6.11.1.003** | 1 Nov 2026 | • Sidebar order.<br>• Version in the sidebar.<br>• Footer always visible; signed-in details on hover.<br>• **Starts automatically with Windows**. |
| **6.11.2.001** | 2 Nov 2026 | • AthenaCE holds only the super admins.<br>• ACE-DemoClient as a copy of the TF demo.<br>• Role-named demo users.<br>• **Organisation trees**: reports-into parent, Org Admins reach everything below, roll-up report. |
| **6.11.2.002** | 2 Nov 2026 | • **Admin screens**: people, sign-ins, groups and RACI.<br>• Organisation settings with logo upload and sign-in policy.<br>• Add organisation below; add customer.<br>• **Notes with history** on every record. |

Detail is in `portal/CHANGELOG.md`. Each release is tagged in git.

## 19. Roadmap and open items

| Item | Notes |
|---|---|
| Charting engine (Rtisan.Reporting) | Designed (Appendix A). Awaiting confirmation of open questions. |
| Email delivery | Azure Communication Services: 2FA codes, invitations, notices |
| Card payments | Stripe Checkout in the store, plus the payment webhook service |
| Cloud document storage | Azure Blob or SharePoint (`Sites.Selected`; Microsoft 365 admin steps needed) |
| Azure deployment, GitHub and CI | Section 16.3 |
| Client security document | A customer-facing statement of how Athena-CE protects data |
| Test database build (`Rtisan_Dev`) | On hold |
| Common components shared with CFGC and QwikWins | Appendix A |
| Later | Database login password rotation; data retention and backups; group record screen; AI pre-fill from policies |

## 20. Glossary

| Term | Meaning |
|---|---|
| Account | The organisation at the top of a tree; an Athena-CE client |
| Company code | Code used at sign-in, starting with the product prefix (ACE, CFG, QWK, LOC); routes to the organisation's product and schema |
| Collection | An organisation's tailored copy of a playbook |
| CopyL2C / CopyC2W | Library → Collection and Collection → Workbook copy operations |
| Keywords | The table holding every choice list and setting |
| MasterTrigger | Generated trigger that assigns business keys and archives every change |
| Persona | Viewing the portal as another user, read-only |
| Playbook | A standard or checklist published in the library |
| Portal view | A database view filtered to the signed-in session's organisation |
| Premium schema | A client's stand-alone copy of the database objects (`ACE_<CODE>`) |
| RACI | Responsible, Accountable, Consulted, Informed |
| SoA | Statement of Applicability (ISO/IEC 27001 clause 6.1.3 d) |
| Task queue | Background jobs run by the worker |
| Workbook | One assessment run of a collection |

---

# Appendices

## Appendix A: Common modules and the charting engine (Rtisan.Reporting)

### A.1 Common modules
Rtisan runs separate product streams (AthenaCE, CFGC, QwikWins), all **Blazor + MudBlazor**. Shared features are built once as **common modules**:

| Principle | Meaning |
|---|---|
| Razor Class Library | A component package added to each app. It runs inside the app, so there is no second application to host. |
| Own schema | The module's tables, views and procedures live in their own schema (e.g. `RPT`), shipped as an idempotent SQL script in the package |
| Host adapter | Each app implements one small interface (connection, tenant, user, permissions): the only app-specific code |
| Database-enforced tenancy | The module sets its own session-context key (e.g. `RPT.TenantID`) from the adapter, and its views filter by it |
| Versioned package | NuGet: a local folder feed now, GitHub Packages later; each product upgrades when ready |
| MudBlazor | Allowed, as all products use it; colours follow the host theme, including dark mode |

Candidates after the charting engine:
- the platform core (sign-in, sessions, permissions, Keywords, audit templates, task queue);
- a UI kit (page base, NotesPanel, PasswordField, record layout);
- the document store.

### A.2 The charting engine
**Status:** designed (`reporting/DESIGN.md`), not yet built.
- MudBlazor everywhere is confirmed.
- Proposed defaults (to confirm): Org Admins design reports and everyone views; reports are shared across the organisation; a nightly snapshot.
- Open question: should parent organisations see roll-ups of the organisations below them?

**What it does:**
- Reads data points from one table and draws **live, interactive charts**: hover values, click a legend item to show or hide a series, zoom, download as PNG/SVG.
- Chart types: column, stacked column (and 100 %), bar, line/multi-line, area, pie, donut and radar, using **Blazor-ApexCharts** (MIT licence).
- A **builder** lets a designer pick the data, the chart type and the series, then name and save the report.
- Apps place a saved report with one line.

**Data (schema `RPT`)**

`RPT.Report_Data` holds one row per data point, unique on (TenantID, ReportName, DataDate, DataTitle).

| Column | Type | Example |
|---|---|---|
| TenantID | nvarchar(20) | the app's organisation ID |
| ReportName | varchar(100) | `Compliance progress` |
| DataDate | date | 2026-11-01 |
| DataTitle | varchar(100) | `Access control` |
| DataValue | decimal(18,4) | 72 |

- `RPT.Report_Definitions` holds saved reports: Title, DataSource, ChartType, DateRange, SeriesShown, Options (JSON), stamps.
- Procedures: `RPT.Report_Data_Write`, `RPT.Report_Save`, `RPT.Report_Delete`.
- Views: `RPT.Portal_Report_Data` and `RPT.Portal_Reports`, filtered by `SESSION_CONTEXT('RPT.TenantID')`.

**How each chart reads the data**

| Chart | Categories | Series (toggle) | Value |
|---|---|---|---|
| Column / Bar / Line / Area | DataDate | each DataTitle | DataValue |
| Stacked column | DataDate | each DataTitle, stacked | DataValue |
| Pie / Donut | DataTitle | one date (latest) | DataValue |
| Radar | DataTitle (spokes) | each DataDate | DataValue |

**Configuring it in a host app**
1. **Reference the package:** `dotnet add package Rtisan.Reporting`.
2. **Create the database objects:** run the package's `RPT_01_reporting.sql`, which is idempotent. The app login must own or have rights on schema `RPT`.
3. **Write the host adapter:**
   ```csharp
   public sealed class AceReportingHost(AceDb db, UserSession session) : IReportingHost
   {
       public Task<DbConnection> OpenConnectionAsync() => db.OpenResumedConnectionAsync(); // runs Session_Resume
       public string? TenantId  => session.Current?.OrganisationsID;
       public string? UserName  => session.Current?.UserID;
       public bool    CanDesign => session.CanEdit && session.IsOrgAdmin;              // never while viewing as a persona
   }
   ```
4. **Register it:** `builder.Services.AddRtisanReporting<AceReportingHost>();`
5. **Use the components:**
   ```razor
   <SavedReport Name="Compliance progress" />
   <ReportBuilder />
   <ChartView Type="ChartType.Radar" Points="points" />   @* draw data passed in directly, nothing saved *@
   ```
6. **Feed it data:** a scheduled database task (in AthenaCE, `ACE.Report_Snapshot_Compliance`, queued nightly via `TaskQ_Schedules`), or `IReportDataWriter.WriteAsync(points)` from the app. Trend charts need history, so start snapshots early.
7. **Optional:** the host adds its own audit trigger and `Transactions_` table for `RPT.Report_Definitions`.

**Planned releases:**
1. Library, schema, `ChartView`/`SavedReport`, the AthenaCE adapter and the nightly snapshot. It replaces the executive report's hand-drawn radar.
2. The builder, a Reports list, and dashboard pinning.
3. Optional: server-side SVG/PNG for PDFs and emails.

## Appendix B: Building a sister product (CFGC) on the same platform

The names below are **proposals** to confirm.

| Area | Athena-CE | CFGC (proposed) |
|---|---|---|
| Schema / premium schemas | `ACE` / `ACE_<CODE>` | `CFG` / `CFG_<CODE>` |
| Database login | `AppLogin_ACE` | `AppLogin_CFG` (owns `CFG`) |
| Database | `Rtisan_Live` | same server and database, separate schema |
| Application Names | `AthenaCE Portal`, `AthenaCE Worker` | `CFGC Portal`, `CFGC Worker` |
| Session context keys | `ACE.*` | `CFG.*` |
| Secrets | `ACE_SQL_PASSWORD`, `ACE_PASSWORD_PEPPER` | `CFG_SQL_PASSWORD`, `CFG_PASSWORD_PEPPER` (a different secret word) |
| Portal | `portal/AthenaCE.Portal` | `portal/CFGC.Portal`, same stack |
| Local ports | 5222 always-on, 5223 dev | 5232 always-on, 5233 dev |
| Releases | `year.month.day.release`, own changelog and tags | same scheme |
| Repository | `Claude-working` | its own, same layout (`sql/`, `portal/`, `docs/`) |

**Build order:**
1. **Foundations.** Schema, unique IDs, the System organisation, Keywords and their functions, CodeStore with the MasterTrigger template, the audit switch, Organisations (type, parent, company code). Port these from Athena-CE scripts 12, 15, 16, 19, 30, 31 and 39.
2. **Security.** Users, Logins, Sessions, Security_Permissions, the Session_* procedures, password hashing with an injected secret word, the directory, branding and persona. Port from scripts 14, 17–19, 25, 26, 29, 32 and 34.
3. **Task queue.** Port script 27.
4. **`rebuild.ps1`** for the `CFG` schema.
5. **Portal skeleton.** Copy the structure: data access with `{S}` and `Session_Resume`, `UserSession`, the page base, `LayoutState`, the sign-in pages, layout and theme, NotesPanel, PasswordField, the record pattern.
6. **CFGC's own domain:** tables, procedures and `Portal_` views, following section 11.
7. **Common modules** (the charting engine first), via the host adapter.
8. **Documentation** from the first release: a security contract, README, CHANGELOG, and a document like this one.

## Appendix C: Database script catalogue

| Script | Purpose |
|---|---|
| 00 | Clone the base structure into a premium schema |
| 01 | Plain-English question column, workflow keys |
| 02 | Load ISO/IEC 27001:2022 into the library (runs after 03–41) |
| 03 | AthenaCE organisation (library publisher) |
| 04–07 | Library → Collection → Workbook copies; tailoring by section, category and reference |
| 08 | Library question key (several versions) |
| 09 | Workbook answers |
| 10 | Compliance scores |
| 11 | Groups, RACI, question assignment |
| 12 | Audit switch and the MasterTrigger template |
| 13 | ISO audit-based default groups |
| 14 | Users and job titles |
| 15 | Partner/parent organisations, roles, organisation set-up |
| 16 | Organisation names up to 80 characters |
| 17 | Sign-in: user IDs, password expiry, email 2FA, lockout |
| 18 | Standard user IDs |
| 19 | Organisation company codes |
| 20 | Collection titles, workbook exclusions, start dates |
| 21 | Exclusions kept as Not applicable |
| 22 | Statement of Applicability |
| 23 | Inclusion justification |
| 24 | Partner access grants |
| 25 | Sessions and settings-driven security |
| 26 | Session purge |
| 27 | Task queue |
| 28 | Evidence and the AD password-age processor |
| 29 | Directory (company code → schema) |
| 30 | Choice fields in Keywords, portal views |
| 31 | GETKeywordID fix; schema owner |
| 32 | Database password hashing; `TaskQ_RunAll` |
| 33 | Library store (publish, buy, per-use, versions, feedback) |
| 34 | Branding, persona, question views |
| 35 | Workbook playbook name |
| 36 | Answer types, risk statements, report views |
| 37 | Cyber Essentials Readiness Check playbook |
| 38 | Demo organisation copy |
| 39 | Organisation hierarchy and roll-up |
| 40 | Organisation administration (add below, edit, settings view) |
| 41 | Record notes and notes history |
| 90 | ACE-DemoClient |
| clients/00–13 | Portal admins, The Firm Ltd, TF-DemoClient, demo data, ACE-DemoClient copy |
| admin/ | Grant CREATE SCHEMA, remove a premium schema, clear transactions and enable audit |

## Appendix D: Brief for a new build conversation

Paste this into the new conversation:

> You are building **CFGC**, a Rtisan product, on the same technical platform and with the same ways of working as **Athena-CE**.
>
> **Read first:**
> - `C:\Users\rabba\Downloads\Claude-working\docs\AthenaCE_Product_and_Technical_Documentation.md`, especially Part B, Part C and Appendices A and B;
> - `sql/PORTAL_SECURITY.md` and `sql/PREMIUM_SCHEMAS.md`;
> - `portal/README.md`;
> - example scripts `sql/25_ACE_sessions_security.sql` and `sql/40_ACE_organisation_admin.sql`;
> - portal files `Data/AceDb.cs`, `Components/Shared/AcePage.cs` and `Components/Pages/UserRecord.razor`.
>
> Copy their house style exactly.
>
> **Non-negotiables:**
> - SQL Server holds the business logic and security. The Blazor (.NET 10) + MudBlazor portal reads only `Portal_*` views and writes only through procedures.
> - Permissions are rows in `Security_Permissions`. There are no database roles or RLS, and one app login per product.
> - Choice lists live in `Keywords`.
> - Every table has a MasterTrigger and `Transactions_` audit; add new columns to both tables in the same order.
> - Every script is idempotent and listed in `rebuild.ps1`.
> - Secrets only in environment variables, user-secrets or Key Vault: never in scripts, git or chat.
> - Releases are `year.month.day.release` on `release/<version>` branches; show Rab before merging; tag on `main`; plain-English changelog.
> - Shared features come from common modules (Razor Class Libraries with their own schema and a host adapter). The charting engine `Rtisan.Reporting` is the first.
>
> **Proposed CFGC names** (confirm with Rab): schema `CFG`, login `AppLogin_CFG`, Application Names `CFGC Portal` / `CFGC Worker`, ports 5232 and 5233. Start with the foundations and security scripts, `rebuild.ps1` and the portal skeleton (Appendix B), then CFGC's own features.
