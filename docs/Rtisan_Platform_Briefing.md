# Rtisan platform briefing: AthenaCE as the reference build

**Document type:** DevOps / technical briefing and build record
**Prepared:** 3 November 2026 · **Platform state:** AthenaCE release **6.11.2.002** (git tag `v6.11.2.002`, branch `main`)
**Audience:**
- a new build stream (CFGC) that must be built on the same technical platform and run the same way;
- the record of what has been built in AthenaCE so far.

---

## 1. Executive summary

**What AthenaCE is.** AthenaCE ("Athena Compliance Engine") is a multi-tenant compliance SaaS:
- Organisations work through compliance playbooks (ISO/IEC 27001:2022, Cyber Essentials readiness) as workbooks of questions.
- They assign questions to teams with RACI roles, upload evidence, and report progress and risk to operational and executive audiences.
- Rtisan Ltd runs it, and partners (e.g. The Firm Ltd) can run it for their own clients.

**The platform in one paragraph.** The **database is the application**:
- SQL Server holds the data and also the business rules, security checks, settings, audit trail and background job queue.
- A thin **Blazor (.NET 10) + MudBlazor** web portal provides the screens. It reads only through security-filtered views and changes data only through procedures that check permissions held in a table.
- Secrets never live in code or scripts. Every database script is idempotent and rebuildable from scratch in one command.
- Releases are small, dated and tagged.

**Why this matters for CFGC.** CFGC should be a **sibling build** with the same structure:
- its own schema prefix, login, portal project and release stream;
- the same conventions, security model, build tooling and operating routine;
- shared functionality taken from **common modules** (Razor Class Libraries with their own `RPT`-style schemas) rather than copied.

The first common module, the **charting engine `Rtisan.Reporting`**, is designed and is the worked example in section 12.

**Current state (3 Nov 2026)**

| Area | Status |
|---|---|
| Database (schema `ACE`, 57 tables, 77 views, 47 procedures, 18 scalar functions, 26 triggers) | Live locally on SQL Server 2025 Express. Rebuild scripts 01–41 are in source control. |
| Portal | Release 6.11.2.002. Running always-on at http://localhost:5222 on the build PC. |
| Security | Sign-in with company code + user ID + password, email 2FA, lockout, sessions, settings-driven permissions, persona (view-as), organisation trees |
| Releases shipped | 6.11.1.001 → 6.11.2.002 (6 releases in 2 days; section 11) |
| Not yet built | Email sending (ACS), Stripe payments, SharePoint/Blob document storage, Azure deployment and GitHub remote/CI, client security document, charting engine |

**Key decisions already made (apply to CFGC too)**
1. Business logic and security live in the database. The portal is presentation only.
2. There are no database roles, row-level-security policies or extra database accounts. One application login per product; security is enforced in procedures and views from settings held in tables.
3. Every choice list is data (the `Keywords` table), not code.
4. Every change to every record is archived automatically (MasterTriggers → `Transactions_` tables).
5. Secrets come from environment variables, .NET user-secrets locally, and Azure Key Vault in production. They are never in scripts, git or chat.
6. Release number = `year.month.day.release-of-the-day`, e.g. `6.11.2.002` = 2026, November 2nd, second release.
7. Shared features are built once as common modules and versioned; they are never copied between products.

---

## 2. Environments and infrastructure

### 2.1 Today: local development and the always-on build PC

| Item | Value |
|---|---|
| Machine | Windows 11 Home (build PC, user `rabba`) |
| Repository | `C:\Users\rabba\Downloads\Claude-working` (git, local only: **no remote yet**). Branch `main`; tags `v6.11.1.001` … `v6.11.2.002` |
| SQL Server | `localhost\SQLEXPRESS`: SQL Server 2025 Express (17.0). Connect with `Encrypt=True;TrustServerCertificate=True` locally; command-line `sqlcmd` needs `-C`. |
| Database | `Rtisan_Live` (one database; products and premium clients are separated by **schema**) |
| Application login | `AppLogin_ACE` (SQL login). It owns schema `ACE`. Password supplied via `ACE_SQL_PASSWORD` (never stored). |
| .NET | SDK 10.0.401 |
| Portal packages | MudBlazor 9.12.0, Dapper 2.1.89, Microsoft.Data.SqlClient 7.1.1 |
| Always-on portal | Published to `%LOCALAPPDATA%\AthenaCE\Portal`, served on **http://localhost:5222**. Started at Windows sign-in by the Startup-folder shortcut **"Athena-CE Portal.lnk"** → `portal/tools/start-portal.ps1` (ASPNETCORE_ENVIRONMENT=Development so user-secrets supply connection strings). Logs: `%LOCALAPPDATA%\AthenaCE\Portal\logs`. |
| Dev/test portal | `dotnet run` on **http://localhost:5223** (`.claude/launch.json`: `athenace-portal` attaches to 5222, `athenace-portal-dev` runs on 5223) |
| Secrets in use | `ACE_SQL_PASSWORD` (database login), `ACE_PASSWORD_PEPPER` (password-hash secret word; script 32); user-secrets `ConnectionStrings:Portal` and `ConnectionStrings:Worker` (UserSecretsId `athenace-portal-6c33`) |

### 2.2 Target: Azure (planned, not yet deployed)

| Component | Plan |
|---|---|
| Database | Azure SQL Database, UK South. Same `Rtisan_Live` layout; `AppLogin_ACE` created first; admin runs `sql/admin/grant_create_schema.sql` once. |
| Web | Linux App Service, UK South, .NET 10. **Always On** (the task worker needs it) and **Web sockets** (Blazor Server needs them). |
| Secrets | Key Vault; App Service settings reference `ConnectionStrings__Portal` / `ConnectionStrings__Worker`. `Encrypt=True`, no TrustServerCertificate. |
| Deploy | `dotnet publish -c Release` → zip deploy or GitHub Actions (GitHub remote still to be created). |
| Domains | Custom domains/subdomains with free managed certificates. Subdomains are branding only; the company code decides the schema. |
| Documents | Uploads currently go to local disk (`App_Data/uploads`, `App_Data/logos`). They move to Azure Blob or SharePoint (Entra app with `Sites.Selected`) behind the existing `IDocumentStore` interface. |
| Email | Azure Communication Services, for 2FA codes and notices (until then, in Development the 2FA code is shown on screen). |

### 2.3 Connection identities

The database recognises *who is calling* by the connection's **Application Name**:

| Application Name | Used by | Effect |
|---|---|---|
| `AthenaCE Portal` | the web portal | Every call is security-checked against the session. The portal refuses to start without this name. |
| `AthenaCE Worker` | the background task runner | Allowed to run the task queue (denied to portal connections) |
| `AthenaCE Payments` (planned) | Stripe webhook service | The only identity allowed to mark purchases `PAID` |
| anything else (sqlcmd, SSMS) | administrators, build scripts | Unchecked: trusted, full access |

---

## 3. Repository layout

```
Claude-working/
├── sql/                         database: the source of truth
│   ├── 00_ACE_clone_base.sql    clones the base structure into a premium schema
│   ├── 01 … 41_ACE_*.sql        ordered, idempotent build scripts (one feature each)
│   ├── 90_ACE_demo_data.sql     demo organisation (ACE-DemoClient)
│   ├── clients/                 real/demo client set-up (00 admins, 10–13 The Firm and the demo clients)
│   ├── admin/                   one-off administrator scripts (grant CREATE SCHEMA, remove premium schema, clear audit)
│   ├── rebuild.ps1              builds everything in order (section 10)
│   ├── PORTAL_SECURITY.md       the portal ↔ database contract (sign-in, sessions, permissions)
│   └── PREMIUM_SCHEMAS.md       premium clients in their own schema
├── portal/
│   ├── AthenaCE.Portal/         the Blazor app
│   │   ├── Components/Layout/   MainLayout, NavMenu, AccountLayout, AceTheme, AppErrorBoundary
│   │   ├── Components/Pages/    screens (Account/ sign-in pages, records, lists, Reports/, Admin/)
│   │   ├── Components/Shared/   reusable components (AcePage base, NotesPanel, PasswordField, dialogs, grids, charts)
│   │   ├── Data/                AceDb, AceConnections, UserSession, LayoutState, AccountService, Models
│   │   ├── Services/            TaskQueueWorker, DocumentStore, LogoStore
│   │   └── wwwroot/             app.css, js, images
│   ├── tools/                   publish-local.ps1, start-portal.ps1
│   ├── README.md                run, configure, deploy
│   └── CHANGELOG.md             every release, in plain English
├── reporting/DESIGN.md          the charting engine design (common module #1)
└── docs/                        this briefing
```

`.gitignore` excludes `bin/ obj/`, `sql/logs/`, `**/App_Data/` (uploaded client data), `.claude/`, `appsettings.*.local.json`, `*.pfx`, `.env`.

---

## 4. Database architecture

### 4.1 Schemas and tenancy

| Schema | Holds |
|---|---|
| `ACE` | The product: all standard clients, separated by `OrganisationsID`. It also holds the **directory** that maps every company code to the schema that holds it. |
| `ACE_<CODE>` (e.g. `ACE_RVER`) | A **premium client**: a complete stand-alone copy (own library, users, logins, sessions, task queue, settings), built by `rebuild.ps1 -Schema ACE_RVER -PremiumOrgName … -PremiumOrgCode RVER`. Scripts are rewritten on the fly (`ACE.x` → `ACE_RVER.x`). |
| `RPT` (planned) | The charting engine common module (section 12) |

Sign-in step 0 is `ACE.Directory_Resolve '<company code>'` → the schema to use for that session. The portal then runs every query against that schema: SQL text uses a `{S}` placeholder that `AceDb` replaces.

**For CFGC:** use its own schema prefix (proposed `CFG`, premium `CFG_<CODE>`), its own login (`AppLogin_CFG`) and its own directory. It can share the database server and even the database.

### 4.2 Organisations and trees

- An organisation has a **Type** (`Admin` = the operator, i.e. AthenaCE; `Customer`; `Partner` exists but is not used) and a **Parent** = "reports into", to any depth.
- The top of a tree is the **account**. Today there are two trees:
  - AthenaCE (Admin) › ACE-DemoClient
  - The Firm Ltd (Customer) › TF-DemoClient
- Org Admins get **Full** access to everything below their organisation. Roll-up reports cover everything below. A child keeps its own settings.
- Implemented by `ACE.Org_Descendants` (TVF), `Organisations_Tree_View`, the `Organisations_NoLoop` trigger and `GetAccessLevel`.
- Every organisation has a 4-letter **company code** (`oLoginCode`, generated by `GenerateOrgCode`), e.g. ATHE, ACED, THEF, TFDE.

### 4.3 Table conventions

Every business table follows the same shape:

| Column | Purpose |
|---|---|
| `ID bigint IDENTITY` | physical key |
| `<Table>ID nvarchar(20)` | the **business key** used everywhere (e.g. `UsersID = 'TZKAI3325595829'`): `GETUniqueID()` prefix + ID, set by the MasterTrigger on insert |
| `StatusID` | a `RecordState` keyword (Active / Inactive …) |
| `OrganisationsID` | owning organisation (the tenant) |
| prefixed data columns | each table has a short prefix: `o…` Organisations, `u…` Users, `g…` Groups, `pb…`/`pbq…` playbooks, `k…` Keywords, `Login…` Logins |
| `Notes`, `Notes_History` | on record tables (script 41; Organisations uses `oNotes`, `oNotes_History`) |
| `Created`, `CreatedBy`, `Modified`, `ModifiedBy` | stamps |

Lookups: `ACE.GETOrganisationID('GETID', <ID | code | '/Name'>)`, `ACE.GETKeywordID('GETID', '/System', <Category>, <Name>)`.

### 4.4 Audit: MasterTriggers and Transactions_ tables

- Each audited table has a `<Table>_MasterTrigger` generated from a template held in `ACE.CodeStore` (`Default_Transactions_MasterTrigger` v1.1). On insert it assigns `<Table>ID`. On insert, update and delete it copies the row with `SELECT *` into **`Transactions_<Table>`**, which has three leading columns (`ActionType`, `ActionDate`, `ArchiveFromTable`) followed by exactly the table's columns.
- **Rule:** when adding a column, add it to the table **and** its `Transactions_` table in the same order. Scripts verify alignment (`column_id + 3`).
- An audit switch (script 12; `Audit` keyword, `AuditEnabled()`) can pause archiving in development without removing the triggers. Production is **on**, and the transaction tables were cleared before go-live.

### 4.5 Settings and choice lists: `Keywords`

- `ACE.Keywords` (owned by the `/System` organisation) holds every fixed list and setting, one `kCategoryName` per list:
  - **Choice lists:** `RecordState`, `OrgType`, `UserRole`, `RACI`, `PartnerAccessLevel`, `EvidenceKind`, `InclusionBasis`, `DefaultGroup`, and the answer sets `ResponseSet_*` (with `kSelectedValue` = score and `kRequiresDetail`).
  - **Settings:** `Security` (PortalAppName, SessionIdleMinutes 30, SessionMaxHours 12, PasswordMinLength 10, TaskQRetentionDays …), `Branding` (product name, tagline "Compliance. Clarity. Confidence.", default logo), `Audit`.
- The portal builds drop-downs from `Portal_Choices`.
- Changes are made with `ACE.Keywords_Manage`, never in code.

### 4.6 Procedures

All writes go through procedures in one house style:

```sql
CREATE OR ALTER PROCEDURE ACE.Thing_Manage (
        @inCmd   varchar(20),              -- ADD | UPDATE | DEACTIVATE … (one procedure, several commands)
        @inOrg   varchar(100),             -- organisation: ID, company code or '/Name'
        …,
        @inBy    varchar(20) = 'System')
as
--[Purpose : …
--[ChangeLog
--[1.0   02/11/26   Rab / Claude   Initial release
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Thing_Manage', @inCmd, ACE.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)
…
raiserror('A plain-English message for the user.', 16, 1)   -- shown on screen as-is
select * from ACE.Thing_View where …                          -- return the changed row
```

- **Idempotent:** `CREATE OR ALTER`, `IF COL_LENGTH(...) IS NULL ALTER TABLE …`, `MERGE` for settings rows. Every script can run again safely.
- **Messages:** user-facing errors are `RAISERROR` severity 16 with plain-English text (SQL error 50000), which the portal shows in a snackbar.
- **Who did it:** for portal calls the procedure overwrites `@inBy`, `@inAnsweredBy` and `@inGrantedBy` from the session, so the caller can't fake them.
- T-SQL lessons learned: no sub-queries in PRINT; a CTE can't be followed by IF; `EXEC()` can't take function calls (build `@sql` + `sp_executesql`); avoid reserved column names (e.g. `By`).

### 4.7 Views

| Kind | Example | Rule |
|---|---|---|
| Plain views | `Users_View`, `Workbooks_View`, `Organisations_Tree_View` | Return everything; for scripts, admins and other views |
| **Portal views** | `Portal_Users`, `Portal_Workbooks`, `Portal_Record_Notes` … | Filter to the session's organisation via `SESSION_CONTEXT(N'ACE.OrgID')`. **The portal reads only these.** |

### 4.8 Core domain model (AthenaCE-specific)

```
Playbooks_Library (+ Questions, Categories, Responses, Workflows, Question_Rules)   published standards / playbooks
        │ CopyL2C (or the store: buy)
        ▼
Playbooks_Collection (+ questions…)          an organisation's own tailored copy, e.g. "The Firm (ISMS) – ISO/IEC 27001:2022"
        │ CopyC2W (tailor by section / category / reference; exclusions kept as Not applicable)
        ▼
Workbooks → Workbooks_Assignments            one assessment run; one answer per question (choice / number / document)
        │
        ├─ Groups + Groups_Members (RACI)    who answers what
        ├─ Evidence_Requirements / Uploads / Findings
        └─ scores, Statement of Applicability, risks → Operational and Executive reports
```

Other parts: `Library_*` (store: publish, buy, per-use pricing, reviews, notifications), `Partner_Access`, `TaskQ*`, `Sessions`, `Logins` (+ `Logins_AuditTrail`), `Security_Permissions`, `CodeStore`, `LogEvents`.

---

## 5. Security model

1. **Identity of the caller:** Application Name (section 2.3).
2. **Sign-in** (`COMPANY CODE + USER ID + PASSWORD`, e.g. `TFDE / torgadmin`):
   1. `Directory_Resolve`
   2. `Session_SignIn` (database verifies the hash, counts failures, locks out)
   3. `Session_Start2FA` / `Session_Verify2FA` (email code, 10 minutes, 5 tries; frequency per organisation or forced per user)
   4. `Session_SetPassword` when expired, temporary or first-time

   Each step returns the next **stage**, and the database enforces the order. Any failure says only "Sign-in failed."
3. **Passwords:** hashed in the database: `S1$<salt>$SHA2_512(pepper + salt + password)`. The pepper is injected at build time by `rebuild.ps1 -PasswordPepper` / `ACE_PASSWORD_PEPPER` and exists only inside `ACE.Password_Hash`. The portal never sees a hash.
4. **Sessions:** a random 64-hex-character token, stored only as a SHA2-256 hash in `ACE.Sessions`. The token is kept in an **HttpOnly cookie** (`ace_session`, plus `ace_schema`). Idle timeout 30 min, maximum 12 h. All events are logged to `Logins_AuditTrail`.
5. **Every request:** `Session_Resume @token` loads `SESSION_CONTEXT` keys:
   - `ACE.Portal`, `ACE.UsersID`, `ACE.UserID`, `ACE.OrgID`, `ACE.OrgName`, `ACE.Level`, `ACE.Role`, `ACE.Persona`, `ACE.ShowAll`;
   - `ACE.RealUsersID`, `ACE.RealUserID`, `ACE.RealRole`, `ACE.RealOrgID`.

   Views and checks read these keys. It must run on every request because pooled connections are reset.
6. **Permissions as data:** `ACE.Security_Permissions (ProcName, Command, Requirement)`. Requirement is one of:
   - `Public`: no session needed;
   - `Any`: any session, in the active organisation;
   - `Write`: as Any, but not Read-only partner access;
   - `OrgAdmin`: Org Admin, Full partner or Portal Admin;
   - `PortalAdmin`: Portal Admins only;
   - `Deny`: never from the portal.

   `*` means any other command, and anything unlisted is denied. `Session_Check` also refuses a target organisation that isn't the session's ("That belongs to another organisation."). Change who can do what with an `UPDATE`, not a deployment.
7. **Roles:** `PortalAdmin` (AthenaCE super admins only: Rab Bassi `rbassi`, Sunil Samra `ssamra`), `OrgAdmin`, `User`.
8. **Working elsewhere:** `Session_SwitchOrganisation` (checked by `GetAccessLevel`: own organisation, descendants for Org Admins, partner grants, everything for Portal Admins).
9. **Persona (view as):** an admin can view as one of their users. It is read-only, with a "Show all" toggle, the active user's name is shown in red, and every start and end is logged.
10. **Secrets:** never in scripts, git or chat; environment variables, user-secrets, then Key Vault.

The full portal ↔ database contract is in `sql/PORTAL_SECURITY.md`.

---

## 6. Background processing

- **Task queue:**
  - `ACE.TaskQ_Types` maps each task type to a procedure.
  - `ACE.TaskQ_Schedules` holds recurring work.
  - `ACE.TaskQ` is the queue: status, priority, retries, JSON payload.
- Work is queued with `TaskQ_Request` and run by `TaskQ_Manager` (READPAST locking, so several workers are safe). `ACE.TaskQ_RunAll` runs it for `ACE` and every premium schema.
- **Runner:** the portal's `TaskQueueWorker` background service calls `TaskQ_RunAll` every `Worker:IntervalSeconds` (60) on the **Worker** connection. It is off in Development. Alternatively, Windows Task Scheduler can run `worker\taskq_worker.ps1`.
- Current tasks: session purge, queue purge, evidence processing (e.g. Active Directory password-age report → findings and risk).

---

## 7. Portal architecture

| Concern | How it is done |
|---|---|
| Hosting model | Blazor Web App, .NET 10. Interactive pages run **InteractiveServer, prerender off**. Sign-in pages (`Components/Pages/Account`) are **static SSR** (`[ExcludeFromInteractiveRouting]`) so they can set HttpOnly cookies. |
| Session to components | `App.razor` reads the cookies and passes them to `Routes`. `UserSession` holds the token, schema and resumed identity (`CanEdit`, `IsOrgAdmin`, `IsPortalAdmin`, `PersonaOn`). |
| Data access | `Data/AceDb.cs`: every call opens a connection, runs `Session_Resume`, then the query (Dapper). `QueryAsync` / `FirstAsync` / `ProcAsync`. `{S}` = the session schema. SQL error 50000 → `AceUserException`; a missing session → `SessionExpiredException` → sign-in. |
| Page base class | `AcePage`: injects `Db`, `Session`, `Snackbar`, `Nav`. `TryAsync(work, successMessage)` shows database messages. `LoadAsync` handles the loading bar. |
| Layout | `MainLayout`:<br>• brand block and tagline;<br>• sidebar, in this order: Dashboard, My tasks, Workbooks, Reports, My configurations (Collections, My organisation, Library store), Admin (Organisations, Task queue);<br>• version at the foot of the sidebar;<br>• sticky footer with the signed-in identity;<br>• header with the active user/organisation/role and logo.<br>`LayoutState.Focus` hides the sidebar for full-screen records; `RefreshHeaderAsync` after switching organisation or changing the logo. |
| Record pattern | A record opens **full screen** in **view mode**: Back, Edit, plus actions the role allows. **Edit** shows Save/Cancel; Save is enabled only when something changed; Cancel confirms discarding. Related data sits in **tabs, each with its own URL** (`/org/TFDE/users`). Questions open in a split view. |
| Shared components | `PageHeading`, `StatCard`, `StateChip`, `CollectionGrid`, `WorkbookGrid`, `QuestionBrowser`, `RadarChart` (to be replaced by the charting engine), `NotesPanel` (notes + journal), `PasswordField` (eye toggle), `SetPasswordDialog`, `AddOrganisationDialog`, `WorkbookPicker`, `ReportStatus` |
| Files | `IDocumentStore` / `LocalDocumentStore` (evidence, `App_Data/uploads`, extension and size checks); `LogoStore` (PNG/JPG/WebP ≤ 1 MB, served by `GET /org-logo/{name}` with a strict name pattern; SVG refused) |
| Theme | `AceTheme` (MudBlazor palette, light and dark) and `wwwroot/app.css` (`ace-*` classes, print styles) |
| MudBlazor 9 quirks | `MudTabs` uses `TabPanelsClass`; a `MudMenu` `ActivatorContent` must call `context.ToggleAsync`; `MudFileUpload` uses `CustomContent Context="upload"` + `upload.OpenFilePickerAsync()` + an empty `SelectedTemplate`; multi-select binds `IReadOnlyCollection<string>`; validate with `MudForm.ValidateAsync()`; set `Immediate="true"` on text fields whose changes enable a Save button. |

---

## 8. Configuration reference

| Setting | Where | Meaning |
|---|---|---|
| `ConnectionStrings:Portal` | user-secrets / Key Vault | **Must** contain `Application Name=AthenaCE Portal` |
| `ConnectionStrings:Worker` | user-secrets / Key Vault | `Application Name=AthenaCE Worker` |
| `Portal:DirectorySchema` | appsettings | `ACE`: where company codes are resolved |
| `Portal:ShowTwoFactorCodeOnScreen` | appsettings.Development | Development only, until email is built |
| `Worker:Enabled`, `Worker:IntervalSeconds` | appsettings | task runner (true / 60; off in Development) |
| `Documents:Root`, `MaxBytes`, `AllowedExtensions` | appsettings | evidence storage (default `App_Data/uploads`, 10 MB) |
| `ACE_SQL_PASSWORD`, `ACE_PASSWORD_PEPPER` | environment variables | used by `rebuild.ps1`; never written down |
| Version | `AthenaCE.Portal.csproj` | `<InformationalVersion>6.11.2.002</InformationalVersion>` and `<Version>6.11.2.2</Version>` |

---

## 9. Ways of working

- **Plain English everywhere.** Screen text, database messages, changelog and documents.
- **Choice fields use Keywords.** Never hard-code a list.
- **Every script is idempotent** and listed in `rebuild.ps1`. A feature = one numbered script with a header comment explaining it.
- **Release branches:** `release/<version>` → commits → shown to Rab → merged to `main` with `--no-ff` → tagged `v<version>` → always-on portal republished.
  - Commit messages are written via `git commit -F <file>`, because PowerShell mangles quotes.
  - Local identity: `Rab Bassi <rab@rtisan.co.uk>`.
- **Changelog** written for users, one section per release.
- **Testing:**
  - Build, then drive the dev portal (port 5223) in a browser. Use a temporary test session inserted directly into `ACE.Sessions`, so no real passwords are needed, and end it afterwards.
  - Create test data, verify, then **remove it**.
  - Rebuild from scratch periodically (`rebuild.ps1 -IncludeDemo -IncludeClients`) to prove the scripts.
- **Encoding:** keep files UTF-8. In PowerShell use `[IO.File]::ReadAllText/WriteAllText` with UTF-8, not `Get-Content`/`Set-Content`, which damaged `·`, `£` and `—` once. Pass `-f 65001` to `sqlcmd` for scripts containing non-ASCII text.
- **Updating the always-on portal:**
  1. Stop the `dotnet.exe` process whose command line contains `AthenaCE\Portal`. (The host is `dotnet.exe`, not `AthenaCE.Portal.exe`.)
  2. Run `dotnet publish -c Release -o %LOCALAPPDATA%\AthenaCE\Portal`.
  3. Start the Startup shortcut again.

---

## 10. Build and rebuild

```powershell
$env:ACE_SQL_PASSWORD   = '<from your password manager>'
$env:ACE_PASSWORD_PEPPER = '<from your password manager>'
cd sql
.\rebuild.ps1 -IncludeDemo -IncludeClients             # ACE: scripts 01, 03–41, then 02 (library load), 90, clients\*.sql
.\rebuild.ps1 -Schema ACE_RVER -PremiumOrgName 'Resolvers Ltd' -PremiumOrgCode RVER   # a premium client
```

- **Parameters:** `-Server` (localhost\SQLEXPRESS), `-Database` (Rtisan_Live), `-User` (AppLogin_ACE), `-Schema`, `-PlaybookVersion`, `-Regenerate`, `-IncludeDemo`, `-IncludeClients`, `-SkipLoad`.
- It stops at the first failure and logs to `sql/logs/rebuild_<schema>_<timestamp>.log`.
- **Demo data after a rebuild:**
  - TF-DemoClient (TFDE) and ACE-DemoClient (ACED) each have 7 role-named users: Tony Org-Admin `torgadmin`, Rishi IT-Manager, Grace Ops-Director, Amara Office-Manager, Kwame Finance-Manager, Mei Compliance-Officer, Liam IT-Support.
  - Each has 3 workbooks. Cyber Essentials stands at 17/22 answered, 45.5 % achieved, 5 high risks.
  - Logins without a password get a temporary password that must be changed.

---

## 11. Release history and features

| Release | Date | Highlights |
|---|---|---|
| **6.11.1.001** | 1 Nov 2026 | **First portal.**<br>• Sign-in (company code, user ID, password, 2FA, password change).<br>• Layout with header, footer and persona.<br>• Dashboard, My tasks, Workbooks (answering questions, split view), Collections, Library store, Organisation record with related-data tabs, Task queue.<br>• Background worker. |
| **6.11.1.002** | 1 Nov 2026 | **Feedback round.**<br>• Stacked tagline; persona shown by a red name.<br>• Collection naming "Org (description) – standard".<br>• **Create workbook**.<br>• **Answer types**: number with target, document upload with key questions.<br>• **Cyber Essentials** demo playbook (22 questions).<br>• **Reports**: Operational (by group, tabs) and **Executive summary** with risk list and spider chart.<br>• Eye icon on password fields. |
| **6.11.1.003** | 1 Nov 2026 | • Sidebar reordered (Dashboard, My tasks, Workbooks, Reports, My configurations, Admin).<br>• Version at the foot of the sidebar.<br>• Footer always visible; signed-in details on hover.<br>• **Starts automatically with Windows** (publish-local, Startup shortcut). |
| **6.11.2.001** | 2 Nov 2026 | **Organisations reconfigured.**<br>• AthenaCE holds only the super admins.<br>• ACE-DemoClient (copy of the TF demo via `Demo_CopyOrganisation`); TF-DemoClient.<br>• Role-named demo users.<br>• **Organisation trees** (Type + Parent, Org Admins reach everything below, roll-up report, "Reports in" tab). |
| **6.11.2.002** | 2 Nov 2026 | **Admin screens.**<br>• People: add, edit, deactivate, groups and RACI.<br>• Sign-ins: create, reset password, unlock, force 2FA.<br>• **Organisation settings**: details, logo upload, sign-in policy.<br>• Add organisation below (Org Admin); Add customer (Portal Admin).<br>• **Notes + Notes history journal on every record** (`Notes_Save` writes who and when plus a separator; newest first). |

Full detail is in `portal/CHANGELOG.md`.

**Database scripts by feature:**

| Scripts | Feature |
|---|---|
| 01–10 | Library, collection and workbook model; tailoring; answers; scores |
| 11, 13 | Groups and RACI |
| 12 | Audit switch |
| 14–19 | Users, organisations, partners, roles, logins, 2FA, user IDs, company codes |
| 20–23 | Exclusions, Statement of Applicability, justification |
| 24 | Partner access |
| 25–26 | Sessions and settings-driven security |
| 27 | Task queue |
| 28 | Evidence |
| 29 | Directory (schemas) |
| 30–31 | Keyword choices, portal views |
| 32 | Database password hashing |
| 33 | Library store |
| 34 | Branding and persona |
| 35–37 | Answer types, reports, Cyber Essentials |
| 38 | Demo copy |
| 39 | Organisation hierarchy |
| 40 | Organisation admin |
| 41 | Record notes |

---

## 12. Common modules: building once, sharing across products

### 12.1 The model

Rtisan runs separate product streams (AthenaCE, CFGC, QwikWins). All are **Blazor + MudBlazor**. Shared features are built once as **common modules**:

| Principle | Meaning |
|---|---|
| **Razor Class Library (RCL)** | A component package added to each app. It runs *inside* the app, so there is no second application to host or pay for. |
| **Own schema** | The module's tables, views and procedures live in their own schema (e.g. `RPT`), shipped as an idempotent SQL script inside the package. No dependency on `ACE` or `CFG`. |
| **Host adapter** | The module never assumes how an app signs people in. Each app implements one small interface (connection, tenant, user, permissions). This is the only app-specific code. |
| **Database-enforced tenancy** | The module sets its own `SESSION_CONTEXT` key (e.g. `RPT.TenantID`) from the adapter on every connection, and its views filter by it. This is the same pattern as `Portal_*` views. |
| **Versioned package** | Published as a NuGet package: a local folder feed now, GitHub Packages once the GitHub remote exists. Each product upgrades when ready. Semantic versions. |
| **MudBlazor dependency** | Allowed: confirmed in use in every product. Colours follow the host's MudBlazor theme, including dark mode. |

Candidate modules after the charting engine:
- **Platform core:** sign-in, sessions, settings-driven permissions, Keywords, MasterTrigger/CodeStore audit, task queue.
- **UI kit:** `AcePage` pattern, NotesPanel, PasswordField, record layout.
- **Document store:** local disk, then Blob or SharePoint.

Until those are packaged, CFGC copies the patterns (section 13).

### 12.2 Worked example: the charting engine `Rtisan.Reporting`

**Status:** designed (`reporting/DESIGN.md`), not yet built.
- MudBlazor-everywhere is confirmed.
- Proposed defaults, awaiting Rab's confirmation: Org Admins design reports, everyone views; reports are shared across the organisation; a nightly snapshot.
- Still open: whether parent organisations see roll-ups of their children's data.

**What it does.**
- Reads data points from one table and draws **live, interactive charts**: hover values, click a legend item to show or hide a series, zoom, PNG/SVG download.
- Chart types: column, stacked column (and 100 %), bar, line/multi-line, area, pie, donut and radar. Charting library: **Blazor-ApexCharts** (MIT).
- A **builder** lets a designer pick the data, the chart type and the series shown, then name and save the report.
- Apps place saved reports with one line.

**Data (schema `RPT`)**

`RPT.Report_Data`: one row per data point.

| Column | Type | Example |
|---|---|---|
| TenantID | nvarchar(20) | the app's organisation ID |
| ReportName | varchar(100) | `Compliance progress` |
| DataDate | date | 2026-11-01 |
| DataTitle | varchar(100) | `Access control` |
| DataValue | decimal(18,4) | 72 |

- The table is unique on (TenantID, ReportName, DataDate, DataTitle).
- `RPT.Report_Definitions` holds saved reports: Title, DataSource (= ReportName), ChartType, DateRange, SeriesShown, Options (JSON), stamps.
- Procedures: `RPT.Report_Data_Write` (bulk), `RPT.Report_Save`, `RPT.Report_Delete`. Views: `RPT.Portal_Report_Data` and `RPT.Portal_Reports`, filtered by `SESSION_CONTEXT('RPT.TenantID')`.

**How each chart type reads the same four columns**

| Chart | Categories | Series (toggle) | Value |
|---|---|---|---|
| Column / Bar / Line / Area | DataDate | each DataTitle | DataValue |
| Stacked column | DataDate | each DataTitle, stacked | DataValue |
| Pie / Donut | DataTitle | one date (latest) | DataValue |
| Radar | DataTitle (spokes) | each DataDate | DataValue |

**Configuring it in a host app (e.g. CFGC)**

1. **Reference the package:** `dotnet add package Rtisan.Reporting` (from the Rtisan feed).
2. **Create the database objects:** run the package's `RPT_01_reporting.sql` against the app's database (idempotent). Grant the app login rights on schema `RPT`, or let the app login own it.
3. **Write the host adapter** (the only product-specific code):
   ```csharp
   public sealed class CfgReportingHost(CfgDb db, UserSession session) : IReportingHost
   {
       public Task<DbConnection> OpenConnectionAsync() => db.OpenResumedConnectionAsync(); // runs the app's Session_Resume
       public string? TenantId  => session.Current?.OrganisationsID;
       public string? UserName  => session.Current?.UserID;
       public bool    CanDesign => session.CanEdit && session.IsOrgAdmin;              // never while viewing as a persona
   }
   ```
4. **Register it** in `Program.cs`: `builder.Services.AddRtisanReporting<CfgReportingHost>();`
5. **Use the components:**
   ```razor
   <SavedReport Name="Compliance progress" />                    @* a saved report on any page *@
   <ReportBuilder />                                              @* the designer screen (CanDesign only) *@
   <ChartView Type="ChartType.Radar" Points="points" />           @* draw data passed in directly, nothing saved *@
   ```
6. **Feed it data:** either a scheduled database task (in AthenaCE, `ACE.Report_Snapshot_Compliance`, queued nightly via `TaskQ_Schedules`) or `IReportDataWriter.WriteAsync(points)` from the app. Trend charts need history, so start snapshots early.
7. **Audit (optional, product convention):** the host's own script adds a MasterTrigger and `Transactions_` table for `RPT.Report_Definitions`, if the product audits everything as AthenaCE does.

**Planned releases:**
1. Library, `RPT` schema, `ChartView`/`SavedReport`, AthenaCE adapter, nightly compliance snapshot; replaces the hand-drawn radar on the executive report.
2. The report builder screen, a Reports list, and pinning reports to the dashboard.
3. Optional: server-side SVG/PNG for PDFs and emails.

---

## 13. Building CFGC on the same platform: checklist

Names below are **proposals** to confirm with Rab.

| Area | AthenaCE | CFGC (proposed) |
|---|---|---|
| Schema / premium schemas | `ACE` / `ACE_<CODE>` | `CFG` / `CFG_<CODE>` |
| Database login | `AppLogin_ACE` | `AppLogin_CFG` (owns `CFG`) |
| Database | `Rtisan_Live` (local SQL Express; Azure SQL later) | the same server and database, separate schema |
| Application Names | `AthenaCE Portal`, `AthenaCE Worker` | `CFGC Portal`, `CFGC Worker` |
| Session context keys | `ACE.*` | `CFG.*` |
| Secrets | `ACE_SQL_PASSWORD`, `ACE_PASSWORD_PEPPER` | `CFG_SQL_PASSWORD`, `CFG_PASSWORD_PEPPER` (a different pepper) |
| Portal project | `portal/AthenaCE.Portal`, .NET 10, MudBlazor 9 | `portal/CFGC.Portal`, same stack |
| Ports (local) | always-on 5222, dev 5223 | always-on **5232**, dev **5233** |
| Release numbering | `6.11.2.002` | same scheme; own changelog and tags |
| Repository | `Claude-working` | its own repository/folder, same layout (`sql/`, `portal/`, `docs/`) |

**Build order for CFGC (mirrors AthenaCE):**

1. **Foundations script(s).** Schema; `GETUniqueID`; the `/System` organisation; `Keywords` with `GETKeywordID` and `Keywords_Manage`; `CodeStore` with the MasterTrigger template; the audit switch; `Organisations` (type, parent, company code) with `GETOrganisationID`. Port these from AthenaCE scripts 12, 15–16, 19, 30–31 and 39.
2. **Security.** `Users`, `Logins`, `Sessions`, `Security_Permissions`, the `Session_*` procedures, `Password_Hash` with an injected pepper, `Directory_Resolve`. Port from scripts 14, 17–19, 25–26, 29, 32 and 34.
3. **Task queue.** Port script 27.
4. **`rebuild.ps1`.** The same parameters and behaviour, the `CFG` schema, and its own ordered list.
5. **Portal skeleton.** Copy the AthenaCE structure: `AceDb` → `CfgDb` with `{S}` and `Session_Resume`, `UserSession`, `AcePage`, `LayoutState`, the account pages, `MainLayout`/`NavMenu`/theme, `NotesPanel`, `PasswordField`, the record pattern.
6. **CFGC's own domain tables, procedures and Portal_ views**, following sections 4.3–4.7.
7. **Common modules** (charting engine first) via the host adapter.
8. **Documents:** `PORTAL_SECURITY.md`, `README.md` and `CHANGELOG.md` from the first release.

---

## 14. Deferred and backlog

| Item | Notes |
|---|---|
| Charting engine | Designed; awaiting answers to the open questions (section 12.2). |
| Email (Azure Communication Services) | For 2FA codes and notices; the code is currently shown on screen in Development. |
| Stripe | Store purchase and per-use payments: database side built (script 33); webhook service with its own Application Name to build. |
| Document storage | SharePoint via an Entra app with `Sites.Selected` (M365 admin steps needed), or Azure Blob, behind `IDocumentStore`. |
| GitHub remote, CI and Azure deployment | Section 2.2. |
| Client security document | What the system is and how it is secure, for clients. |
| `Rtisan_Dev` build scripts | A separate test database set-up: on hold. |
| Common-components sync across streams | Starts with the charting engine package. |
| Later | Rotate the `AppLogin_ACE` password; data retention and backups; group record screen (notes already stored). |

---

## Appendix A: paste-in brief for the new CFGC conversation

> You are building **CFGC**, a Rtisan product, on the same technical platform as **AthenaCE**. Read `C:\Users\rabba\Downloads\Claude-working\docs\Rtisan_Platform_Briefing.md` first; it is the reference. Also read `sql/PORTAL_SECURITY.md`, `sql/PREMIUM_SCHEMAS.md`, `portal/README.md` and a few AthenaCE scripts (e.g. `sql/25_ACE_sessions_security.sql`, `sql/40_ACE_organisation_admin.sql`) and portal files (`Data/AceDb.cs`, `Components/Shared/AcePage.cs`, `Components/Pages/UserRecord.razor`) to copy the house style exactly.
>
> **Non-negotiables:**
> - SQL Server holds the business logic and security. The Blazor (.NET 10) + MudBlazor portal reads only `Portal_*` views and writes only through procedures.
> - Permissions are rows in `Security_Permissions`. There are no database roles or RLS, and one app login per product.
> - Choice lists live in `Keywords`.
> - Every table has a MasterTrigger + `Transactions_` audit. When adding a column, add it to both tables in the same order.
> - Every script is idempotent and listed in `rebuild.ps1`.
> - Secrets only in environment variables, user-secrets or Key Vault: never in scripts, git or chat.
> - Releases are `year.month.day.release` on `release/<version>` branches; show Rab before merging; tag on `main`; plain-English changelog.
> - Shared features come from common modules (Razor Class Libraries with their own schema and a host adapter). The charting engine `Rtisan.Reporting` is the first; its design is in `reporting/DESIGN.md`.
>
> **Proposed CFGC names** (confirm with Rab): schema `CFG`, login `AppLogin_CFG`, Application Names `CFGC Portal` / `CFGC Worker`, ports 5232 (always-on) and 5233 (dev). Start with the foundations and security scripts, `rebuild.ps1` and the portal skeleton (briefing section 13), then CFGC's own features.
