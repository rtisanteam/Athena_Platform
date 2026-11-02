# AthenaCE portal: sign-in and security

Security is enforced by the database procedures, using settings held in tables. The portal must follow four rules:

1. **Connect with `Application Name=AthenaCE Portal`** in the connection string. The database treats every connection with that name as the portal and checks every call. The name is the `Security / PortalAppName` keyword.
2. **Call `ACE.Session_Resume @token` at the start of every request.** Use `NULL` before sign-in. Session details are cleared when a pooled connection is reused, so this has to run on every request.
3. **Read data only through the `ACE.Portal_*` views.** They only return the signed-in session's organisation. The plain views and tables return everything.
4. **Change data only through the procedures.** Each one checks `ACE.Security_Permissions` and refuses data that belongs to another organisation.

## Sign-in

```
COMPANY CODE + USER ID + PASSWORD      e.g. TFDE / torgadmin / ********
```

| Step | Call | Notes |
|---|---|---|
| 0 | `ACE.Directory_Resolve 'TFDE'` | Returns the **schema** that holds the organisation (`ACE` for standard clients, e.g. `ACE_RVER` for premium). Make every call that follows against that schema. No row means an unknown company code. See `PREMIUM_SCHEMAS.md`. |
| 1 | `ACE.Session_SignIn 'TFDE', 'torgadmin', @inPassword = N'<as typed>', @inClientInfo = '<ip, browser>'` | The database checks the password against its stored hash, records the attempt and handles the lockout. On success it returns a **SessionToken** (keep it in a secure, HTTP-only cookie) and a **Stage**. Any failure says only "Sign-in failed." The error "no password yet" means an invited user: go to set-up instead. The portal never sees or stores a password hash (`Logins_Manage 'GETCREDENTIAL'` is denied from the portal). |
| 2a | `ACE.Session_BeginSetup 'TFDE', 'aofficemanager'` | Invited user's first sign-in. Returns a token at Stage `TwoFactor`. |
| 3 | Stage `TwoFactor`: `ACE.Session_Start2FA @token` (returns the email address and code for the portal to send), then `ACE.Session_Verify2FA @token, @code` | Codes last 10 minutes and allow 5 tries. |
| 3 | Stage `ChangePassword`: `ACE.Session_SetPassword @token, @inNewPassword = N'...'` | Also used for self-service changes once signed in, when `@inCurrentPassword` is required. Minimum length is `Security / PasswordMinLength` (10). |

Administrators set or reset a password with `ACE.Logins_SetPassword 'TFDE', 'torgadmin', @inPassword = N'...', @inMustChange = 1` (Org Admin or above).

**Password storage:** each password is stored as `S1$<random salt>$<SHA2-512 of secret word + salt + password>` (`ACE.Password_Hash` / `ACE.Password_Verify`). The secret word is held only inside `ACE.Password_Hash`. Changing it invalidates every password, so leave it fixed until it moves to Azure Key Vault. Connect to the database over an encrypted connection (`Encrypt=True`), because the password now travels to it.
| 4 | Stage `Active`: the session is usable | Each step returns the next stage. The order is enforced by the database. |

## Every request

```sql
EXEC ACE.Session_Resume @token;   -- returns UsersID, UserID, Role, Organisation, AccessLevel, SessionExpires (no row = not signed in)
```

- **Timeouts:** sessions end after `Security / SessionIdleMinutes` (30) of inactivity, or `SessionMaxHours` (12) in total.
- **Ending early:** a session also ends if the user is deactivated. A partner session falls back to the user's own organisation if its grant ends.

## Header, footer and persona (script 34)

`SELECT * FROM ACE.Portal_Header` (one row, after `Session_Resume`) gives the product name, tagline and logo, plus two identities:
- **Active** (`ActiveUser`, `ActiveOrganisation`, `ActiveRole`): shown top right.
- **Signed in** (`SignedInUser`, `SignedInOrganisation`, `SignedInRole`): shown in the footer.

The logo is the active organisation's `oLogoPath`, or `Branding / DefaultLogo` if it has none. Set it with `ACE.Organisations_SetLogo`. Before sign-in, only the branding columns are filled in.

**Persona**: an Org Admin (for their own organisation, or with Full partner access) or a Portal Admin can see the portal as one of their users:
```sql
EXEC ACE.Session_StartPersona @token, 'TFDE', 'litsupport';   -- refused for yourself or a higher role; logged
EXEC ACE.Session_Resume @token;                           -- every request: the persona's view (IsPersona = 1)
EXEC ACE.Session_Resume @token, @inShowAll = 1;           -- the "Show all" toggle on a screen: the admin's own, unfiltered view
EXEC ACE.Session_EndPersona @token;                       -- logged
```
A persona is **view-only**: every procedure refuses changes while it is on. With "Show all", the admin works as themselves in the persona's organisation. `Portal_My_Tasks` lists the active user's own tasks. As a persona, that means the persona's tasks.

## Working in another organisation (partners, Portal Admins)

```sql
EXEC ACE.Session_ListOrganisations  @token;          -- own organisation + partner grants (all organisations for a Portal Admin)
EXEC ACE.Session_SwitchOrganisation @token, 'TFDE';  -- checked with ACE.GetAccessLevel; logged
EXEC ACE.Session_End @token;                         -- sign out
```

## Permissions (data, not code)

`ACE.Security_Permissions` lists, for each procedure and command (`*` means any other command), what is required:

| Requirement | Meaning |
|---|---|
| Public | No session needed (sign-in steps) |
| Any | Any active session, within the active organisation |
| Write | As Any, but not with Read-only partner access |
| OrgAdmin | Org Admin of the active organisation, a Full partner, or a Portal Admin |
| PortalAdmin | Portal Admins only |
| Deny | Never from the portal |

Change who can do what with an `UPDATE` to this table. No code change is needed. Anything not listed is denied.

For portal calls, "who did it" always comes from the session: `@inBy`, `@inAnsweredBy` and `@inGrantedBy` are overwritten.

## Portal views

`Portal_Users`, `Portal_Groups_Members`, `Portal_Organisations`, `Portal_Logins`, `Portal_Workbooks_Answers`, `Portal_Workbooks_Section_Score`, `Portal_Workbooks_SoA`, `Portal_Workbooks_SoA_Summary`, `Portal_Workbooks_User_Tasks`, `Portal_Partner_Access`, `Portal_User_Access`, `Portal_Playbooks_Library_Catalog`, `Portal_Workbooks`, `Portal_Collections`, `Portal_Groups`, `Portal_Evidence_Types`, `Portal_Choices`, `Portal_Workbooks_Choices`.

## Choice fields (drop-downs)

Every fixed list of choices is held in `ACE.Keywords`, one category per list, so the portal builds its drop-downs from data:

| Category | Used for |
|---|---|
| `ResponseSet_Conformity`, `ResponseSet_Implementation` | Answers to questions: text (`Value`), `Score`, `SortOrder`, and `RequiresDetail` (a comment or evidence is required) |
| `RACI` | Group member roles (R/A/C/I) |
| `PartnerAccessLevel` | Partner grants (Full / ReadOnly) |
| `EvidenceKind` | Evidence types (Document / DataReport) |

- `Portal_Choices` returns every list; filter it by `Category`. `Portal_Workbooks_Choices` returns the allowed answers for each question in the session's workbooks, and `IsCurrentAnswer` marks the one chosen.
- Each answer on a question is linked to its keyword (`pbqrKeywordsID`). A Portal Admin changes an answer's text, score or required flag in one place, and every linked question follows:
  ```sql
  EXEC ACE.Keywords_Manage 'SETCHOICE', @inCategory = 'ResponseSet_Implementation', @inName = 'Partially implemented', @inValue = 40;
  EXEC ACE.Keywords_Manage 'LIST', 'RACI';   -- any signed-in user
  ```
  Adding a choice to a `ResponseSet_` list adds it to every question that uses that set. Only `ResponseSet_` choices can be renamed, because the values in the other lists are stored in the data itself.
- `CodeStore_Manage` is denied from the portal. Templates are maintained by scripts only.

## Library store (script 33)

| Who | Call | Notes |
|---|---|---|
| Publisher (Org Admin) | `ACE.Library_Publish @collectionID, @inName, @inSummary, @inListing, @inDownloadPrice, @inExecutionPrice [, @inUpgradePrice]` | Process only. Same name again = new version; holders of older versions are notified. |
| Publisher | `Library_Store_Manage 'SETLISTING'` / `'ANNOUNCE'` | Listing text, prices, Published / Private / Withdrawn. |
| Buyer (Org Admin) | `Library_Store_Manage 'BUY', @inLibraryID = ... [, @inReferredBy = 'THEF']` | Free: copied at once. Priced: returns `PurchaseID`, `Amount`, `Description`. Create a Stripe Checkout session with the PurchaseID in its metadata, then `'CHECKOUT', @inPurchaseID, @inStripeCheckoutID`. |
| Buyer (Org Admin) | `Library_Store_Manage 'EXECUTE', @inCollectionID, @inWorkbookName, ...` | Each workbook is one use, at the execution price. Paid the same way (`ExecutionID`). |
| **Payment service** | `Library_Store_Manage 'PAID', @inPurchaseID or @inExecutionID, @inStripePaymentID, @inAmount` (and `'FAILED'`) | Called from the Stripe webhook after its signature is verified. It must **not** connect as the portal: use another `Application Name` (e.g. `AthenaCE Payments`), because `PAID` is denied to portal connections. The amount must match, and a repeated event is ignored. |
| Any signed-in user | `Portal_Library_Store`, `Portal_Library_Purchases`, `Portal_Library_Executions`, `Portal_Library_Notifications`, `Portal_Library_Reviews` | Sales figures (downloads, uses, revenue, referrals) are shown only for your own playbooks. |

Getting round payment isn't possible: `CopyL2C` of another organisation's priced or unpublished playbook, and `CopyC2W` from a priced or retired collection, are refused unless they come from the store. Amounts are in pounds; Stripe works in pence.

## History

Session events (sign-in, failures, lockout, 2FA, password change, organisation switch, timeout, sign-out) go to `ACE.Logins_AuditTrail`. `ACE.Sessions_View` shows current and past sessions. Tokens are stored only as a hash.
