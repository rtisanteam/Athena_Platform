# Athena-CE test script: Cyber Essentials 1.1 (every evidence report)

Status: version 1 (28 Nov 2026), Athena-CE 6.11.13.006. Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What this playbook checks

The full Cyber Essentials checklist asks for a password policy (E6) and nine system reports. Each report is checked
row by row: a row that fails a check is a finding with a risk value, and the report's risk is its highest finding:
**100 Critical · 80 High · 50 or more Medium · below that Low**. Some checks are measured against what you answer
(e.g. how often firewall rules are reviewed), so the organisation is held to what it says it does.

User names and device owners are personal data: administrators see them; everyone else sees them anonymised.

## Before you start

| Item | |
|---|---|
| Portal | Athena-CE: http://192.168.4.3:5222 (server) or http://localhost:5222 (laptop) |
| Sign in as | **TF-DemoClient**, company code **ACETFDE**, an organisation administrator |
| Evidence (in ``docs/testing/samples/ace``) | ``Demo Client - Password Policy IS-07.docx`` (or .pdf) and nine reports, ``Demo Client - <report> 2026-11-28.csv``: Device inventory, Firewall rules, Device configuration, Installed software, Update compliance, Admin accounts, Directory accounts, MFA registration, Anti-malware status |
| Every report's data date | **28/11/2026** |

> **How an upload works.** A **document** (the policy) is kept on the answer as it is: choose it and it's uploaded, with a
> link to open it. A **report** goes through the data import: choose the file, give its **data date**, then **Upload and
> import**. The first time, its columns are new: the mapping screen proposes a field for each heading (they match the
> playbook's names), so save it. Then the panel below the question: **2 Checks and rows** (run the checks), **3 Column map
> and load** (confirm the columns, then **Load** with *Process after loading* ticked), **5 Processed data**: the report's
> **risk**, how many rows have **findings**, and the download (each row's findings and risk).
> **For every report below, do these same steps (a–e):** a. answer the question **Yes, fully in place**; b. answer its
> settings; c. upload the report with data date 28/11/2026 and save the proposed mapping; d. run the checks (tab 2) and
> **Load** with *Process after loading* ticked (tab 3); e. read tab 5 and download the processed data.

## 1. Get the playbook

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | **Store**: find *Cyber Essentials* | Version **1.1**, Published, by ACE-DemoClient | |
| 1.2 | Open it, then **Download** | It's in TF-DemoClient's **Library** as 1.1 (Configure) | |
| 1.3 | **Create workbook** from it: name *Cyber Essentials – evidence demo* | The workbook opens on sections A to G | |

## 2. Passwords (E6 Password rules, E7 Password changes)

| # | Step | Enter | Result |
|---|---|---|---|
| 2.1 | Answer E6 | **Yes, fully in place** | |
| 2.2 | Upload the password policy | ``Demo Client - Password Policy IS-07.docx``: it shows with a link that opens it | |
| 2.3 | Minimum password length | **12** | |
| 2.4 | Are common or breached passwords blocked? | **Yes, automatically** | |
| 2.5 | How is password guessing limited? | **Lockout after 10 or fewer attempts** | |
| 2.6 | Answer E7, then *When must passwords be changed?* | **Yes, fully in place**, then **On a fixed schedule as well** (the policy forces a change every 90 days) | |

## 3. The reports

Do steps a–e for each. The settings in the third column are what the checks measure against.

| # | Question | Settings to answer | Report | Expected findings | Report risk | Result |
|---|---|---|---|---|---|---|
| 3.1 | **A4** Devices in scope | personal devices: **No** | Device inventory (10 devices) | LT-003 Windows 10, support ended (100); LT-005 not seen for 45 days (40); DT-002 no owner (40) | **Critical** | |
| 3.2 | **B4** Inbound rules approved | reviewed at least every **365** days | Firewall rules (8 rules) | Remote desktop: admin service open to the internet (100); Mail relay: no business reason (80); VPN not reviewed for 500 days (40); Firewall admin never reviewed (40) | **Critical** | |
| 3.3 | **C6** Device locking | lock after at most **15** minutes | Device configuration (8 devices) | LT-003 no screen lock (60); LT-005 auto-run on (60); DT-001 default accounts on (60); DT-002 no lockout (60); LT-004 locks after 30 minutes (40) | **Medium** | |
| 3.4 | **D1** Licensed and supported software | – | Installed software (8 programs) | LT-003 Adobe Flash Player and SV-001 SQL Server 2014, support ended (100 each); DT-001 Sage 50 unlicensed (60) | **Critical** | |
| 3.5 | **D3** Critical updates within 14 days | installed within **14** days | Update compliance (7 updates) | LT-003 critical update after 30 days (100); LT-005 high update not installed after 20 days (80); DT-002 low update after 45 days (40) | **Critical** | |
| 3.6 | **E3** Admin rights | – | Admin accounts (6 accounts) | adm.r.singh admin with email or web (100); g.hughes email or web, and admin rights on an everyday account (100); adm.backup no MFA (100); adm.contractor not approved (40) | **Critical** | |
| 3.7 | **E5** Leavers and unused accounts | unused **45** days; password age without MFA **90** days | Directory accounts (25 accounts) | old passwords on accounts without MFA: e.kowalski and h.ali (User 60); svc.backup and svc.crm-sync (Service 80) | **High** | |
| 3.8 | **E8** Multi-factor authentication | – | MFA registration (8 accounts) | adm.r.singh admin without MFA (100); e.kowalski not enforced (80); svc.crm-sync service without MFA (60); h.ali SMS only (30) | **Critical** | |
| 3.9 | **F1** Anti-malware on every device | product: **Microsoft Defender** | Anti-malware status (7 devices) | LT-003 protection off, not scanning, definitions 30 days old (100); LT-004 not scanning on access (80); LT-005 definitions 12 days old (60) | **Critical** | |

Why E5 differs from ISO 27001 with the same file: the scheme does not ask for forced changes, so E5 counts an old
password only on an account **without MFA** (accounts with MFA are fine). The 90-day policy itself (E7) is recorded,
not checked against every account.

## 4. Personal data

| # | Step | Expected | Result |
|---|---|---|---|
| 4.1 | Download the processed data of E3, E5 and E8 as an organisation administrator | User names shown | |
| 4.2 | The same downloads as a user who isn't an administrator | User names anonymised (User 0001 …, the same name always the same number); tab 5 says so | |
| 4.3 | A4's download as a user who isn't an administrator | Device owners anonymised too | |

## 5. Change a setting (optional)

| # | Step | Expected | Result |
|---|---|---|---|
| 5.1 | C6: change the lock minutes to **30**, then tab 5 **Process again** | LT-004 is no longer a finding: 4 findings, still **Medium** | |
| 5.2 | D3: change the days to **45**, **Process again** | LT-003 (30 days) and LT-005 (not installed after 20 days) are inside 45; only DT-002 remains (a low update after 45 days: over 30, 40): **Low** | |

## 6. Clean up

| # | Step | Expected | Result |
|---|---|---|---|
| 6.1 | Delete or retire the demo workbook | Gone from Workbooks | |
