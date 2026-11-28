# Athena-CE test script: passwords and accounts (playbooks 1.1)

Status: version 2 (28 Nov 2026): uploads work in Athena-CE 6.11.13.006 (the data import, as CFGC's). Uses the 1.1 Store playbooks (sql/53) and the sample evidence in
[samples/ace](samples/ace). Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What 1.1 added (the same pattern in every playbook)

| Playbook | The policy: upload, then three questions | The directory report and its check |
|---|---|---|
| ISO/IEC 27001:2022 | A.5.17 Authentication information | A.5.16 Identity management (privileged accounts, A.8.2, are the Admin line of the check) |
| Cyber Essentials Demo | 4.1 Upload your password policy | 4.1.b Unused accounts |
| Risk Register | R1.1 Phishing and account takeover: the policy's change period | R1.1: the report, so the likelihood is judged on evidence |
| Cyber Essentials | E6 (already there: the policy and its questions) | E5 (already there); now also Department and Role or title |

**The three policy questions** (after the policy is uploaded):
1. **Complexity**: the minimum number of characters, and what a password must contain.
2. **Forced change**: after how many days a password must be changed (0 = only when it's known or suspected to be compromised).
3. **Lockout**: failed attempts before the account locks.

**The directory report** (one row per account): User name, Department, Role or title, Account type (User, Service or Admin), Enabled, Password last changed (and MFA enforced, Last sign-in where you have them).
The **user name is personal data**: administrators see it, everyone else sees it anonymised (User 0001 …).

**The check**: an enabled account whose password is older than the policy allows, or was never set, is a finding.
Its risk depends on the account type: **User 60 · Service 80 · Admin 100** (6, 8 and 10 out of 10). The report's risk
is its highest finding, in bands: 100 Critical · 80 High · 50 Medium · otherwise Low.

## Before you start

| Item | |
|---|---|
| Portal | Athena-CE: http://192.168.4.3:5222 (server) or http://localhost:5222 (laptop) |
| Sign in as | **TF-DemoClient**, company code **ACETFDE**, an organisation administrator |
| Evidence | `samples/ace/Demo Client - Password Policy IS-07.docx` (also as .pdf), `samples/ace/Demo Client - Directory accounts 2026-11-28.csv`, and for Cyber Essentials (section 5) the eight other reports in `samples/ace` |

> **How an upload works.** A **document** (the policy) is kept on the answer as it is: choose it and it's uploaded, with a
> link to open it. A **report** goes through the data import, as in CFGC: choose the file, give its **data date**, then
> **Upload and import**. The first time, its columns are new to your organisation: the mapping screen proposes a field for
> each heading (they match the playbook's names), so save it. Then the panel below the question: **2 Checks and rows**
> (run the checks), **3 Column map and load** (confirm the columns, then **Load** with *Process after loading* ticked),
> **5 Processed data**: the report's **risk**, how many rows have **findings**, and the download (each row's findings and risk).
## 1. Get the playbook

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | **Store**: find *ISO/IEC 27001:2022 Information Security* | Version **1.1**, Published, by ACE-DemoClient | |
| 1.2 | Open it, then **Download** | It's in TF-DemoClient's **Library** as 1.1 (Configure) | |
| 1.3 | Library → the playbook → A.5.17, then A.5.16 | A.5.17's answers *Fully implemented* and *Partially implemented* ask for the policy and its four settings; A.5.16's ask for the report's data date and the report | |
| 1.4 | The playbook's **Rules** (or Notes) | 12 rules on the directory report: 8 fields, 2 calculations, the check (User 60, Service 80, Admin 100), the risk band | |
| 1.5 | **Create workbook** from it: name *ISO 27001 – password demo* | The workbook opens on its questions | |

## 2. The policy (A.5.17 Authentication information)

The sample policy is *Demo Client Ltd, Password Policy IS-07 v2.1*. What it says, and so what to enter:

| # | Step | Enter | Result |
|---|---|---|---|
| 2.1 | Answer A.5.17 | **Fully implemented** | |
| 2.2 | Upload the password policy | `Demo Client - Password Policy IS-07.docx` | |
| 2.3 | Policy: minimum number of characters | **12** (section 3) | |
| 2.4 | Policy: what must a password contain? | **Letters, numbers and symbols** (section 3) | |
| 2.5 | Policy: after how many days must a password be changed? | **90** (section 4) | |
| 2.6 | Policy: failed attempts before an account locks | **5** (section 5) | |
| 2.7 | Notes tab | Each answer is in the notes history | |

## 3. The directory report (A.5.16 Identity management)

| # | Step | Enter | Result |
|---|---|---|---|
| 3.1 | Answer A.5.16 | **Fully implemented** | |
| 3.2 | Data date of the directory report | **28/11/2026** | |
| 3.3 | Upload the directory accounts report (the data date is asked for after choosing it) | `Demo Client - Directory accounts 2026-11-28.csv` (25 accounts) | |
| 3.4 | The columns: save the proposed mapping, run the checks (tab 2), confirm the column map and **Load** with *Process after loading* ticked (tab 3) | All 9 matched: User name, Department, Role or title, Account type, Enabled, Password last changed, MFA enforced, Last sign-in, Leave date | |

**Expected findings** with the policy's 90 days (data date 28 Nov 2026; disabled accounts are never findings):

| Account | Type | Password age | Finding | Risk |
|---|---|---|---|---|
| adm.q.fraser | Admin | 120 days | older than 90 | **100** |
| svc.backup | Service | 400 days | older than 90 | **80** |
| svc.crm-sync | Service | 150 days | older than 90 | **80** |
| c.nguyen | User | 120 days | older than 90 | **60** |
| e.kowalski | User | 95 days | older than 90 | **60** |
| h.ali | User | 200 days | older than 90 | **60** |
| k.morris | User | never set | never set | **60** |

**7 findings** (1 admin, 2 service, 4 user) → the report's risk is **Critical** (its highest finding is 100).
Not findings, and why: i.brennan (89 days) and o.walsh (88) are inside 90; svc.scanner (85) is inside 90;
m.ahmed, p.ward, adm.p.ward and svc.oldfax are disabled.

| # | Step | Expected | Result |
|---|---|---|---|
| 3.5 | Tab 5, Processed data | **the report's risk: Critical**, **7 row(s) with findings**; the download has each row's *Findings* and *Risk* (the 7 above) | |
| 3.6 | Download the processed data as an organisation administrator | User names shown (adm.q.fraser …) | |
| 3.7 | The same download as a user who isn't an administrator | User names anonymised (User 0001 …, the same name always the same number); Department, Role or title still shown; tab 5 says so | |

## 4. The same evidence in the other playbooks

Each one shows the policy is measured as the client states it.

| # | Playbook | Answers | Expected | Result |
|---|---|---|---|---|
| 4.1 | **Cyber Essentials Demo** 1.1 | 4.1 **Provided**: upload the policy; 12, letters numbers and symbols, **0** (the scheme doesn't ask for forced changes), 5. 4.1.b **Meets the target** (or *Close to the target*): data date 28/11/2026 and the report | Only **k.morris** (never set, User 60): risk **Medium**. Old passwords aren't findings when the policy says *only when compromised* | |
| 4.2 | **Risk Register** 1.1 | R1.1: change period **90**, data date 28/11/2026 and the report | The same 7 findings, **Critical**: the evidence for R1.1's likelihood (an old admin password makes account takeover more likely) | |
| 4.3 | **Cyber Essentials** 1.1 | E5: unused days 45, password age without MFA **90**, data date, the report | E5's check counts only accounts **without MFA**: e.kowalski (User 60), h.ali (User 60), svc.backup and svc.crm-sync (Service 80) → **High** | |

## 5. Cyber Essentials: every evidence report

The full **Cyber Essentials** 1.1 asks for eight more reports. Each sample, taken on 28 Nov 2026, has findings planted.
Answer the setting each check is measured against, then upload the report with data date **28/11/2026**.
A finding's risk: 100 Critical · 80 High · 50–60 Medium · below that Low; the report's risk is its highest finding.

| # | Question | Setting to answer | Report (`samples/ace/Demo Client - … 2026-11-28.csv`) | Expected findings | Report risk | Result |
|---|---|---|---|---|---|---|
| 5.1 | A4 Devices in scope | – | Device inventory (10 devices) | LT-003 Windows 10, support ended (100); LT-005 not seen for 45 days (40); DT-002 no owner (40) | **Critical** | |
| 5.2 | B4 Inbound rules approved | reviewed every **365** days | Firewall rules (8) | Remote desktop: admin service open to the internet (100); Mail relay: no business reason (80); VPN not reviewed for 500 days (40); Firewall admin never reviewed (40) | **Critical** | |
| 5.3 | C6 Device locking | locks after **15** minutes | Device configuration (8) | LT-003 no screen lock (60); LT-005 auto-run on (60); DT-001 default accounts on (60); DT-002 no lockout (60); LT-004 locks after 30 minutes (40) | **Medium** | |
| 5.4 | D1 Licensed and supported software | – | Installed software (8) | LT-003 Adobe Flash Player and SV-001 SQL Server 2014, support ended (100 each); DT-001 Sage 50 unlicensed (60) | **Critical** | |
| 5.5 | D3 Critical updates within 14 days | installed within **14** days | Update compliance (7) | LT-003 critical update after 30 days (100); LT-005 high update not installed after 20 days (80); DT-002 low update after 45 days (40) | **Critical** | |
| 5.6 | E3 Admin rights | – | Admin accounts (6) | adm.r.singh admin with email or web (100); g.hughes email or web and admin rights on an everyday account (100); adm.backup no MFA (100); adm.contractor not approved (40) | **Critical** | |
| 5.7 | E5 Leavers and unused accounts | unused **45** days; password age without MFA **90** | Directory accounts (25) | e.kowalski, h.ali (User 60); svc.backup, svc.crm-sync (Service 80) – old passwords without MFA | **High** | |
| 5.8 | E8 Multi-factor authentication | – | MFA registration (8) | adm.r.singh admin without MFA (100); e.kowalski not enforced (80); svc.crm-sync service without MFA (60); h.ali SMS only (30) | **Critical** | |
| 5.9 | F1 Anti-malware | – | Anti-malware status (7) | LT-003 protection off, not scanning, definitions 30 days old (100); LT-004 not scanning on access (80); LT-005 definitions 12 days old (60) | **Critical** | |
| 5.10 | E3, E5, E8 downloads as a user who isn't an administrator | – | – | User names anonymised in each (Device inventory's *Owner* too) | – | |

## 6. Clean up

| # | Step | Expected | Result |
|---|---|---|---|
| 6.1 | Delete or retire the demo workbook(s) | Gone from Workbooks | |