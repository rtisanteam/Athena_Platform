# Data import v2: columns matched by name, templates, file-by-file mapping

Status (20 Nov 2026): **steps 1-3 built in CFGC 6.11.13.011** (reading CSV and Excel, matching by name, the mapping screen), with the column map defaults Rab set on 20 Nov and the options as keywords (DHS_Map_*). Row decisions are Include / Exclude. Replacing by file name or data date at load, per-file view and history: 6.11.13.016. Templates (step 4) and the task queue (step 5) are still to do.

## Why

The Data Harvester was built for files that someone had already prepared by hand. `DHS_ImportFile` lines the
columns up **by position**: column 3 of the file must be column 3 of the map. Raw columns are named after their
position (`C00003`). When the client's own export arrives, any change breaks the import:

- a column moves (EXN: COUNTRY from column 3 to column 5);
- a column is renamed or added;
- a column is duplicated;
- a pre-processing column is dropped (DataDate and Business, removed today).

On 20 Nov the EXN map had to be renumbered by hand in the database to get the import going again.

Looking at the EXN file also showed:

- **Quoted headers that run over two lines.** For example `"COUNTRY \n(if there are differing countries)"`. The
  current split on `~` does not understand quotes.
- **The wrong code page.** `€` is byte 0x80 (Windows-1252), but the data sets read the file as code page 850, which
  shows it as `Ç`. That is where `INVOICE_VALUE_Ç` comes from.

## The idea: fields have an identity; positions belong to one file

Two things that are mixed together today are kept apart:

| | Today | v2 |
|---|---|---|
| **Data set fields** (the live column map) | A column number, renumbered when the file changes | A stable field: key, raw column, title, type, For data hub. Never renumbered. A new field gets the next raw column. A field no longer sent is kept and marked *Not received*. |
| **The file's columns** | Assumed to equal the fields | Read from each file's header and kept per upload: position, header text, sample values, and the field each one maps to. |

The raw table's columns are the **fields** (`C00001`… stay as they are, so the existing data and the store keep
working). The order of the columns in a file no longer matters: the insert takes each field from whichever file
column was mapped to it.

## Matching a file to the fields

At upload, after the file is staged, a new step **PROFILE** reads the header and matches every file column:

1. **Name.** Matched on the header *normalised*: case, spaces, punctuation and the second header line are ignored,
   and `€`, `£` and `$` are kept. So `COUNTRY (if there are differing countries)` = `COUNTRY` = `Country`.
2. **Alias.** Matched on a name this data set has learned. Every time someone maps a column by hand, its header is
   saved as an alias of that field, so next month's file matches by itself.
3. **Duplicates.** Two file columns with the same normalised name are both called `<name>_Column_N`, marked
   *Duplicate*, and never matched by themselves. The person picks which one feeds the field (or neither).
4. **Not matched.** The column is marked *New*.
5. **Missing.** A field that no file column matches is *Missing*. It is a warning (the field is left empty for that
   file) unless the field is marked **Required**, in which case the file cannot be imported.

The outcome decides what happens next:

| Outcome | Next |
|---|---|
| Every column matched by name or alias, no duplicates, no required field missing | Imported straight away. Later this becomes task 1 in the task queue. |
| Anything new, duplicated or missing | **Needs mapping**: the upload waits for the mapping screen. |
| First file for this data set (no fields yet) | **Needs mapping**: every column is New and defaults to *Add as a new field*. This is how the first map is built. |

## The mapping screen (Data tab, per upload)

One row per file column, next to the live fields:

| File column (position, header) | Sample values (first 3) | Match | Maps to live field | Action |
|---|---|---|---|---|
| 5 COUNTRY (if there are differing countries) | Ireland, Ireland, Ireland | Name | Country (C00003) | Use |
| 3 Region (if multiple regions) | UK&I, UK&I | Name | Region (C00004) | Use |
| 21 Days Overdues | | New | (choose) | Add as a new field / Map to … / Ignore |
| 7 Status_Column_7 | Invoice | Duplicate | (choose) | Use / Ignore |

Below the rows:

- the live fields this file does not have (Missing), with Required ones in red;
- the actions **Save mapping and import** and **Reject the whole file** (the reason is asked).

*Add as a new field* opens the existing field settings: title, type, length, For data hub. Every hand mapping is
saved as an alias, so it is only done once per header.

## DHS_ImportFile

`DHS_ImportFile` keeps its two paths:

- `BULKIMPORT`, the old file-path route by position, stays for the scripted import (`CFG_App\Import`).
- The staged route, used by the portal, changes in three ways:
  1. **The header check by position is replaced** by the profile above. `DHS_ImportFile` no longer decides whether a
     file matches; it refuses only an upload that is not *Mapped*.
  2. **The insert is built from the upload's mapping:**
     `insert into raw (C00003, C00004, …) select max(case when ordinal = 5 then value end), max(case when ordinal = 3 …)`.
     A field with no column gets NULL. A new field is added to the raw table (and the store) before the insert.
  3. **The lines are split by the portal, not by `STRING_SPLIT`.** The portal parses each line properly (quotes,
     separators inside quotes, line breaks inside a cell) and stages the values already split: one row per cell
     (line, ordinal, value). This removes the `~`-in-a-value problem and makes reading an `.xlsx` the same code path.

The validation rules, overrides, BUILD and LOAD are untouched: they work on field names, which do not change.

## Replacing a file, and each file's history (6.11.13.016)

Agreed with Rab on 21 Nov: a file with the same file name **or** the same data date as an earlier one replaces it. The
swap happens when the new file is **loaded**, not when it is uploaded, so nothing is lost if the new file is abandoned.

| Step | What happens to the earlier file |
|---|---|
| Upload (PROFILE) | The portal lists the matches and asks Replace or Cancel. The earlier file gets `SupersededByID` and shows **Being replaced**. One that never imported any rows is Superseded at once. |
| Import | Its raw rows are moved to `<raw table>_Replaced` (`Data_Upload_Hold` HOLD), keeping their RawRowID, so they are out of the checks and the rows view. The data store still holds them. |
| Reject the new file | Its rows are moved back (RESTORE, with the same RawRowIDs, so row decisions still match) and it is no longer being replaced. |
| Load (one transaction) | The set-aside rows and their row decisions are deleted (DROP), the file is **Superseded**, and the store is refilled. Each file then records the rows it has loaded (`RowsLoaded`). A chain (A replaced by B, B by C) is followed. |

- **A loaded file is read-only.** It takes no row decisions and can't be rejected. It is still checked with the others,
  because the checks span the data set. A decision on a whole rule covers every file. If its rows loaded change at a later
  load, a **Reloaded** event records the new count.
- **History** (`Data_Upload_Events`, one row per step, with when, who, what, detail and a count) is written by
  `Data_Upload` at the end of each command.
- **Per-file view.** The portal counts the chosen file's rows by result and by rule from `Portal_Data_Rows`. The data set
  summary is still the last check's log.

## Templates

A template is the file a client fills in from their finance system: the columns CFGC wants, in a set order, with a
guidance row.

| | |
|---|---|
| **Kept in** | A new CodeStore table `Data_Templates`: data set (or the standard), version, file, status (Draft / Current / Retired), published date, notes, and the header *signature* (the normalised headers in order). |
| **Made by** | **Generate from the live fields** (title + guidance text), or **upload a template** (an admin uploads an edited file). Either way it becomes a new version. |
| **Version** | `major.minor`. Major means columns were added, removed or renamed; minor means guidance or order changed only. One Current version per data set; publishing a new one retires the old. |
| **Download** | On 2.5 Transaction file: *Download template v1.2*. Every download is logged in `Data_Template_Downloads` (who, when, version). |
| **"Do I have the latest?"** | 2.5 shows: *Current template v1.2, published 12 Dec. You last downloaded v1.1 on 3 Nov: download the new one.* |
| **Recognising the version in an upload** | No hidden marker is needed: the upload's header signature is compared with each version's. The upload then shows *Matches template v1.1 (an older version)* or *Matches no template*. |

Templates and the mapping work together: a client who uses the Current template matches by name every time. A
client who sends their own export gets mapped once, and the aliases keep it working.

## New and changed objects

| Object | Change |
|---|---|
| `DHS_ConfigDataColumnMap` | Gains `Required`, `FieldStatus` (Active / Not received / Retired) and a `Normalised` name. Rows are never renumbered again. |
| `Data_Field_Aliases` (CodeStore) | Data set, field key, normalised header, learned from (upload), by, date. |
| `Data_Upload_Columns` (CodeStore) | Upload, position, header text, normalised header, samples, match (Name / Alias / Hand / New / Duplicate / Ignored), field key. |
| `Data_Upload_Cells` (type) | Replaces `Data_Upload_Lines` for staging: line, ordinal, value. |
| `Data_Uploads` | Statuses Staged → Needs mapping / Mapped → Imported / Failed / Rejected; `TemplateVersion` matched. |
| `Data_Templates`, `Data_Template_Downloads` (CodeStore) | As above. |
| `Data_Sets` | `CodePage` 1252 (Windows), not 850. |
| `Data_Upload` procedure | New commands: PROFILE, MAPCOLUMN, ADDFIELD, IGNORE, REJECTFILE. IMPORT requires *Mapped*. |
| `DHS_ImportFile` | Staged route as above. `BULKIMPORT` unchanged. |

## Steps (each one a release that can be tested on its own)

1. **Reading the file properly.** The portal parses CSV (quotes, two-line headers, comma or `~`, detected) and
   `.xlsx` (the first sheet), staged as cells. Code page 1252.
2. **Fields with identity, and the profile.** Matching by name and alias, duplicates, missing and required fields.
   `DHS_ImportFile` inserts by mapping. The EXN file with COUNTRY moved imports without any change to the map.
3. **The mapping screen.** Side by side, add field, ignore, reject the file, aliases learned.
4. **Templates.** Generate or upload, versions, download log, the "latest?" message, recognising the version on
   upload.
5. **Task queue.** Profile + import + validation as task 1 and build + load as task 2, with notifications. This waits
   for the TaskQ plan.

## Decisions needed

1. **Template format.** `.xlsx` (recommended: what clients work in, with a guidance row and the column widths set;
   the portal reads it directly) or CSV?
2. **One standard template or one per client?** Recommended: one **CFGC standard AR template** (the fields every AR
   review needs). A client's data set starts from it and may add its own columns. The alternative is a separate
   template per client data set.
3. **A missing field.** Recommended: a warning by default, blocking only for fields marked Required (for example
   Invoice number, Invoice date, Invoice value).
4. **Files that match perfectly.** Recommended: imported straight away, with no stop at the mapping screen.
   Alternative: always show the mapping for confirmation.
