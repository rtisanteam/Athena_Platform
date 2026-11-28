# File check utility

*Rab Bassi / Claude, 28 Nov 2026. Status: **phase 1 built** (single-file checks in CFGC, 6.11.13.027); phase 2 (series) next.*

## What it is for

Someone has a client file that needs checking **without loading it into the workbook**. It may come as one file or as
several part files (e.g. invoices in one, payments in another). A file check runs the same steps as the workbook's data
import — the checks, the column map and load, the file summary and the processed data — so when the import changes, the
check changes with it. Nothing it does touches the workbook's raw table, data store, processed data or column map.

Built in CFGC first; the plan is to move the data panel into Rtisan.Shared so Athena-CE gets it once the import engine is
installed there, and QwikWins can switch it on later.

## Decisions agreed

| Topic | Decision |
|---|---|
| How many | An organisation can have **at most 4 checks** at once; to start a fifth, delete one. **No expiry** (Rab, 28 Nov). |
| Who can use it | Portal admins first (the Tools menu and Data_Check's permissions); a permission change opens it to the client's administrators later. |
| When a check is finished | Download the processed data (CSV, tab 5). *Send to the workbook* is a later step. |
| Key for joining parts | **Invoice number + invoice value** together. Rows that match on both are combined into one record (each part's columns filled in). The same number with a different value (part payment, credit note, split line) stays a separate row. |
| Every part file | Must contain both the invoice number and the invoice value: a part without either is refused at upload. |
| Same key twice in one part | Flagged and kept apart, not guessed. |
| Several payment rows for one invoice | Amounts added up, the latest date kept. |
| Matching | Number: spaces, capitals and leading zeros ignored. Value: equal to the penny. |
| A row with no partner in another part | Kept, with the other part's columns empty, and listed on the merge screen; the checks then flag what is missing. |
| A series is processed | **Only when the person confirms all its files have been uploaded** (Rab, 28 Nov): parts are uploaded and kept, nothing is merged, imported or checked until then. |

## How it keeps the workbook's data apart (built)

Everything the import uses hangs off the data set's **owner** and **type**: the raw table, the data store, the processed
table, the column map, the file history, the row and rule decisions. A check is a **Data_Sets row with a CheckName**,
owner `CFGC` (so the standard checks 3.00 – 3.09 apply) and its own type `CHK_000001`, `CHK_000002` … So its tables
(`DHS_AData_Raw_Data_CFGC_CHK_000001`, `..._Store_...`, `Data_Processed_CFGC_CHK_000001`) and its column map rows are
its own: no new column in the column map. When a check starts, its column map is a **copy of the organisation's** for that
kind of file (keys and table names renamed), so known headings match; changes made in a check stay in the check.

`Data_Upload` (2.9) and `Data_Process` (1.1) take `@inDataSetID`; an upload of a check finds its check by itself (so
MAPCOLUMNS, STAGE, IMPORT and REJECTFILE need nothing new). Given a check they use its data set and the rules of the workbook
it was made from, never touch a workbook question, and log on the check, not on the workbook.

Tested on the server (28 Nov) with 500 EXN rows: profile → stage → import → checks → load → processed, all in
`CHK_000001` (489 passed, 11 warned); EXN's raw, store, processed data, column map and uploads unchanged; delete dropped
the check's 4 tables and views and removed its map, uploads and logs; a fifth check and a repeated name were refused.

## The screens (built)

- **Menu:** **Tools** (below My organisation, Portal admins) → **Check a file**.
- **Check a file** (`/tools/check-file`): "N of 4 used"; **New check** (name, the workbook whose checks and calculations to
  use, the kind of file; "Part of a series" is shown, greyed, for phase 2); the list — status, actions (**Open**, then a
  menu with *Delete the check*, confirmed), name, kind, workbook, file, data date, rows, started.
- **A check** (`/tools/check-file/{id}`): a banner saying nothing here changes the workbook's data; the same upload control
  and five tabs as the workbook (files, checks and rows, column map and load, file summary, processed data), pointed at the
  check; **Delete the check**. A check holds one file: remove it (before loading) to check another, or start a new check.

## Database (built)

- `Data_Sets`: CheckName, CheckPlaybookID, CheckSeries (sql/cfg/28 + 33). The index on organisation and kind is no longer
  unique; Data_Upload and Data_Check keep one data set per organisation and kind (a filtered unique index would break the
  writes of procedures created with QUOTED_IDENTIFIER OFF).
- `Data_Check` (sql/cfg/code/32): NEW (data set + copy of the column map; at most 4), DELETE (drops its tables and views,
  removes its map, uploads, history, decisions and logs, rebuilds Data_Rows_View).
- `Portal_Data_Checks` (the list), `Data_Sources_View` 1.3 (CheckName, IsCheck …).
- Permissions: Data_Check NEW / DELETE = PortalAdmin. Screen instructions: CheckFiles, CheckFile.

## Phases

1. **Single-file checks in CFGC — built** (6.11.13.027).
2. **Series.** New check with *Part of a series*: upload the parts (kept, each with its history, nothing processed); the
   person confirms **All the files are here**; then the parts are read, checked for both key columns, joined on the key
   with the rules above, and the summary shown (rows per part, combined, no partner, key twice in a part, payments added
   up); **Use the merged file** sends one merged file through the normal flow. Adding a part after that asks to merge again.
3. **Shared + Athena-CE.** Move the data panel, upload control and Tools pages into Rtisan.Shared; install the import engine
   (DHS tables and procedures, Data_Upload, Data_Process, Data_Check) in ACE; switch Tools on there.
4. **Later:** *Send to the workbook*; open Tools to the client's administrators; offer a check's column map changes back to
   the workbook.
