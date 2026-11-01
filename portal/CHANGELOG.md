# Changelog

## 6.11.1.001 (1 November 2026): first release

**Sign-in**
- Company code, user ID and password. The company code routes to the right schema, standard or premium.
- Two-factor code by email. On a test system the code is shown on screen.
- The forced password change runs as part of sign-in, and you can change your password yourself from the name menu.
- Sign out. The session is held in an HttpOnly cookie, and only a hash of it is stored in the database.

**Layout**
- The organisation's logo, or the Athena-CE logo if it has none. The active user, organisation and role sit top right with the brand ("Athena-CE · Compliance. Clarity. Confidence.").
- The footer shows who is signed in and the version.
- The sidebar changes with the active role. Every record and tab has its own address, with breadcrumbs.

**Screens**
- **Dashboard:** open tasks, workbooks in progress and overdue, workbook progress cards, and notices of new playbook versions.
- **My tasks:** questions assigned to you through your groups, with to-answer and all filters and search.
- **Organisation:** header with tabs for Users, Logins, Groups, Collections, Workbooks, Evidence and Partner access, each with a count. Opening another organisation switches your session to it, and the switch is checked and logged.
- **User record:** full screen, with view and edit modes. View has Back and Edit; edit has Save and Cancel, and Cancel asks before discarding changes.
- **Workbook:**
  - The questions open in a split view. Answer from the playbook's answer options, add a comment and evidence, then Save, Cancel, Clear or Next. A comment is required where the answer needs one.
  - Further tabs: Sections and score, Statement of Applicability, and Evidence.
- **Collection:** questions in a split view, showing answer options, scores, categories, RACI and why each question is included. A Workbooks tab, and retired / new-version notices.
- **Library store:** published playbooks with ratings and prices. Each listing has About, Questions and Reviews tabs. Questions of a priced playbook stay hidden until it's bought. Free playbooks can be added to your collections; card payments come next.
- **Organisations:** for admins and partners, the organisations you can work in.
- **Administration:** the task queue (Portal Admin).
- **Persona:** "View as this user" (Org Admin or Portal Admin) is view-only. Use "Show all" for your own view of a screen, and end the persona from the name menu.

**Background**
- The task worker runs `TaskQ_RunAll` every minute (switched on in production).

**Not in this release (next)**
- Card payments (Stripe Checkout and the payment webhook).
- Sending email (Azure Communication Services) for 2FA codes and notifications.
- Adding users and logins, editing groups and RACI, uploading evidence files, tailoring and starting workbooks (EXECUTE), publishing to the store, and uploading logos.
