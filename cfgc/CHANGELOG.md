# CFGC changelog

## 6.11.9.002 (9 November 2026)

**Logo:** the Cash for Growth Club logo is now Rab's own artwork (from CFGC-Logo1.ico), resized rather than redrawn: the full logo with the name at the foot of the side bar, and the bars-and-arrow mark in the header, on the sign-in page and as the browser tab icon.

## 6.11.9.001 (9 November 2026)

**First release of the CFGC portal** (Cash for Growth Club), on the Athena-CE platform.

- **Database foundation** (`sql/cfg`, tag `cfg-v6.11.9.001`): organisations, people, sign-ins, two-factor, sessions, groups, permissions, notes and the task queue in schema `CFG`, with the same fields as Athena-CE. Company codes start with `CFG`.
- **Organisations:** CFGC Administration (`CFGAdmin`), with the demo clients Nova Forge (`CFGNova`), Seismic (`CFGSeismic`) and EXN (`CFGEXN`) below it. Super admins: Rab Bassi and Nick Wright.
- **Portal** (`cfgc/CFGC.Portal`, port 5232):
  - sign-in with company code, user ID and password; two-factor; change password;
  - dashboard: people, sign-ins and clients;
  - organisation page: people, sign-ins, groups and clients; add a person or a client; organisation settings (details, sign-in policy, logo); notes with history;
  - people: details, role, sign-in (create, reset password, unlock, two-factor), groups with RACI roles, deactivate, view as this person;
  - Admin: organisations tree, task queue.
- **Branding:** the Cash for Growth Club logo in the side bar and on the sign-in page, green theme, and a simple logo for each demo client.
- Separate cookies from Athena-CE, and the portal works only in CFGC's own schema.
