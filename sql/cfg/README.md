# CFGC database (schema `CFG`)

CFGC (Cash for Growth Club) runs on the same platform as Athena-CE: business logic and security in SQL Server, a Blazor portal that reads only `Portal_` views and writes only through procedures. Its data is in its own schema, `CFG`, owned by `AppLogin_CFG`. `AppLogin_CFG` is denied the `ACE` schema, and `AppLogin_ACE` is denied `CFG`.

## Foundation scripts

| Script | What it does |
|---|---|
| `01_CFG_identity_tables.sql` | Sign-in, people, groups and task queue tables, generated from Athena-CE's (same fields), with `Transactions_` archives |
| `02_CFG_identity_modules.sql` | Athena-CE's identity functions, views and procedures, rewritten to `CFG` (differences listed at the top of the script) |
| `03_CFG_identity_seed.sql` | Settings, permissions, audit triggers, company codes, the organisations and the super admins |
| `10_CFG_dhs_validation.sql` | Data Harvester validation: the rules table (`DHS_ConfigValidationRules`), the checks run by `DHS_BuildDataValidation`, the named raw-data views, the counts (`DHS_LogValidation`), and the changes to `DHS_DataStoreBuild`, `DHS_DataStoreLoad` and `DHS_ImportFile` |
| `build_cfg.ps1` | Runs 01–03 and 10 in order. Safe to run again. |

### Running the build

From your own PowerShell window (not the terminal inside the Claude app, whose environment is kept separate):

```powershell
$env:CFG_SQL_PASSWORD    = '<AppLogin_CFG password>'                 # optional: without it, your Windows sign-in is used
$env:CFG_PASSWORD_PEPPER = '<CFGC secret word, from your password manager>'
.\build_cfg.ps1
Remove-Item Env:CFG_SQL_PASSWORD, Env:CFG_PASSWORD_PEPPER
```

`CFG_PASSWORD_PEPPER` is CFGC's own secret word for password hashes. It is never kept in a file. Every CFGC password depends on it, so losing or changing it means resetting every password, and it must differ from Athena-CE's. Until the build has run once with it, `CFG.Password_Hash` does not exist and no password can be set.

## Company codes

Every CFGC company code starts with `CFG` (Athena-CE `ACE`, QwikWins `QWK`, Locus `LOC`), so the hub can tell the product from the code. Codes ignore case.

| Organisation | Code | Reports into |
|---|---|---|
| CFGC Administration | CFGAdmin | (top) |
| Nova Forge | CFGNova | CFGC Administration |
| Seismic | CFGSeismic | CFGC Administration |
| EXN | CFGEXN | CFGC Administration |
| System | CFGSys | (internal) |

Super admins (Portal Admin, in CFGC Administration): Rab Bassi (`rbassi`) and Nick Wright (`nwright`).

## Sign-ins

People have no sign-in until one is created for them. Once the build has run with `CFG_PASSWORD_PEPPER` and the CFGC portal is up, a Portal Admin gives each person a sign-in from their page. Until then, from your own PowerShell window:

```sql
EXEC CFG.Logins_Manage 'CREATE', @inOrg = 'CFGADMIN', @inUser = 'rab@rtisan.co.uk';
EXEC CFG.Logins_SetPassword 'CFGADMIN', 'rbassi', @inPassword = N'<temporary password>', @inMustChange = 1;
```

## Data Harvester

The `DHS_` objects are the Data Harvester (CSV import → data stores). They are being reworked into a shared module; see the CFGC plan.
