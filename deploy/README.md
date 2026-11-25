# Deploying the portals to the server (TRADINGBOT)

The server share `\\192.168.4.3\AllData` is mapped as `R:` on the laptop.

| Folder | What |
|---|---|
| `R:\Athena\Runtime\<Portal>` | The running program (replaced on each install) |
| `R:\Athena\Runtime\_staging\<Portal>` | A new version from the laptop, waiting to be installed |
| `R:\Athena\Runtime\_tools` | The server scripts (refreshed on every publish) |
| `R:\Athena\Store\<Portal>` | What the portal keeps: `uploads`, `logos`, `keys` (never replaced) |

| Portal | Folder / service | Port | Login |
|---|---|---|---|
| Athena-CE | `ACE` / `Rtisan-ACE` | 5222 | AppLogin_ACE |
| Cash for Growth Club | `CFG` / `Rtisan-CFG` | 5232 | AppLogin_CFG |
| CFGC on the new engine (optional) | `CFGC` / `Rtisan-CFGC` | 5242 | AppLogin_CFG |
| QwikWins | `QWS` / `Rtisan-QWS` | 5252 | AppLogin_QWS |

## Each release

1. **Laptop:** `.\deploy\publish-server.ps1 -Portal ACE, CFG, QWS`: builds and stages. Nothing on the server stops.
2. **Server** (PowerShell as Administrator): `<Athena>\Runtime\_tools\install-portal.ps1 -Portal ACE` (and so on). It stops
   the service, swaps in the new version, starts it, and checks that the sign-in page answers.

## First time only, per portal (on the server, as Administrator)

1. `install-portal.ps1 -Portal ACE -OpenFirewall`: creates the folders, the service and the firewall rule.
2. `set-connection.ps1 -Portal ACE`: asks for the app login's password, tests it, saves it locked down in
   `Runtime\ACE\appsettings.Connection.json`, and starts the portal.

## Notes

- Self-contained build: the server needs no .NET install.
- Each portal runs as its own Windows service account (`NT SERVICE\Rtisan-<Portal>`). It can read its program folder and
  change only its Store folder. It starts with Windows and restarts itself if it stops.
- Logs: Event Viewer > Windows Logs > Application.
- Sign-in codes are shown on screen until email is built (`-ShowCodeOnScreen $false` turns that off).
- Plain HTTP for now. Before opening to the internet, put HTTPS in front (a certificate on Kestrel or a reverse proxy).
- CFGC app-setting secrets saved on the laptop (e.g. SharePoint) are encrypted with the laptop's keys. Enter them again
  on the server.
