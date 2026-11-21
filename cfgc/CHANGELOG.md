# CFGC changelog

## 6.11.13.024 (21 November 2026)

**The layout standard now covers every CFGC page,** as in Athena-CE 6.11.13.002-003. In every list the status comes first, then what to do, then what the row is. Each page section has a chapter-style heading, and each part inside a section has a sub-heading that says what it shows.

- **Status first:**

  | List | New first columns |
  |---|---|
  | Workbooks | Status |
  | Collections | State |
  | A collection's workbooks | Status |
  | Task queue | Status |
  | People | Status |
  | Sign-ins | Password and Locked |
  | Partner access | Status |
  | Workbook questions | Status, after the section grouping |
  | Risks | Now, Next review, the own / not scored markers |
  | Risk reviews | Rating |
  | Playbook grids | Included |
  | Answers in the question editor | Remove |

  The organisation tree table keeps the organisation first.
- **Section headings:**
  - Clients on the home page;
  - the clients (or organisations) below an organisation, and the roll-up;
  - Details, Sign-in policy and Logo in the organisation settings;
  - Sign-in and Groups on a person;
  - each area of App settings, with its Save changes on the right;
  - Notes.
- **Sub-headings with a line saying what is shown:**
  - on a question: the columns found in the file, Result, The validation result, Your review, Notes;
  - in the playbook outline: Answers, Evidence and Notes, and the Answers in the question editor;
  - on a person: Actions and Add to a group;
  - the notes History;
  - on the mapping screen: the status and file name over a grey line.

## 6.11.13.023 (21 November 2026)

**The parts inside each Data tab section have their own sub-heading.** Each is a bold title over a grey line, with a short line saying what is shown.

- **3. Checks and rows** is split into three parts:
  - **The file's name** (or **All files**): when it was checked, the data set, and "this file only" or "every file together". "Show all files" is on the right.
  - **Checks:** the rows each check flagged in this file. Click a check to see its rows; Exclude all and Undo cover every file.
  - **Rows:** the rows, 500 at a time in file order, with the filters and Go to row.
- **1. Files:** the chosen file's title line (status, Reject this file, name) sits over a grey line. **History** explains what it lists.
- **2. Column map:** the Save / Run the checks / Load buttons sit under **Next steps**, which says the order to use them in.
- `SubHeader` takes a caption, like `SectionHeader`.

## 6.11.13.022 (21 November 2026)

- **More garbled characters fixed in the playbook outline:** the middle dot showed as `Â·`, and ≤ / ≥ as `â‰¤` / `â‰¥`.

## 6.11.13.021 (21 November 2026)

- **Sections on the Data tab stand out like chapter headings.** **1. Files**, **Data set now**, **2. Column map** and **3. Checks and rows** each get a larger bold title in the brand colour, with a rule across the page. Each section's explanation sits under its title, and its switches sit on the right of it. The parts inside a section, such as a file's **History**, get a smaller bold sub-heading with a light rule. These are the reusable `SectionHeader` and `SubHeader` components, for the other tabs and pages to follow.
- A stray `}` under the column map has been removed.

## 6.11.13.020 (21 November 2026)

- **The Data tab opens on the file being processed.** That is the latest upload, not replaced or rejected, and it is picked out in the files list. **Checks and rows** then show that file's own counts, rows per check and rows, so its 63,387 rows are no longer mixed with the whole data set's 124,530. Click the file again, or **Show all files**, for the whole data set.
- **New "Data set now" panel** under the files list, above the column map, shows the database as it stands:
  - the files in the data and their rows imported;
  - rejected, warned and passed at the last check;
  - rows loaded and when, and when the checks last ran.
  
  It notes when a file has been imported since the last check.

## 6.11.13.019 (21 November 2026)

**A layout standard for lists: the status first, then what to do, then what the row is**, so the eye finds what needs doing in the same place on every screen.

- **Files** (Data tab): Status, with Map the columns / Import, comes first, then the file and its details. In the chosen file's panel, the status and Reject this file come before the file name.
- **Checks:** On finding, then the rows, then Exclude all / Undo, then the rule, the check and the detail.
- **Rows:** Result, then Decision (Include / Exclude / Undo, or the lock), then File, Row and the data.
- **Mapping screen:** Match, then Goes to, then the column number, its header and its first values, then the new field's settings.
- **Evidence tab:** Checked, then Accept / Reject, then the reference, file and details.

## 6.11.13.018 (21 November 2026)

- **The files list on the Data tab shows the latest upload first.**

## 6.11.13.017 (21 November 2026)

- **Uploading a data file shows that it is still working.** The upload shows **Processing** with a spinner, the step it is on and the time since it started (m:ss, updated every second). During the long steps on the server (reading the file, importing), the bar keeps moving instead of stopping at 70%. A line asks you to keep the page open.
- **The Evidence tab shows the time as well as the date** (e.g. 21 Nov 2026 18:37), so copies of the same file uploaded on the same day can be told apart.
- **Garbled characters fixed:**
  - the workbook's subtitle and the browser tab title showed `Ã‚Â·` instead of `·`;
  - the playbook outline showed `â€”`, `â€“` and `Ã—` instead of `—`, `–` and `×` (also fixed in the Athena-CE copy).
  
  These pages were copied over from Athena-CE with the wrong text encoding.

## 6.11.13.016 (21 November 2026)

**A file with the same name or data date as an earlier one replaces it, at load; each file has its own view and history.**

- **Replacing.** When you upload a data file, the portal asks whether to replace any earlier file with the same file name **or** the same data date, and lists them. **Replace** carries on with the import as usual:
  - The earlier file's rows are set aside while you check the new file, so the checks (duplicates, averages) only see the new rows. Those rows stay in the loaded data until then.
  - When you **load** the new file, one step removes the earlier file's rows, loads the new rows and marks the earlier file **Superseded**. If anything fails, nothing changes.
  - If you **reject** the new file before loading it, the earlier file is put back as it was, row decisions included.
- **Choose a file to see only that file.** Click a file in **1. Files**, or pick it in the File box above the rows. The counts, each check's row count and the rows then cover that file only; click it again, or **Show all files**, to go back. The checks themselves still run across every file in the data set. The File box lists only files whose rows are in the data.
- **The chosen file's details:** a sentence on where it stands, what it replaces or is being replaced by, and its **history**. Every step is recorded with when, who and the counts: uploaded, columns mapped, imported, set aside, checked (rejected, warned and passed), row and rule decisions, rejected, put back, loaded (rows loaded and left out), reloaded and superseded. Files uploaded before this version have no history.
- **A loaded file is read-only.** Its rows show a lock instead of Include and Exclude, and it can't be rejected. To change its data, upload a replacement. Decisions on a whole check still cover every file.
- **Load needs the checks run first** when a file has been imported since the last check, so unchecked rows can't be loaded as if they had passed.
- **The files list** gains **Rows loaded** and a **Being replaced** marker. Replaced and rejected files are hidden behind a switch.
- Database: `Data_Uploads` gains SupersededByID, SupersededDate, RowsHeld, RowsLoaded and LoadedDate. Also new:
  - the `Data_Upload_Events` table and its `Portal_Data_Upload_Events` view;
  - `Data_Upload_Hold`, which keeps set-aside rows in `<raw table>_Replaced` with their row IDs;
  - `Data_Upload` v2.1 and `Portal_Data_Uploads` v1.3.

## 6.11.13.015 (21 November 2026)

- **After an import the earlier check results are not shown.** Until the checks run again, the checks and rows area says that a file has been imported since the last check, and points to 3. Run the checks. The counts, duplicates and averages cover every file, so the old results no longer apply. They are hidden, not deleted, and the next check replaces them.
- **Uploading a data file with the name of one already uploaded asks first.** The message gives when and by whom it was uploaded, its rows and status, and what replacing it does. Its rows are replaced, along with the decisions made on its single rows; decisions on whole checks are kept, and the earlier copy stays in the upload folder. Replace it, or cancel, rename the file and upload it again to keep both.

## 6.11.13.014 (21 November 2026)

- **The Data tab opened with "Something went wrong"** (6.11.13.013). The query for a page of rows was put together without a line break between the table name and its filter, so SQL Server could not read it. The combined rows view also still lacked the new Row column, because it is only rebuilt when the checks run. It has been rebuilt, and `build_cfg.ps1` now rebuilds it after installing code.

## 6.11.13.013 (21 November 2026)

- **Every imported row keeps its row number in the file** (`SourceRowNumber`, numbered as Excel numbers rows: the header is row 1). A blank row is skipped but keeps the numbering, and a value typed over two lines in one cell is still one row. It is in the raw table, the store and the row list. Files imported before this have no row number until they are uploaded again (the scripted BULKIMPORT route leaves it empty).
- **Browse every row, 500 at a time.** The Rows list on the Data tab gains **All rows** and a **File** filter. Rows are shown in file order (file, then row) with first / previous / next / last page and "Rows 1–500 of 63,387". Only the page on screen is sent to the browser, so a large file costs the browser no more than one page.
- **Go to row**: choose a file, type a row number, and the page holding that row opens (all results, so it is seen among its neighbours as in the file) with the row picked out.

## 6.11.13.012 (21 November 2026)

- **Duplicate key: every row whose key appears more than once is warned** (group by the YES fields, count > 1), not every copy but the newest. No field set to YES = no duplicate check (as before).
- **The checks and the row list find a field ignoring _ and capitals**, so a field named `InvoiceDate` is used by the checks that need `Invoice_Date` (and shows in the Invoiced column).
- **Out-of-date results are flagged.** When a file was imported after the checks last ran, the Data tab says so: run the checks.
- The EXN check results left from testing on 20 Nov (and the 13 Nov runs on the old tables) were removed.

## 6.11.13.011 (20 November 2026)

**Client data files are imported by column name, not position** (design: `docs/data-import-v2.md`).

- **Excel and CSV.** The portal reads the file itself: `.xlsx`/`.xls` (the first sheet; dates as dd/mm/yyyy) or CSV with any separator (`~ , ; tab |`, detected). Quoted values may hold separators and line breaks, so a header typed on two lines in Excel stays one column. Text that is not UTF-8 is read as Windows-1252, so `€` is no longer `Ç`.
- **Every column gets a key and keeps its real header.** The key is the header with line breaks removed and anything other than letters and digits as `_` (e.g. `COUNTRY_if_there_are_differing_countries`); the header itself, line breaks included, is kept in the column map (`SourceColumnHeader`). A header that appears twice gets `_Column_N` on the later copy.
- **Matching.** Each file column is matched to the data set by key, or by an alias (a header mapped to that field by hand before). Fields with Auto-detect = YES also suggest a field with a similar name, for the person to confirm. When every column matches, the file is imported straight away, whatever order the columns are in. Otherwise the mapping screen opens under the upload (and on the Data tab).
- **The mapping screen** shows each column (header, key, first values, match) and where it goes: an existing field, or a new field with its settings. The first file of a data set builds the column map this way, with the agreed defaults: Load Yes; Stored as = the key; type varchar, as long as the longest value; Duplicate key NO; Load if empty YES; Auto-detect YES. It lists the fields this file does not have and the standard field names the checks use. A file can also be rejected (with a reason).
- **The options are keywords** (`DHS_Map_*`, via `Portal_Choices`): ForDataHub, data type, de-duplicate, load if empty, auto-detect, match type, column action, row decision, upload status.
- **Two new checks from the column map.** Load if empty = NO rejects a row with that field empty (`NUL`). De-duplicate = YES fields together identify a record; every copy but the newest is warned as a duplicate (`DUP`).
- **Row decisions are Include / Exclude** (were Accept / Reject). Excluded rows are kept out of the load. Include all / Exclude all on a rule is kept as one decision per rule (`Data_Rule_Overrides`) and applied in one statement: 63,000 rows take about 2 seconds.
- **Behind it:** `Data_Upload` 2.0 (PROFILE, MAPCOLUMNS, REJECTFILE; IMPORT from a mapped upload). The rows are sent in the column map's order, so `DHS_ImportFile` (which works by position) always sees the map's own order. New fields get their raw column added. A staged row is blank only when every column is empty (was: when the first column was empty). `Data_Rows_View` shows a standard field a data set does not have as empty instead of failing. Scripts `28` (tables `Data_Upload_Columns`, `Data_Rule_Overrides`; Data_Uploads.FileFormat) and `29` (column map header and aliases, keywords, code page 1252).
- **Tested on the database** with your new EXN file: 63,387 rows imported, identical to the 13 Nov copies except CUSTOMER NAME, now read correctly (quotes and accented letters). A file with COUNTRY moved to column 5 imported without mapping; a renamed header mapped by hand matched by alias on the next upload. EXN was then reset to a blank column map for the demo.

## 6.11.13.010 (20 November 2026)

- **Uploads no longer stick at 0%.** The upload button (the file input) was taken off the page as soon as an upload started, which cuts the browser's link to the file, so the read never finished and a 0-byte file was left. It is now only hidden while uploading. Any other failure while uploading is reported instead of leaving the bar showing.
- **Upload folders named correctly.** `Data\<data set>\<data date>` came out as `Data\_\2` (the folder names were cut to the length of their position in the list).
- **Data date can be typed** (dd/mm/yyyy), and the calendar opens as a full-size dialog instead of a narrow drop-down.

## 6.11.13.009 (20 November 2026)

**Uploads accept `.csv` files.** The transaction files (2.5) are CSV, which the import needs, but `.csv` was missing from the allowed file types, so the upload was refused.

## 6.11.13.008 (20 November 2026)

**Uploaded files kept in a readable folder structure.** This applies in SharePoint (`CFG_App`) and, when SharePoint is off, on this server alike:

```
Uploads\<organisation>\<area>\<folders>\<yyyy-MM-dd HHmmss> <file name>
  Data\<data set>\<data date>\              client data files, e.g. Uploads\Nova Forge\Data\Nova_Forge_AR\2023-03-30\
  Workbooks\<workbook>\<question>\          evidence and documents, e.g. Uploads\Nova Forge\Workbooks\AR review Q4 2026\2.5 Transaction file\
```

- **Areas:** other parts of the system add their own area (Organisation, Library, Reports …) through `FileStorage.Place`.
- **Names:** folder and file names stay readable. Only characters Windows or SharePoint refuse become `_`.
- **No overwrites:** the upload time at the front means a re-upload never overwrites an earlier copy.
- **Unchanged:** `CFG_App\Import` (the scripted imports).

## 6.11.13.007 (20 November 2026)

**Data file import, ready for the demo**

- **Data date at upload, required:** the transaction file question asks for the **Data date** (the date the data relates to, e.g. the extract or transaction date) before a file can be uploaded.
  - The **file date** (the file's last-modified date) is captured automatically.
  - The organisation comes from the active session.
  - All three are saved on the upload (`Data_Uploads.DataDate`, `FileDate`).
- **Organisation and dates on every row:** `DHS_ImportFile` takes `@inOrganisationID`, `@inOrganisationName`, `@inDataDate` and `@inFileDate`.
  - Every raw row now carries `OrganisationsID`, `OrganisationName`, `SourceDataDate` and `SourceFileDate`. Existing raw tables gain the columns.
  - The four are system rows in the column map, so they load into the store. (Not named `DataDate`, because the client files already have a DataDate column.)
- **Invalid columns, all of them:** the column check used to stop at the first mismatch. Now it reports every mismatched column and every column missing from the file, and a file that fails adds nothing to the column map.
  - They're kept on the upload (`ColumnIssues`).
  - They're shown on the upload question and on the Data tab, e.g. "Column 9 in file is Invoice_state but in DB is Status" and "Column 26 (DD) is in the DB but not in the file".
- **Reject:** "Exclude" is now **Reject**, to turn a warning into a rejection.
- **Reject all, per rule:** each warning rule in the results has **Reject all** (every row it warned about) and **Undo** (`Data_Upload OVERRIDERULE`). Decisions are kept across checks.
- **Tested in the database** (Nova Forge):
  - Every row carried the organisation, the data date and the file date.
  - A file with two renamed headers and its last column removed listed all three problems and imported nothing.
  - Reject all on 3.05 turned 81 warnings into rejections. They were still rejected after a re-check, the load dropped to 14,012, and Undo brought it back to 14,093.
- **Demo state:** the raw and store tables are empty again for a clean demo.

## 6.11.13.006 (13 November 2026)

- **End persona** (the red name menu) now keeps you in the organisation you were viewing (when your own access allows) and on the same page, instead of going back to the home page.

## 6.11.13.005 (13 November 2026)

- **Upload question, read-only access:** the transaction file question now says why there is no upload button when you are viewing as someone else or have read-only access. It used to just hide the button.
- **Column map:** the harvester's 7 System columns were added to the map again each time a raw table was created, so they appeared twice. `DHS_ImportFile` now keeps only the first of each, and the existing duplicates are removed. The workbook's column list shows only the file's own 26 columns (`Data_Columns_View` 1.1).

## 6.11.13.004 (13 November 2026)

**Client data upload in the workbook, into the Data Harvester (import test, Phase 2)**

- **Upload → import:** on the AR model's transaction file question (2.5), you give the period the file covers (30/03/2023 for this test), then upload a CSV.
  - The file is saved (in SharePoint through the sync) and recorded as evidence.
  - It is imported straight away. The portal reads it as BULK INSERT did (code page 850; rows end at CR+LF only, so a line break inside an Excel cell stays in its row).
  - The lines go to SQL Server in a few large batches (a table-valued parameter) into the staging table `<raw table>_Temp`.
- **`DHS_ImportFile`:**
  - **New `@inCommand`:** `BULKIMPORT` reads the file with BULK INSERT as before. Without it, the procedure reads the staged lines and drops the staging table afterwards. It needs no bulk rights or file access, and works on Azure SQL.
  - **Duplicates fixed:** an earlier import of the same file is now replaced. The delete matches by file name; the old test compared `ReportScope = '%'` and never deleted anything, which is why the old data held every file twice.
- **Scripted import:** `DHS_CFGC_Process_ImportDataFiles` passes `BULKIMPORT` and drops the raw and store tables by their current names.
- **Data tab:**
  1. the files uploaded, with lines, rows imported, status and decisions;
  2. the **column map**: load or not, name, type, length, duplicate key, only if filled. Saving it runs the checks again with the store rebuilt;
  3. **run the checks**;
  4. **load**: the store is refilled from every imported file, so each file merges with the others.
- **Rows:** a rejected row can be **accepted** (loaded anyway), and any row can be **excluded**. Each needs a reason, is kept across checks (`Data_Row_Overrides`), and can be undone. Re-uploading the file clears them.
- **Workflow steps:** the import, check and load steps (2.6, 4.1, 5.5) run the real procedures. The data review (4.2) has the accept and exclude decisions.
- **CodeStore holds procedures and views too:**
  - the new shared `CodeStore_InstallCode` installs a stored `{[SchemaName]}` template into its own schema, and `sql/shared/install-code.ps1` stores a folder of them;
  - CFGC's are in `sql/cfg/code`: `Data_Upload`, `Data_Rows_View_Build`, `Data_Sources_View` and the `Portal_Data_*` views. Each version is kept;
  - tables: `Data_Sets` (an organisation's data set; Nova Forge, EXN and Seismic seeded), `Data_Uploads` and `Data_Row_Overrides` (`sql/cfg/28`).
- **Tested in the database:** Nova Forge's file through stage, import, check and load matches the Phase 1 BULK INSERT result row for row (raw 14,193, store 14,093, 0 differences). Uploading it again replaces it. Accepting a rejected row, re-checking, loading and undoing all work.

## 6.11.13.003 (13 November 2026)

**Files on SharePoint, through the OneDrive sync, governed by App settings**

- **Uploads go to SharePoint.** A file uploaded on a workbook's upload question is saved into `CFG_App\Uploads\<organisation>\<workbook>\` in the synced SharePoint library, and OneDrive copies it up. It is recorded as the question's evidence, and the question is answered "Provided".
- **The switch is live.** "Use SharePoint for CFGC files" (App settings → File storage) is read at each upload, so changing it takes effect at once, with no restart. When it is off, or the synced folder can't be found, the file is kept on this server and the person uploading is told why.
- **New setting:** *Synced folder on this server* (`SharePoint.SyncFolder`), and the view `Portal_File_Storage`, which holds no secrets (`sql/cfg/27`).
- **Larger files:** the upload limit is now 50 MB (client ledgers run to 15 MB and more). There's a progress bar while a real file is saved.
- **Data Harvester import folder:** `CFG.DHS_CFGC_Process_ImportDataFiles` now reads from `CFG_App\Import` in the synced SharePoint library instead of `OneDrive - Rtisan Ltd\_Data\CFGC\Import`. This is a database change only; the procedure isn't kept in this repository.
- **Not yet:** the Data Harvester doesn't read an uploaded file yet. The SharePoint connection through Microsoft Graph waits for the Entra app registration.

## 6.11.13.002 (13 November 2026)

**Playbook engine v2: CFGC switches over**, onto the same engine as Athena-CE (`sql/shared`; design in `docs/playbook-engine-v2.md`).

- **Library:**
  - The **Accounts Receivable Model** is in the library, owned and published by **Cash for Growth Club**.
  - Column-mapping questions are now their own answer type (Mapping), and so is the sign-off (SignOff).
  - Upload question 2.5 needs the new report definition **AR ledger export**. Its 26 fields come from the Data Harvester's column map, and its 11 validation rules are 3.00–3.09 (`sql/cfg/25`).
- **Nova Forge:** its copy of the playbook, and **AR review Q4 2026** with the same 31 answers. The uploaded file is kept as evidence, and the mapped columns as values.
- **The same pages as Athena-CE**, adapted for CFGC:
  - **Library**, with Document/Grid views and download.
  - **Collection**: the playlist, include/exclude with a reason, edit, copy, new version, release, upgrade, publish, create workbook.
  - **Workbooks**.
  - The **workbook**:
    - Document/Grid views and CFGC's step strip;
    - the answer panel with every answer type;
    - the demo upload, recorded as evidence;
    - the demo import/check/load runs;
    - the data review with the validation rows, and column mapping from the client's columns;
    - sync with the playbook, questions of the workbook's own, the **Data** tab, evidence and notes.
- **The old engine's data is cleared** (`sql/cfg/26`); its empty tables are removed later, together with Athena-CE's.
- **App settings, ready for an Entra ID app registration:**
  - client secret expiry date;
  - certificate thumbprint, as an alternative to a secret;
  - the Graph permission (Sites.Selected recommended);
  - the Graph site and drive IDs, which the app fills in on first connection.

  There is a new Date setting type, and read-only settings the app fills in.
- `build_cfg.ps1` runs scripts 24–26 after the shared engine.

## 6.11.13.001 (13 November 2026)

**App settings, managed by CFGC Administration** (`sql/cfg/24_CFG_app_settings.sql`, Admin → **App settings**).

- **Where the settings live:**
  - A place for the app's own configuration, grouped by area, so email, payments and other services can be added later the same way.
  - Only **Portal Admins working in CFGC Administration** can see or change them: not Cash for Growth Club, not Org Admins, not while viewing as someone else.
  - Values are checked against their type (web address, email, number, yes/no, choice), and every change is kept in the audit history.
- **Secrets (passwords, client secrets):**
  - The portal encrypts them before they are saved, using ASP.NET Data Protection.
  - The keys are in `%USERPROFILE%\CFGC\keys`, protected with Windows DPAPI.
  - They are never shown again: the page only says whether one is set, when and by whom.
- **First area: File storage (SharePoint).** CFGC files will be kept in the shared folder `CFGC_App` (site RtisanApplicationHub, library Rtisan_App_Hub):
  - the shared link, site, library and folder;
  - sign in as a **user account** (rab@rtisan.co.uk for now; the password is set on the page) or an **app registration** (tenant, client ID, client secret), which is recommended for the service account;
  - an on/off switch, off until the connection is built and tested.
- **Built on the shared engine:** the table's definition is kept in CodeStore and installed by `CodeStore_InstallTable`, with Notes, Notes history and a `Transactions_` archive. `build_cfg.ps1` now installs the shared playbook engine and runs script 24.

## 6.11.11.005 (11 November 2026)

**Grid view of a library playbook.** A **Document / Grid** toggle on a playbook in the library (`?view=grid`). Grid shows the playbook as spreadsheet-style tabs:

- **Questions**: one row per question, with its step, title, question, kind of answer, number of answers, group, category, RACI owners, full wording and guidance.
- **Answers**: every answer option with its score, whether it needs a comment, and its answer set.
- **Rules**: each question's kind of answer, unit, direction, pass/warn/min/max values, evidence, impact and risk.

Columns sort, filter and resize, the step and search filters apply to every tab, and **Download for Excel** saves the open tab as a CSV. New view `Portal_Library_Rules` (`sql/cfg/23`).

## 6.11.11.004 (11 November 2026)

**Each organisation is its own** (`sql/cfg/02`, `03`, `05`):

- **CFGC Administration** has no clients below it. Its Portal Admins reach the whole system.
- **Cash for Growth Club** is its own organisation and the **app admin organisation** (System setting `Security / AppAdminOrganisation`). Its Org Admins (Nick Wright, Rab Bassi) have full access to every organisation except CFGC Administration: records, settings, and view as their people. Its Users can read them. It still owns the master playbook library.
- **Nova Forge** (with its subsidiaries Nova Forge Spain and Nova Forge USA), **Seismic** and **EXN** are each their own organisation. Nova Forge's Org Admin still works in its subsidiaries.
- **Portal:** the dashboard and the organisation page list Cash for Growth Club's (and CFGC Administration's) clients as the organisations at the top of their own trees, with their subsidiaries. "Add client" on Cash for Growth Club creates a new organisation of its own; on a client it adds a subsidiary ("Add subsidiary"). CFGC Administration cannot have clients.

## 6.11.11.003 (11 November 2026)

**Playbooks, and the first one: the Accounts Receivable Model.**

- **Playbook engine** (`sql/cfg/20`, `21`): Athena-CE's library → collection → workbook, in schema `CFG`, without the store or evidence analysis. New kinds of question for CFGC: **text**, **date**, **system step** (import, checks, load: Queued / Running / Done / Failed), **review** (Accepted / Accepted with notes / Changes requested), **column mapping** (Mapped, with the column / Not in the file) and **sign-off** (Approved / Not yet).
- **Accounts Receivable Model v0.1** (`sql/cfg/22`) in Cash for Growth Club's library: 46 questions in 7 steps (organisation profile, data request, column mapping, data validation, processed data, checks and sign-off, reports and what-if), as in the draft document in `cfgc/docs`.
- **Demo:** the model is in **Nova Forge**'s collection, with the workbook **AR review Q4 2026** (2 Nov to 18 Dec 2026), answered up to step 4.1 from Nova Forge's data already in the Data Harvester. It is waiting at **4.2 Review the results**.
- **Portal:** Workbooks, Collection and (for admins) Playbook library in the menu.
  - A workbook shows its seven steps as a strip (done, current, to do), and can be read two ways: **Document** (one step at a time, like the playbook document, with the chosen question open for answering) or **Grid** (every question in rows grouped by step, Excel-style; click a row to answer it alongside).
  - **Upload** (2.5) and the **system steps** (2.6 import, 4.1 checks, 5.5 load and calculate) are demo-only: they show the upload and the task's progress, then record the result that is already in the Data Harvester.
  - **4.2 Review the results** and the workbook's **Data** tab show the latest checks (rows checked, rejected, warned, passed, loaded; rows per rule) and the rows with why they were flagged, filtered by result, rule or invoice/customer. Ticking a rejected row to load it is shown but not saved yet.
  - **Column mapping** questions offer the columns found in the client's file.
- **Data views** (`sql/cfg/23`): `Portal_Data_Validation`, `Portal_Data_Columns`, `Portal_Data_Rows` and `Portal_Library`. An organisation's data set is found by its name (Nova Forge → `Nova_Forge_AR`); run `CFG.Data_Rows_View_Build` after a new data set is added.
- A number answer with no target no longer says "(target: )".

## 6.11.11.002 (11 November 2026)

**The Cash for Growth Club structure** (`sql/cfg/05_CFG_cfgc_structure.sql`):

- EXN, Nova Forge and Seismic now report into **Cash for Growth Club**. Nova Forge has two demo offices below it: **Nova Forge Spain** (`CFGNovaES`) and **Nova Forge USA** (`CFGNovaUS`).
- **Nick Wright** moved from CFGC Administration to Cash for Growth Club as **Org Admin**: full access to every client and office, and can view as their people. His user ID and password are unchanged; his company code is now `CFGClub`.
- **Rab Bassi** has a second account in Cash for Growth Club (Org Admin, `CFGClub` / `rbassi`), alongside his Portal Admin account in CFGC Administration.

## 6.11.11.001 (11 November 2026)

- **New organisation: Cash for Growth Club** (`CFGClub`, Admin, under CFGC Administration). It will own the master library of playbooks. Logo: the Cash for Growth Club logo.
- **Demo client people** (`sql/cfg/04_CFG_demo_people.sql`): a Finance Director (Org Admin) and a Credit Controller (User) for each of EXN, Nova Forge and Seismic, with sign-ins. Temporary passwords are given privately, never in a script.

## 6.11.10.002 (10 November 2026)

- **Rule 3.00 (due date before invoice date) no longer applies to negative values**: credit notes are due before they are raised. Rules can now have an **"unless" condition** (`UnlessCheckTypeID`, `UnlessField1`) that exempts a row when it is true, and there is a new **Negative** check type.
- The added rules 3.06–3.09 are kept (3.09 stays Pending).
- Rerun: Nova Forge 200 rejected (was 398; 198 credit notes now load with their warnings), Seismic 8 (was 10), EXN 64 (unchanged).

## 6.11.10.001 (10 November 2026)

**Data Harvester: data validation** (`sql/cfg/10_CFG_dhs_validation.sql`).

- **Rules table** `CFG.DHS_ConfigValidationRules`: numbered checks (RuleCode, as in the requirements list), each with a status (Implemented / Pending / Saved), what happens on detection (Reject / Warn) and a check type (Missing, NotDate, NotNumber, DateBefore, ZeroOrNegative, Outlier, Duplicate), all from the Keywords table, with a `Transactions_` history. A rule for one owner or data flow overrides the general one with the same code.
- **Standard rules:** 3.00 due before invoice (Reject), 3.01a/b invoice / due date missing or unreadable (Reject), 3.02 paid before invoiced (Warn), 3.03 zero or negative value (Warn), 3.04 value missing or not a number (Reject), 3.05 value more than 3 standard deviations from the average (Warn); added for review: 3.06 payment date unreadable (Reject), 3.07 invoice number missing (Reject), 3.08 customer ID missing (Reject), 3.09 invoice number repeated in a file (Warn, Pending).
- **Raw tables** gain `DataValidation` (e.g. `[3.00] Due date before invoice date; `) and `DataValidationStatus` (Rejected / Warned / empty = passed). `DHS_AData_Raw_View_<owner>_<type>` shows each raw table with its mapped column names.
- **`DHS_BuildDataValidation`** runs at the end of `DHS_DataStoreBuild`: clears the last results, runs the Implemented rules, and logs rows checked / rejected / warned / passed and rows per rule in `CFG.DHS_LogValidation`.
- **`DHS_DataStoreLoad`** loads everything except Rejected rows, carries the validation result into the store, logs rows loaded, and reads dates as dd/mm/yyyy, yyyy-mm-dd or Excel day numbers. **Fix:** EXN's payment dates are Excel day numbers and were being lost, so every EXN invoice looked unpaid; 532,078 now have their payment date.
- First run: EXN 564,550 rows (64 rejected, 12,260 warned), Nova Forge 28,386 (398 rejected, 9,886 warned), Seismic 24,102 (10 rejected, 8,390 warned).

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
