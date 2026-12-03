# Athena-CE test script: CHAS End-to-End Delivery (NuadaAlliance) and the Timeline

Status: version 1 (3 Dec 2026), Athena-CE **6.11.13.016**. Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What this playbook does

It turns CHAS's *End to End Delivery Process v1.1 (November 2022)* diagram into a playbook. **A workbook is one project**,
taken through the six phases: **Need, Evaluation, Discovery, Delivery, Transition, Review and measurement**. That makes
37 activities and decision gates, each with the team the diagram's colour legend makes responsible.

- **An activity** is answered *Done*, *In progress*, *Not started* or *Not needed for this project*. It asks for its dates
  (started and completed, or planned start and finish), and on *Done* for the document the step produces (business case,
  discovery deck, RAID log …).
- **A decision gate** is answered *Approved*, *Waiting for a decision* or *Declined*. It asks for the decision date (or
  when it is due), who decided, and on *Declined* why and what happens next.
- **Data points** along the way: priority, Business Partner and Product Owner, estimated sprints, budget, sprints
  completed, change requests, warranty end, base value and value achieved.
- **The Timeline** (the Gantt chart): every step as a bar from its start to its finish, every decision as a diamond,
  grouped by phase, with a line for today. Late steps are outlined in red. Colour by status or by team (the diagram's
  colours).
- **Sample data:** *Fill it with sample answers* makes a believable project part-way through: the early steps done, one
  step late, the rest planned ahead.

## Before you start

| Item | |
|---|---|
| Portal | Athena-CE: http://192.168.4.3:5222 (server) |
| Version | The footer shows **6.11.13.016**. If not, install it: `install-portal.ps1 -Portal ACE` |
| Sign in as | **Pat Walsh**, NuadaAlliance's administrator: company code **ACENUAD**, user **pwalsh** (set the password first: Organisations → NuadaAlliance → Users → Pat Walsh → Create sign-in) |
| Or | **Rab Bassi**, company code **ACEADMIN** (Portal Admin), then **Organisations** → **NuadaAlliance** to work in it as its administrator |

> **Dates in the sample are relative to today.** A sample project made today and one made next week have different
> dates; what stays the same is the shape (steps done in the past, one late, the rest ahead). The steps below say what
> to look for, not exact dates.

## 1. The playbook in the Library

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | NuadaAlliance → **Library** | **CHAS End-to-End Delivery**, version 1.0, Draft | |
| 1.2 | Open it | *37 questions*, in six sections: **1 Need** (4), **2 Evaluation** (6), **3 Discovery** (6), **4 Delivery** (14), **5 Transition** (5), **6 Review and measurement** (2) | |
| 1.3 | Step **1.2** *Does the opportunity warrant a project?* | A gate: *Approved / Waiting for a decision / Declined / Not needed*; responsible *Any team*; guidance *If it does not warrant a project, raise a change request (CR) instead* | |
| 1.4 | Step **3.3** *Technical discovery* | Responsible *PMO (Business Partner)*; the guidance lists the diagram's checklist (technical lead, governance, technical design, MVP, security assessment, estimates, capacity plan, delivery plan, user stories) | |
| 1.5 | Its answers | *Done* asks for *Started on*, *Completed on* (required), the discovery deck upload, estimated sprints, budget (£) and the MVP; *In progress* asks for *Started on*, *Planned finish* and *Who is doing it?* | |
| 1.6 | Step **2.3** *Project Board: review, approve and prioritise* | Responsible *Project Board*; *Approved* asks for a **Priority** (Critical, High, Medium, Low) | |
| 1.7 | Step **6.2** *Value achieved against the business case* | *On target* / *Below target: corrective action applied* / *Not measured yet*, asking for the value achieved (£ a year) and the review date | |

## 2. A sample project

| # | Step | Expected | Result |
|---|---|---|---|
| 2.1 | Library → the playbook → **Actions** → **Create workbook**: name *CHAS sample project*; tick **Fill it with sample answers** | The warning about made-up answers shows; the workbook opens | |
| 2.2 | Its page | A **Sample data** chip; buttons **Executive summary** and **Timeline** | |
| 2.3 | The questions | All 37 answered: steps through 4.5 *Done*, **4.6** and **4.7** *In progress*, then *Not started*; gates after 4.10 *Waiting for a decision*; **2.2** *Business case revised* **Not needed** | |
| 2.4 | Open **3.3** *Technical discovery* | *Done*, with started and completed dates, **Estimated sprints 6**, **Budget 85000** | |
| 2.5 | Open **4.7** *Sprints* | *In progress*, **Sprints completed 4** | |
| 2.6 | Open **2.3** | *Approved*, with a decision date and a priority | |
| 2.7 | **Executive summary** | About **61% achieved**, **Amber**; the radar by phase; no high risks | |

## 3. The Timeline

On the sample project: **Timeline**.

| # | Step | Expected | Result |
|---|---|---|---|
| 3.1 | The counts at the top | **21 done**, **2 in progress**, **6 waiting**, **7 not started**, **1 not needed**, and **1 late** in red | |
| 3.2 | The chart | Six phase bands (Need … Review and measurement); a bar for each activity, a diamond for each decision; month lines across the top | |
| 3.3 | The done steps | Green bars, one after another, all ending before today | |
| 3.4 | The dashed red **today** line | It falls among the Delivery steps, by 4.6 and 4.7 | |
| 3.5 | **4.6 Backlog prioritised** | Blue (in progress), **outlined in red**: its planned finish was a few days ago | |
| 3.6 | The gates 4.11 to 5.1 | Amber diamonds (waiting), two days apart, after today | |
| 3.7 | Point at a bar or a diamond | Its name, dates and answer appear | |
| 3.8 | **Colour by: Team** | The bars take the CHAS legend's colours: Project Board green, PMO light blue, Product Manager amber, Development blue, UAT red, CAB and Release purple, Sales and Marketing peach, any team grey; a key above the chart | |
| 3.9 | **Late** (below the chart) | **4.6 Backlog prioritised**, with its date | |
| 3.10 | **Coming up** | Whatever is due in the next two weeks (e.g. **4.7 Sprints**), or *Nothing due in the next two weeks* | |
| 3.11 | **Print** | The chart and lists on paper (landscape fits best), no menu or buttons | |
| 3.12 | **Back to the workbook** | The workbook page | |

## 4. A project answered by hand

| # | Step | Enter / Expected | Result |
|---|---|---|---|
| 4.1 | **Create workbook** (no sample answers): *CHAS test project* | A workbook with nothing answered; **Timeline** shows every step as *no dates* | |
| 4.2 | **1.1** *Done*: started 1st of last month, completed the 5th; describe the need | Saved | |
| 4.3 | **1.2** *Approved*: decision date the 6th of last month | Saved | |
| 4.4 | **1.3** *Done*: dates the 7th to the 20th of last month; **upload a document** as the business case | Saved, with the document | |
| 4.5 | **2.1** *Declined*: decision date last week; why: *needs a clearer benefit* | Saved (the reason is required) | |
| 4.6 | **2.2** *In progress*: started last week, planned finish **yesterday** | Saved | |
| 4.7 | **2.3** *Waiting for a decision*: due **next week** | Saved | |
| 4.8 | **2.4** *Not needed for this project*: why: *set up already* | Saved | |
| 4.9 | **Timeline** | 1.1 and 1.3 green bars; 1.2 a green diamond; **2.1 a red diamond** (declined); **2.2 blue, outlined red, and listed as Late**; **2.3 an amber diamond next week, listed under Coming up**; 2.4 *not needed* (no bar) | |
| 4.10 | **Executive summary** | 2.1 (declined) is among the **risks that need attention** (High) | |
| 4.11 | Change **2.2** to *Done*, completed today; reopen the **Timeline** | 2.2 is green and no longer late | |

## 5. Sample data on other playbooks (a fix in this version)

Until now, *Fill it with sample answers* filled in only the **first** question's details (its dates, names and
figures); every other question got an answer but empty details. This version fills them all.

| # | Step | Expected | Result |
|---|---|---|---|
| 5.1 | In any organisation with **Cyber Essentials Demo** (or NIST SP 800-171) in its Library: **Create workbook** with **Fill it with sample answers** | Created | |
| 5.2 | Open a few questions **past the first** | Their dates, text and numbers are filled in, not just the answer | |
| 5.3 | Its **Executive summary** | As before (most met, some partly, a few gaps) | |

## 6. Tidy up

| # | Step | Expected | Result |
|---|---|---|---|
| 6.1 | Each test workbook → **Actions** → **Delete workbook** (two confirmations) | Gone from Workbooks; the playbook stays in the Library | |

## Notes

| When | What happened |
|---|---|
| | |
| | |
| | |
