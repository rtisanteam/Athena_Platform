# Athena-CE Portal

The web front end for AthenaCE. It is an ASP.NET Core Blazor (.NET 10) app that uses MudBlazor components, and the database is Rtisan_Live.

The database does all the business logic and the security checks. The portal handles navigation and screens.

## Releases

Releases are numbered **year.month.day.release-of-the-day**. For example, `6.11.1.001` is 2026, November 1st, the first release that day.
- Set the number in `AthenaCE.Portal.csproj` (`InformationalVersion`). It shows in the footer and on the sign-in page.
- `Version` holds the same number without the leading zeros, because .NET needs numbers there.
- What changed in each release is in [CHANGELOG.md](CHANGELOG.md).

## Run it locally

You need the .NET 10 SDK. The database connection details are kept in .NET user secrets, so passwords never go into project files:

```bash
cd portal/AthenaCE.Portal
dotnet user-secrets set "ConnectionStrings:Portal" "Server=localhost\SQLEXPRESS;Database=Rtisan_Live;User ID=AppLogin_ACE;Password=<password>;Encrypt=True;TrustServerCertificate=True;Application Name=AthenaCE Portal"
dotnet user-secrets set "ConnectionStrings:Worker" "Server=localhost\SQLEXPRESS;Database=Rtisan_Live;User ID=AppLogin_ACE;Password=<password>;Encrypt=True;TrustServerCertificate=True;Application Name=AthenaCE Worker"
dotnet run --launch-profile http
```

Then open http://localhost:5222 and sign in with company code, user ID and password, e.g. `TFDE` / `torgadmin` (TF-DemoClient) or `ACED` / `torgadmin` (ACE-DemoClient).

In Development:
- The 2FA code is shown on screen, until email sending is built.
- The task worker is off.

### Start automatically at sign-in (this PC)

```bash
powershell -ExecutionPolicy Bypass -File portal/tools/publish-local.ps1
```

This publishes the current code to `%USERPROFILE%\AthenaCE\Portal` and starts it on http://localhost:5222. A shortcut in the Windows Startup folder ("Athena-CE Portal") runs `portal/tools/start-portal.ps1` at every sign-in. Run `publish-local.ps1` again after each release is merged into `main`. To stop it starting automatically, delete the shortcut from the Startup folder (`shell:startup`). Logs are written to `%USERPROFILE%\AthenaCE\Portal\logs`; `start-portal.log` records each start attempt.

Keep the run folder and the user secrets out of reach of app virtualisation: the Claude desktop app is a packaged Windows app, so anything a command run from it writes under `%LOCALAPPDATA%` or `%APPDATA%` lands in the app's private storage (`%LOCALAPPDATA%\Packages\Claude_*\LocalCache`), where the sign-in shortcut cannot see it. That is why the run folder is under `%USERPROFILE%`. Set or change user secrets from your own PowerShell window, not from inside Claude.

## Configuration

| Setting | Meaning |
|---|---|
| `ConnectionStrings:Portal` | **Must** include `Application Name=AthenaCE Portal`. The database treats every connection with that name as the portal and checks every call. The app refuses to start without it. |
| `ConnectionStrings:Worker` | The background task runner. Use a different Application Name, such as `AthenaCE Worker`, because the database refuses the worker from the portal. |
| `Portal:DirectorySchema` | The schema that holds the company-code directory (`ACE`). |
| `Portal:ShowTwoFactorCodeOnScreen` | Development only. |
| `Worker:Enabled`, `Worker:IntervalSeconds` | Runs `ACE.TaskQ_RunAll` every minute: schedules, evidence processing and housekeeping, for ACE and every premium schema. |

## Deploy to Azure

1. **Database:** set `ACE_SQL_PASSWORD` and `ACE_PASSWORD_PEPPER` (the password secret word, which is never kept in a script), then run `sql/rebuild.ps1` against the Azure SQL server. Create `AppLogin_ACE` there first, and have the admin run `sql/admin/grant_create_schema.sql` once.
2. **App Service:** create a Linux App Service in UK South, the same region as the database, on the .NET 10 runtime. Turn on **Always On** (the task worker needs it) and **Web sockets** (Blazor needs them).
3. **Secrets:** put both connection strings in **Key Vault**, and reference them from the App Service settings as `ConnectionStrings__Portal` and `ConnectionStrings__Worker`. Use `Encrypt=True`, and leave out TrustServerCertificate on Azure.
4. **Publish:** run `dotnet publish -c Release`, then deploy (zip deploy, or GitHub Actions).
5. **Domains:** add custom domains and subdomains with free managed certificates. Subdomains are branding only: the company code decides the schema.

## How it works

- **Sign-in** (`Components/Pages/Account`) uses plain server pages, so they can set the HttpOnly session cookie. The steps are:
  1. `Directory_Resolve` finds the schema for the company code.
  2. `Session_SignIn` checks the password.
  3. Then two-factor (`Session_Start2FA` / `Session_Verify2FA`) and a password change (`Session_SetPassword`), whichever the database asks for.
  4. The dashboard.
- **Every database call** (`Data/AceDb.cs`):
  1. Opens a connection.
  2. Runs `Session_Resume` with the token, which loads the user into SESSION_CONTEXT.
  3. Runs the query.

  Screens read only `Portal_*` views and change data only through procedures. A database error message (RAISERROR) is shown to the user as it is.
- **Layout:**
  - The sidebar shows only the areas the active role allows.
  - Records have related-data tabs, each with its own address.
  - Workbook, collection and playbook questions open in a split view.
  - A record opens full screen in view/edit mode (`LayoutState.Focus` hides the sidebar).
- **Header and footer** come from `Portal_Header`. The header shows the active user, organisation and role, the logo and the brand. The footer shows who is signed in and the version.
- **Persona:** "View as this user" on a user record. The header turns amber, and everything is view-only. "Show all" switches one screen back to your own view. End the persona from the name menu.
