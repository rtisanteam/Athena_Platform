# Premium clients: a schema of their own

Standard clients share the `ACE` schema and are kept apart by `OrganisationsID`. A premium client gets a complete, stand-alone copy in its own schema, e.g. `ACE_RVER`. That copy includes the client's own library, users, logins, sessions, task queue and evidence. `ACE` keeps only a **directory entry** that routes the client's company code to its schema.

## Setting one up

1. **Once per database server (local or Azure), an administrator** allows `AppLogin_ACE` to create schemas:
   ```bash
   sqlcmd -S <server> -d Rtisan_Live <admin sign-in> -i admin\grant_create_schema.sql
   ```
   After that, nothing in the process needs an administrator.

2. **Build it and register the client** (as `AppLogin_ACE`). If the schema doesn't exist, the rebuild creates it, **owned by `AppLogin_ACE`**:
   ```powershell
   .\rebuild.ps1 -Schema ACE_RVER -PremiumOrgName 'Resolvers Ltd' -PremiumOrgCode ACERVER
   ```
   - `00_ACE_clone_base.sql` copies the base from `ACE`: every table's structure (no data), the System organisation and settings, the CodeStore templates, the base functions and the MasterTriggers.
   - Scripts 01–43 then run into `ACE_RVER`, followed by the ISO 27001 library load (02). Each one is rewritten on the fly: `ACE.x` becomes `ACE_RVER.x` and `'ACE'` becomes `'ACE_RVER'`. The rewritten copies are kept in `logs\ACE_RVER\`.
   - The client organisation is created in `ACE_RVER` with company code `ACERVER`, along with its default groups. It's then registered in `ACE` with `ACE.Directory_Register`.

3. **Client-specific scripts** (users, logins, demo data) go in `clients\ACE_RVER\`. They run with `-IncludeClients` and are rewritten in the same way.

Re-running the rebuild for a premium schema is safe, just as it is for `ACE`.

## Sign-in

Nothing changes for the user: COMPANY CODE + USER ID + PASSWORD. The portal looks up the code first:

```sql
EXEC ACE.Directory_Resolve 'RVER';   -- SchemaName = ACE_RVER
```

It then makes every call for that session against that schema: `ACE_RVER.Logins_Manage`, `ACE_RVER.Session_Login`, `ACE_RVER.Portal_*` views and so on. Standard clients resolve to `ACE`.

## What is separate and what is shared

| | Standard (`ACE`) | Premium (`ACE_RVER`) |
|---|---|---|
| Data, users, groups, workbooks, evidence | shared schema, separated by organisation | own schema |
| Library | shared AthenaCE library | own copy, published by AthenaCE in that schema |
| Logins and sessions | `ACE` | own schema |
| Settings (keywords, permissions, task types) | `ACE` | own copy, which can be changed independently |
| Directory entry (company code → schema) | — | in `ACE` |
| Task worker | `ACE.TaskQ_Manager` | `ACE_RVER.TaskQ_Manager` (schedule one worker per schema) |

## Removing one

This is permanent: everything in the schema is deleted. `Confirm` must repeat the schema name, and `ACE` can never be removed this way.

```bash
sqlcmd -S <server> -d Rtisan_Live -U AppLogin_ACE -v Schema=ACE_RVER Confirm=ACE_RVER -i admin\remove_premium_schema.sql
```

It drops every object in the schema, then the schema itself, then the client's directory entry in `ACE`, so the company code no longer routes anywhere.

## Notes

- **Library updates:** copying new library content from `ACE` into a premium schema is a future step ("sharing library content between schemas"). For now, each schema loads library versions with script 02.
- **Session context keys** (`ACE.OrgID` and so on) are the same in every schema. The portal calls `Session_Resume` in the schema the session belongs to on every request.
