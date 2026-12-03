# QwikWins test script: courses and apps, the forms builder and summaries

Status: version 1 (3 Dec 2026), QwikWins **6.11.13.019**. Tick each step; note anything odd with the time it happened.
Result codes: ✔ works · ✘ fails (write what happened) · – not tried.

## What this covers

- **Organisations and branding:** John Elford (QWSJEO) and the JE-Recovery Learning System community (QWSJERLS), their
  logos on the dashboard and at the foot of the sidebar.
- **A member's view (stage 2):** the member's dashboard, **Courses and apps**, taking the Change Blockers diagnostic page
  by page, ranking, saving and carrying on, the personal summary and **My results**.
- **The administrator's view:** responses, a person's summary and the **group summary**.
- **The forms builder (stage 3):** questions, options, scoring formulas, preview, and bringing workbooks up to date.
- **The chart designer (stage 4):** personal and group summaries designed on the form.

## Before you start

| Item | |
|---|---|
| Portal | QwikWins: http://192.168.4.3:5252 (server) |
| Version | The footer shows **QwikWins 6.11.13.019**. If not, install it: `install-portal.ps1 -Portal QWS` |
| Administrator | **Rab Bassi** (QWS_Admin, Portal Admin): open **John Elford** from Organisations to work as its administrator, or **John Elford** himself: code **QWSJEO**, user **jelford** |
| Members | **Annie User**: code **QWSJERLS**, user **auser** · **John Elford-Client**: code **QWSJERLS**, user **jelfordclient** |
| Passwords | Set each one on the user's page first (Organisations → the organisation → Users → the person → Create sign-in) |

> **Two browsers make this easier.** Keep the administrator signed in in one browser (or a private window) and a member
> in the other, so you can change something as the administrator and see it straight away as the member.

> **Viewing as someone (a persona) only looks.** It shows that person's screens, but it never answers for them: to take
> anything as Annie, sign in as Annie.

## 1. Organisations and branding

| # | Step | Expected | Result |
|---|---|---|---|
| 1.1 | As the administrator, open **Organisations** | **John Elford** (QWSJEO) with **JE-Recovery Learning System** (QWSJERLS) below it; **Acme Cafes Ltd** inactive | |
| 1.2 | Open **John Elford** | The JE logo top left; the JE logo at the foot of the sidebar, above the version | |
| 1.3 | Its **Dashboard** | The JE logo before the word *Dashboard* and the welcome | |
| 1.4 | Open **JE-Recovery Learning System** | The RLS logo top left and before *Dashboard*; the **JE** logo at the foot of the sidebar (John's organisation owns it) | |

## 2. A member's view (Annie)

Sign in as **Annie User** (QWSJERLS).

| # | Step | Expected | Result |
|---|---|---|---|
| 2.1 | Look at the menu | Only **Dashboard**, **Courses and apps** and **My results**: no Library, Workbooks, Store or Admin | |
| 2.2 | The **Dashboard** | The RLS logo and *Welcome, Annie*; tiles **In progress**, **Completed**, **Courses and apps available**; *Not tried yet* lists the Change Blockers diagnostic (or *Completed*, if she has taken it) | |
| 2.3 | **Courses and apps** | A card for **Change Blockers diagnostic**: *App*, **Free**, *19 questions*, *about 10 minutes*, *John Elford* | |
| 2.4 | **More about it** on the card | The full description opens; **Less** closes it | |
| 2.5 | **Start** (or **Take it again**) | A tick appears: *I agree to my answers being kept, and used to prepare my summary and by John Elford to support me*. **Begin** stays greyed until it is ticked | |
| 2.6 | Tick it, **Begin** | The form opens on page 1 of 4: *Contact information*, then name, email and work position | |
| 2.7 | Press **Next** without answering | The three questions are marked in red: *This needs an answer* / *Choose one*; it stays on page 1 | |
| 2.8 | Answer them, **Next** | Page 2: *Before we start* (text only) | |
| 2.9 | **Next** | Page 3: the 15 scenarios. Each shows the situation only, never the blocker's name | |
| 2.10 | Scenario 1 (*You wake up on a Sunday …*): drag **"I notice my first reaction …"** to the top, then **"I decline …"** into second place | The options renumber 1, 2, 3 and turn teal: the order is taken | |
| 2.11 | Scenario 2: use the **arrows** instead: put **"I treat the week as useful information …"** first and **"I acknowledge the week …"** second | Same as 2.10 | |
| 2.12 | Scenario 3: press **This order is right** without moving anything | The order is taken as shown | |
| 2.13 | Leave scenarios 4 to 15 untouched and press **Next** | Each untouched one is marked: *Put these in order (or keep the order shown) to carry on* | |
| 2.14 | Order scenarios 4 to 7, then **Save and finish later** | *Saved: carry on whenever you like*; back on Courses and apps, with a **Carry on where you left off** strip showing how far | |
| 2.15 | The **Dashboard** | *In progress* is 1; **Started** shows it with **Carry on** | |
| 2.16 | **Carry on** | It reopens on page 3 with the order you gave kept | |
| 2.17 | Finish every scenario, **Next**, write some feedback, **Submit** | The summary opens | |
| 2.18 | The summary | A radar of the 15 blockers on a scale of 7.2; *At a glance* (strongest three, three to focus on, band counts); a card per blocker, weakest first, each with its band, *What this says about you* and *What to try* | |
| 2.19 | Find **Low Emotional Capacity** | **7.2**, **Thriving** (6 for the option ranked first + 0.3 × 4 for the second) | |
| 2.20 | Find **All-or-Nothing Thinking** | **7.2**, **Thriving** | |
| 2.21 | **About …** under a card | The blocker's summary and *A helpful response* open | |
| 2.22 | **Print** | A clean printout: no menu, no buttons, the cards kept whole | |
| 2.23 | **My results** | The result, with its band counts and **View summary** | |
| 2.24 | **Courses and apps** → **Take it again**, and this time put **"I agree straight away …"** first and **"I decline …"** second in scenario 1 | After submitting, **Low Emotional Capacity** is **3.2**, **Emerging** | |
| 2.25 | **My results** | Two results, newest first; the newer says *attempt 2* | |
| 2.26 | The **Dashboard** | *Completed* is 2; both listed under **Completed** | |

## 3. The administrator's view

Sign in as **John Elford** (QWSJEO), or open John Elford from Organisations as Rab.

| # | Step | Expected | Result |
|---|---|---|---|
| 3.1 | The menu | **Courses and apps** with Library, Workbooks and the rest (the full menu) | |
| 3.2 | **Courses and apps** | The card shows *Taken by n people*, with **Responses** and **Its design** | |
| 3.3 | **Responses** | Counts of submitted, in progress and people; then the **Group summary** above the list of each person | |
| 3.4 | The group summary | Tiles: people, overall, strongest, weakest; a radar of the **average** scores; a stacked bar of how people spread across the bands; a table with average, lowest and highest | |
| 3.5 | Check it counts people once | Annie took it twice (2.24): she counts **once**, with her **latest** result (Low Emotional Capacity 3.2) | |
| 3.6 | A person's **Summary** in the list | Their summary opens, headed *Annie User's summary*; **All responses** goes back | |

## 4. The forms builder

As the administrator: **Library** → **Change Blockers diagnostic** → **Forms builder** (or **Its design** on the card).

> **Changes are made to the design, not straight to what people take.** People take the workbook made from the design.
> A change reaches them only when you bring the workbooks up to date (step 4.14). Undo any test changes the same way.

| # | Step | Expected | Result |
|---|---|---|---|
| 4.1 | Open the builder | Five tabs: **Questions** (21), **Scoring** (15), **Summaries**, **Preview**, **Workbooks** (1). On Questions: the palette on the left, the form by page in the middle, the properties on the right | |
| 4.2 | Click question **4** | Its properties: type *Ranking*, its wording, *Counts towards: Low Emotional Capacity*, required; its three options with scores 2, 4 and 6 | |
| 4.3 | Open an option's arrow | Its band, tendency, pattern and strategy | |
| 4.4 | Change an option's wording (e.g. add *(test)*) | The option is marked as changed; **Save options (1)** lights up. Save it | |
| 4.5 | Change the question's wording; **Save** | *Saved.*; the form shows the new wording | |
| 4.6 | Drag **Short text** from the palette onto question 4 | A new question appears just after it, selected | |
| 4.7 | Drag the new question to the end of the form | It moves to the end | |
| 4.8 | Change its type to **Agree scale**, give it wording, **Save** | It shows *Agree scale* | |
| 4.9 | Click **Agree scale** in the palette | A new one is added with the five usual options (*Strongly disagree* to *Strongly agree*, scored 1 to 5) | |
| 4.10 | Delete both new questions (**Delete**, then confirm) | They are gone | |
| 4.11 | **Preview** | The form as members see it, page by page; you can answer and drag; *Submit* is greyed (nothing is saved) | |
| 4.12 | **Preview** → page 3, scenario 1 | Your changed wording from 4.4 and 4.5 | |
| 4.13 | **Workbooks** | The workbook, how many have started and submitted | |
| 4.14 | Tick the box, **Bring them up to date** | *The workbooks are up to date with the design.* | |
| 4.15 | As **Annie**, take it again: scenario 1 | The changed wording from 4.4 and 4.5 | |
| 4.16 | Back in the builder: undo the wording changes (4.4, 4.5), save, and bring the workbooks up to date again | Annie sees the original wording again | |

### Scoring

| # | Step | Expected | Result |
|---|---|---|---|
| 4.17 | **Scoring** → **Low Emotional Capacity** | Its formula `{RANK1} + 0.3 * {RANK2}`, with a green tick: *the option ranked 1st + 0.3 × the option ranked 2nd*; top of the scale 7.2 | |
| 4.18 | Add ` + {Q:NOPE}` to the formula | A red cross: *{Q:NOPE} is not something a score formula can use here.*; **Save** is greyed | |
| 4.19 | Type `drop table` into it | A red cross: *A formula may only use numbers …* | |
| 4.20 | Put the formula back by clicking the chips: **{RANK1}**, **+**, the **0.3 times** chip, **{RANK2}** | The green tick and plain words again. **Save** | |
| 4.21 | **Add one**: name *Overall*, set *Overall*; **clear the formula box**, then in **Others' scores** choose *Average of Blockers*; scale 7.2; **Save** | Saved; it says *the average of Blockers* | |
| 4.22 | Delete *Overall* (it is only a test) | It is gone. (Deleting a blocker that questions count towards is refused) | |

## 5. A new app from nothing

> **The bands for step 5.2**, typed exactly: `Low: <= 4 | Good: otherwise` (a score of 4 or less is Low; anything
> higher is Good).

| # | Step | Expected | Result |
|---|---|---|---|
| 5.1 | **Courses and apps** → **New course or app**: name *Test wellbeing check*, kind *App* | The builder opens on an empty form | |
| 5.2 | **Scoring** → **Add one**: *Wellbeing*, set *Areas*, formula **{SUM}**, scale 10, bands as in the note above; **Save** | Saved | |
| 5.3 | **Questions**: click **Information**, then **Agree scale** twice and **Rating** once | Four on the form. Give each wording; set the agree scales to count towards *Wellbeing*; tick **Starts a new page** on the first agree scale; **Save** each | |
| 5.4 | **Preview** | Page 1: the information; page 2: the questions | |
| 5.5 | Its playbook page (**Its playbook page**) → **Actions** → **Create workbook** | A workbook is made | |
| 5.6 | As **Annie**: **Courses and apps** | *Test wellbeing check* is there, beside the diagnostic | |
| 5.7 | Take it: agree scales *Agree* (4) and *Strongly agree* (5) | **Wellbeing 9**, band **Good** | |
| 5.8 | Take it again: *Disagree* (2) and *Strongly disagree* (1) | **Wellbeing 3**, band **Low** | |
| 5.9 | Tidy up: as the administrator, delete the test workbook (Workbooks → Actions → Delete workbook) and retire the test app in the Library | Annie no longer sees it | |

## 6. Summaries (the chart designer)

Back in the builder for **Change Blockers diagnostic** → **Summaries**.

| # | Step | Expected | Result |
|---|---|---|---|
| 6.1 | Open the tab | *No summaries designed yet: people see the standard one …* | |
| 6.2 | **New personal summary** | The standard layout in the preview over *a made-up person*: radar, *At a glance*, *One by one* | |
| 6.3 | Click the radar in the preview | It is outlined; its settings show on the right | |
| 6.4 | Change it to **Bars**; width **half** | The preview shows bars, coloured by band, half the width | |
| 6.5 | **Add: Tile**; shows *How many are in a band*, band **Thriving**, width a quarter | A tile with the count of Thriving | |
| 6.6 | **Add: Text**: click the chips to write *Thank you, {Person}. Your strongest area is {Strongest}.* | The preview fills them in (*Sam Sample*, a blocker's name) | |
| 6.7 | Move the text to the top with the arrows | It is first | |
| 6.8 | On **One by one**: order **Strongest first**, **Only the first** 5 | Five cards, strongest first | |
| 6.9 | Name it *Your Change Blockers summary*; **The one shown** on; **Save the summary** | *Summary saved.*; a chip with ★ | |
| 6.10 | **Workbooks** → bring them up to date | Done | |
| 6.11 | As **Annie**: **My results** → **View summary** | Her real results in the new layout: the text with her name, bars, the Thriving tile, five strongest cards | |
| 6.12 | **New group summary**: change the stacked bar to a **Bands, donut**; save; bring the workbooks up to date | Saved | |
| 6.13 | As the administrator: **Responses** | The group summary in the new layout, with its name | |
| 6.14 | Tidy up (if wanted): delete both summaries and bring the workbooks up to date | People see the standard summary again | |

## 7. Who can see what

| # | Step | Expected | Result |
|---|---|---|---|
| 7.1 | As **Annie**, type the builder's address (`/forms/design/…`, copied from the administrator's browser) | *This was not found, or it is not one of your organisation's.* | |
| 7.2 | As **Annie**, type the administrator's **Responses** address | *Only an administrator can see everyone's responses.* | |
| 7.3 | As **John Elford-Client**: **My results** | Only his own results, never Annie's | |
| 7.4 | As the administrator, view as Annie (persona) and try **Start** | *You are viewing as another person, so you cannot answer for them.* | |

## Notes

| When | What happened |
|---|---|
| | |
| | |
| | |
