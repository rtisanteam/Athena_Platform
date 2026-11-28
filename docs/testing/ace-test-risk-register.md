# Athena-CE test script: Risk Register 1.1 (passwords and accounts)

Status: version 1 (28 Nov 2026), Athena-CE 6.11.13.006. Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What this playbook checks

**R1.1 Phishing and account takeover:** the risk is rated (Low, Medium, High, Critical) with its likelihood, impact and
treatment. Version 1.1 adds the evidence for the likelihood: the password policy's change period and the directory
accounts report. An enabled account whose password is older than the policy allows, or was never set, is a finding,
with a risk by account type: **User 60 · Service 80 · Admin 100**. The report's risk is its highest finding:
100 Critical · 80 High · 50 or more Medium · otherwise Low. An old password on an admin account makes account takeover
more likely, so the findings support the likelihood you give.

## Before you start

| Item | |
|---|---|
| Portal | Athena-CE: http://192.168.4.3:5222 (server) or http://localhost:5222 (laptop) |
| Sign in as | **TF-DemoClient**, company code **ACETFDE**, an organisation administrator |
| Evidence (in ``docs/testing/samples/ace``) | ``Demo Client - Directory accounts 2026-11-28.csv``; the policy it is measured against is ``Demo Client - Password Policy IS-07.docx`` (change every 90 days) |

> **How an upload works.** A report goes through the data import: choose the file, give its **data date**, then **Upload
> and import**. The first time, its columns are new: the mapping screen proposes a field for each heading (they match the
> playbook's names), so save it. Then the panel below the question: **2 Checks and rows** (run the checks), **3 Column map
> and load** (confirm the columns, then **Load** with *Process after loading* ticked), **5 Processed data**: the report's
> **risk**, how many rows have **findings**, and the download.

## 1. Get the playbook

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | **Store**: find *Risk Register* | Version **1.1**, Published, by ACE-DemoClient | |
| 1.2 | Open it, then **Download** | It's in TF-DemoClient's **Library** as 1.1 (Configure) | |
| 1.3 | Library → the playbook → R1.1 | Each answer (Low, Medium, High, Critical) asks for likelihood, impact, treatment, the policy's days, the report's data date and the report | |
| 1.4 | **Create workbook** from it: name *Risk Register – account takeover demo* | The workbook opens on its risks | |

## 2. The risk and its evidence (R1.1 Phishing and account takeover)

| # | Step | Enter / Expected | Result |
|---|---|---|---|
| 2.1 | Rate R1.1 | **High** | |
| 2.2 | Likelihood (1 to 5) | **4** | |
| 2.3 | Impact (1 to 5) | **4** | |
| 2.4 | How the risk is treated | *IT Manager: enforce the 90-day policy on admin and service accounts, MFA for every account, by 31 Jan 2027* | |
| 2.5 | Policy: after how many days must a password be changed? | **90** (section 4 of the sample policy) | |
| 2.6 | Choose the report, give its data date, **Upload and import** | ``Demo Client - Directory accounts 2026-11-28.csv``, data date **28/11/2026**: 25 rows imported | |
| 2.7 | The mapping screen | Each heading proposed as a field (User name, Department, Role or title, Account type, Enabled, Password last changed, MFA enforced, Last sign-in, Leave date): save | |
| 2.8 | Tab 2: **Run the checks** | 25 rows checked | |
| 2.9 | Tab 3: confirm the column map, then **Load** with *Process after loading* ticked | Loaded and processed; tab 5 opens | |
| 2.10 | Tab 5, Processed data | **the report's risk: Critical**, **7 rows with findings** | |
| 2.11 | Notes tab | Each answer, the upload and the processing are in the notes history | |

**Expected findings** (data date 28 Nov 2026, the policy's 90 days; disabled accounts are never findings):

| Account | Type | Password age | Risk |
|---|---|---|---|
| adm.q.fraser | Admin | 120 days | **100** |
| svc.backup | Service | 400 days | **80** |
| svc.crm-sync | Service | 150 days | **80** |
| c.nguyen | User | 120 days | **60** |
| e.kowalski | User | 95 days | **60** |
| h.ali | User | 200 days | **60** |
| k.morris | User | never set | **60** |

Not findings: i.brennan (89 days), o.walsh (88) and svc.scanner (85) are inside 90; m.ahmed, p.ward, adm.p.ward and
svc.oldfax are disabled.

| # | Step | Expected | Result |
|---|---|---|---|
| 2.12 | Download the processed data | The 7 findings above, each with *Findings* and *Risk* | |
| 2.13 | The same download as a user who isn't an administrator | User names anonymised (User 0001 …); Department and Role or title still shown; tab 5 says so | |
| 2.14 | Does the evidence support the rating? | An admin password 120 days old (risk 100) supports **High** likelihood: note it in the treatment | |

## 3. Clean up

| # | Step | Expected | Result |
|---|---|---|---|
| 3.1 | Delete or retire the demo workbook | Gone from Workbooks | |
