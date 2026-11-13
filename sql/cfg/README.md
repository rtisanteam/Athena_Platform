# CFGC database (schema `CFG`)

CFGC (Cash for Growth Club) runs on the same platform as Athena-CE: business logic and security in SQL Server, a Blazor portal that reads only `Portal_` views and writes only through procedures. Its data is in its own schema, `CFG`, owned by `AppLogin_CFG`. `AppLogin_CFG` is denied the `ACE` schema, and `AppLogin_ACE` is denied `CFG`.

## Foundation scripts

| Script | What it does |
|---|---|
| `01_CFG_identity_tables.sql` | Sign-in, people, groups and task queue tables, generated from Athena-CE's (same fields), with `Transactions_` archives |
| `02_CFG_identity_modules.sql` | Athena-CE's identity functions, views and procedures, rewritten to `CFG` (differences listed at the top of the script) |
| `03_CFG_identity_seed.sql` | Settings, permissions, audit triggers, company codes, the organisations and the super admins |
| `04_CFG_demo_people.sql` | A Finance Director and a Credit Controller for each demo client, with sign-ins |
| `05_CFG_cfgc_structure.sql` | Each organisation at the top of its own tree, Cash for Growth Club as the app admin organisation, Nova Forge's subsidiaries, Nick and Rab as its Org Admins |
| `10_CFG_dhs_validation.sql` | Data Harvester validation: the rules table (`DHS_ConfigValidationRules`), the checks run by `DHS_BuildDataValidation`, the named raw-data views, the counts (`DHS_LogValidation`), and the changes to `DHS_DataStoreBuild`, `DHS_DataStoreLoad` and `DHS_ImportFile` |
| `20_CFG_playbooks_tables.sql` | The playbook tables: library, collection, workbook (questions, answers, categories, workflows, rules), with `Transactions_` archives and audit triggers |
| `21_CFG_playbooks_modules.sql` | Athena-CE's playbook engine rewritten to `CFG` (copy library → collection → workbook, answering, the views), plus CFGC's answer kinds: text, date, action, review, column mapping, sign-off |
| `22_CFG_load_ar_model.sql` | The **Accounts Receivable Model** master playbook (46 questions, 7 steps) in Cash for Growth Club's library; for the demo, Nova Forge's collection and the workbook "AR review Q4 2026", answered up to step 4.1 |
| `23_CFG_portal_data_views.sql` | The Data Harvester in the portal, read only: the latest validation counts, the client's columns and the rows with their result (`Portal_Data_*`), and the library list |
| `24_CFG_app_settings.sql` | App settings by area (first: SharePoint file storage), for Portal Admins in CFGC Administration only; secrets encrypted by the portal, never shown |
| `25_CFG_engine_v2_seed.sql` | Playbook engine v2: the AR Model in Cash for Growth Club's library, the AR ledger export report (fields + rules 3.00-3.09), Nova Forge's copy and workbook with its answers |
| `26_CFG_engine_v2_switchover.sql` | Clears the version 1 playbook data (the portal reads only the v2 views) |
| `build_cfg.ps1` | Runs them all in order. Safe to run again. |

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

| Organisation | Code | Reports into | Who works there |
|---|---|---|---|
| CFGC Administration | CFGAdmin | (its own) | Portal Admins: the whole system. No clients below it. |
| Cash for Growth Club | CFGClub | (its own) | The app admins. Owns the master playbook library. |
| Nova Forge | CFGNova | (its own) | Client |
| Nova Forge Spain | CFGNovaES | Nova Forge | Subsidiary |
| Nova Forge USA | CFGNovaUS | Nova Forge | Subsidiary |
| Seismic | CFGSeismic | (its own) | Client |
| EXN | CFGEXN | (its own) | Client |
| System | CFGSys | (internal) | |

**Who can reach what** (`CFG.GetAccessLevel`):

- **Portal Admins** (in CFGC Administration): every organisation. Rab Bassi (`CFGAdmin` / `rbassi`).
- **Cash for Growth Club**, the app admin organisation (System setting `Security / AppAdminOrganisation` = `CFGCLUB`): its Org Admins have full access to every organisation except CFGC Administration and System (records, settings, view as their people); its Users can read them. Nick Wright (`nwright`) and Rab Bassi (`rbassi`), both Org Admins.
- **Everyone else**: their own organisation, and for Org Admins the subsidiaries below it (Nova Forge's Org Admin works in Nova Forge Spain and USA).

A client added from Cash for Growth Club's page is its own organisation; one added from a client's page is its subsidiary. CFGC Administration has no clients.

## Sign-ins

People have no sign-in until one is created for them. Once the build has run with `CFG_PASSWORD_PEPPER` and the CFGC portal is up, a Portal Admin gives each person a sign-in from their page. Until then, from your own PowerShell window:

```sql
EXEC CFG.Logins_Manage 'CREATE', @inOrg = 'CFGADMIN', @inUser = 'rab@rtisan.co.uk';
EXEC CFG.Logins_SetPassword 'CFGADMIN', 'rbassi', @inPassword = N'<temporary password>', @inMustChange = 1;
```

## Playbooks

Cash for Growth Club owns the master **library**. A playbook is copied into a client's **collection**, and each piece of work on it is a **workbook**:

```sql
EXEC CFG.Playbooks_Library_Catalog_Manage 'CopyL2C', @inParm1 = '<Playbooks_LibraryID>', @inParm2 = '/Nova Forge', @inTitle = 'Accounts Receivable Model';
EXEC CFG.Playbooks_Library_Catalog_Manage 'CopyC2W', @inParm1 = '<Playbooks_CollectionID>', @inParm2 = 'AR review Q4 2026', @inStartDate = '2026-11-02', @inDueDate = '2026-12-18';
```

In the portal a workbook can be read as a **document** (one step at a time, the chosen question open for answering) or as a **grid** (every question in rows, grouped by step, with the answer beside the selected one). In the demo, uploading a file keeps only its name, and the system steps (import, checks, load) show their progress and then read the results already in the Data Harvester.

An organisation's data set is found by name for now: Nova Forge → `Nova_Forge_AR`. After a new data set is imported, run `EXEC CFG.Data_Rows_View_Build` so its rows appear.

## Data Harvester

The `DHS_` objects are the Data Harvester (CSV import → data stores). They are being reworked into a shared module; see the CFGC plan.
