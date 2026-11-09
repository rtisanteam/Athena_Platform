# CFGC portal (Cash for Growth Club)

A Blazor (.NET 10, MudBlazor) portal built on the same platform as Athena-CE: the database holds the business logic and security (schema `CFG`, see `sql/cfg`), and the portal reads only `Portal_` views and writes only through procedures. It started as a copy of the Athena-CE portal, keeping sign-in, two-factor, organisations, people, groups, settings and notes, and leaving out playbooks, workbooks, the library store and reports.

| | |
|---|---|
| Project | `cfgc/CFGC.Portal` |
| Always-on address | http://localhost:5232 (run folder `%USERPROFILE%\CFGC\Portal`) |
| Dev preview | http://localhost:5233 (`.claude/launch.json` → `cfgc-portal-dev`) |
| Database | `Rtisan_Live`, schema `CFG`, login `AppLogin_CFG`, Application Name `CFGC Portal` (worker: `CFGC Worker`) |
| User secrets | `cfgc-portal-4e7a` |
| Cookies | `cfgc_session`, `cfgc_schema` (separate from Athena-CE's, which share localhost) |

The portal only works in `CFG` (or a premium `CFG_...` schema): a cookie or directory entry can never point it at another product's data.

## Setting it up on this machine

Do these from your own PowerShell window, not the terminal inside the Claude app (the Claude app keeps its own private copy of `AppData`, where user secrets live).

1. **Password secret word.** Run `sql\cfg\build_cfg.ps1` once with `CFG_PASSWORD_PEPPER` set (see `sql/cfg/README.md`).
2. **Database connection** (never in a file in the repository): run `cfgc\tools\reset-applogin.ps1` as administrator. It gives `AppLogin_CFG` a new password, saves the connection in `%USERPROFILE%\CFGC\connection.json` (read by `start-portal.ps1`), adds the password to your private sign-in file, and restarts the portal. `set-connection.ps1` does the same with a password you type instead.
eset-applogin.ps1` as administrator. It gives `AppLogin_CFG` a new password, saves the connection in `%USERPROFILE%CFGCnnection.json` (read by `start-portal.ps1`), adds the password to your private sign-in file, and restarts the portal. `set-connection.ps1` does the same with a password you type instead.
3. **Publish and start** on port 5232:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\rabba\Downloads\Claude-working\cfgc\tools\publish-local.ps1
   ```
   Run it again after each CFGC release. `start-portal.ps1` starts the published copy; the "CFGC Portal" shortcut in the Startup folder starts it at sign-in (a copy in the Start menu starts it by hand). The always-on copy runs the task queue. Logs: `%USERPROFILE%\CFGC\Portal\logs`.
4. **First sign-in.** Give yourself a temporary password (from SQL, or ask another Portal Admin), then sign in with company code `CFGAdmin`, user ID `rbassi`. You'll be asked for a two-factor code and to choose your own password.

The `dev-windows` launch profile connects with your Windows sign-in (no password in any file) and is for development previews only.
