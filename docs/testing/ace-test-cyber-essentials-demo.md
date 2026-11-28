# Athena-CE test script: Cyber Essentials Demo 1.1 (passwords and accounts)

Status: version 1 (28 Nov 2026), Athena-CE 6.11.13.006. Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What this playbook checks

**4.1 Password policy:** upload the policy, then answer what it says: the minimum length, what a password must contain,
after how many days it must be changed, and after how many failed attempts an account locks.

**4.1.b Unused accounts disabled:** the directory accounts report (one row per account), checked against the policy.
An enabled account whose password is older than the policy allows, or was never set, is a finding. Its risk depends on
the account type: **User 60 · Service 80 · Admin 100**. The report's risk is its highest finding: 100 Critical ·
80 High · 50 or more Medium · otherwise Low.

Cyber Essentials does not ask for passwords to be changed on a schedule, so this test answers the policy's days as **0**
(*only when compromised*): old passwords are then not findings, and only a password that was never set is.

## Before you start

| Item | |
|---|---|
| Portal | Athena-CE: http://192.168.4.3:5222 (server) or http://localhost:5222 (laptop) |
| Sign in as | **TF-DemoClient**, company code **ACETFDE**, an organisation administrator |
| Evidence (in ``docs/testing/samples/ace``) | ``Demo Client - Password Policy IS-07.docx`` (or the .pdf) and ``Demo Client - Directory accounts 2026-11-28.csv`` |

> **How an upload works.** A **document** (the policy) is kept on the answer as it is: choose it and it's uploaded, with a
> link to open it. A **report** goes through the data import: choose the file, give its **data date**, then **Upload and
> import**. The first time, its columns are new: the mapping screen proposes a field for each heading (they match the
> playbook's names), so save it. Then the panel below the question: **2 Checks and rows** (run the checks), **3 Column map
> and load** (confirm the columns, then **Load** with *Process after loading* ticked), **5 Processed data**: the report's
> **risk**, how many rows have **findings**, and the download.

## 1. Get the playbook

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | **Store**: find *Cyber Essentials Demo* | Version **1.1**, Published, by ACE-DemoClient | |
| 1.2 | Open it, then **Download** | It's in TF-DemoClient's **Library** as 1.1 (Configure) | |
| 1.3 | Library → the playbook → 4.1, then 4.1.b | 4.1's answers *Provided* and *In draft* ask for the document and the four policy settings; 4.1.b's *Meets the target* and *Close to the target* ask for the days, the report's data date and the report | |
| 1.4 | **Create workbook** from it: name *Cyber Essentials Demo – password demo* | The workbook opens on its questions | |

## 2. The policy (4.1 Password policy)

The sample policy is *Demo Client Ltd, Password Policy IS-07 v2.1*.

| # | Step | Enter | Result |
|---|---|---|---|
| 2.1 | Answer 4.1 | **Provided** | |
| 2.2 | Upload the document | ``Demo Client - Password Policy IS-07.docx``: it shows with a link that opens it | |
| 2.3 | Policy: the minimum number of characters | **12** (section 3 of the policy) | |
| 2.4 | Policy: what must a password contain? | **Letters, numbers and symbols** (section 3) | |
| 2.5 | Policy: after how many days must a password be changed? | **0** (Cyber Essentials: only when compromised) | |
| 2.6 | Policy: after how many failed attempts does an account lock? | **5** (section 5) | |
| 2.7 | Notes tab | Each answer and the upload are in the notes history | |

## 3. The directory report (4.1.b Unused accounts disabled)

| # | Step | Enter / Expected | Result |
|---|---|---|---|
| 3.1 | Answer 4.1.b | **Meets the target** | |
| 3.2 | The figure (days) | **45** | |
| 3.3 | Choose the report, give its data date, **Upload and import** | ``Demo Client - Directory accounts 2026-11-28.csv``, data date **28/11/2026**: 25 rows imported | |
| 3.4 | The mapping screen | Each heading proposed as a field (User name, Department, Role or title, Account type, Enabled, Password last changed, MFA enforced, Last sign-in, Leave date): save | |
| 3.5 | Tab 2: **Run the checks** | 25 rows checked | |
| 3.6 | Tab 3: confirm the column map, then **Load** with *Process after loading* ticked | Loaded and processed; tab 5 opens | |
| 3.7 | Tab 5, Processed data | **the report's risk: Medium**, **1 row with findings** | |
| 3.8 | Download the processed data | One finding: **k.morris** (User, password never set, risk 60). Old passwords are not findings: the policy says *only when compromised* | |
| 3.9 | The same download as a user who isn't an administrator | User names anonymised (User 0001 …); Department and Role or title still shown; tab 5 says so | |

## 4. Change the policy's answer (optional)

| # | Step | Expected | Result |
|---|---|---|---|
| 4.1 | 4.1: change *after how many days* to **90**, then tab 5 **Process again** | **Critical**, **7 rows**: adm.q.fraser (Admin 100); svc.backup and svc.crm-sync (Service 80); c.nguyen, e.kowalski, h.ali, k.morris (User 60) | |
| 4.2 | Change it back to **0**, **Process again** | Medium, 1 row (as 3.7) | |

## 5. Clean up

| # | Step | Expected | Result |
|---|---|---|---|
| 5.1 | Delete or retire the demo workbook | Gone from Workbooks | |
