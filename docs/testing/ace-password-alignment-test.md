# Athena-CE test script: passwords and accounts (playbooks 1.1)

Status: version 1 (28 Nov 2026). Uses the 1.1 Store playbooks (sql/53) and the sample evidence in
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
| Evidence | `samples/ace/Demo Client - Password Policy IS-07.docx` (also as .pdf) and `samples/ace/Demo Client - Directory accounts 2026-11-28.csv` |

> **Uploads in Athena-CE:** on the new engine, Athena-CE doesn't take files yet: an Upload item shows *Files cannot be
> uploaded in Athena-CE yet*. Steps marked **(upload)** can be run once it does: a file store for documents like the
> policy, and the data import (the same as CFGC's) for the directory report, which runs the check. Every answer and
> policy setting can be entered today.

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
| 2.2 | **(upload)** Upload the password policy | `Demo Client - Password Policy IS-07.docx` | |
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
| 3.3 | **(upload)** Upload the directory accounts report | `Demo Client - Directory accounts 2026-11-28.csv` (25 accounts) | |
| 3.4 | **(upload)** Its columns match the report's fields by name | All 9 matched: User name, Department, Role or title, Account type, Enabled, Password last changed, MFA enforced, Last sign-in, Leave date | |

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
| 3.5 | **(upload)** The findings | The 7 above, each with its risk | |
| 3.6 | **(upload)** As an organisation administrator | User names shown (adm.q.fraser …) | |
| 3.7 | **(upload)** As a user who isn't an administrator | User names anonymised (User 0001 …); Department, Role or title still shown | |

## 4. The same evidence in the other playbooks

Each one shows the policy is measured as the client states it.

| # | Playbook | Answers | Expected | Result |
|---|---|---|---|---|
| 4.1 | **Cyber Essentials Demo** 1.1 | 4.1 **Provided**: upload the policy; 12, letters numbers and symbols, **0** (the scheme doesn't ask for forced changes), 5. 4.1.b **Meets the target** (or *Close to the target*): data date 28/11/2026 and the report | Only **k.morris** (never set, User 60): risk **Medium**. Old passwords aren't findings when the policy says *only when compromised* | |
| 4.2 | **Risk Register** 1.1 | R1.1: change period **90**, data date 28/11/2026 and the report | The same 7 findings, **Critical**: the evidence for R1.1's likelihood (an old admin password makes account takeover more likely) | |
| 4.3 | **Cyber Essentials** 1.1 | E5: unused days 45, password age without MFA **90**, data date, the report | E5's check counts only accounts **without MFA**: e.kowalski (User 60), h.ali (User 60), svc.backup and svc.crm-sync (Service 80) → **High** | |

## 5. Clean up

| # | Step | Expected | Result |
|---|---|---|---|
| 5.1 | Delete or retire the demo workbook(s) | Gone from Workbooks | |
