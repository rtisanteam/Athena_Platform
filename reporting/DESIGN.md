# Rtisan.Reporting: design note

**Status:** draft for approval · 2 November 2026 · for AthenaCE first, then CFGC and QwikWins

## 1. What it is

A reporting module, built once, that any Rtisan Blazor app can add. It:

- reads data points from one simple table (report name, date, title, value);
- draws them as a **live, clickable chart**: hover for values, click the legend to show or hide series, zoom;
- has a **report builder**: pick the data, pick the chart type, choose which series to show, name it, save it;
- lets the app place a saved report anywhere with one line, e.g. `<SavedReport Name="ISO progress" />`.

It is a **Razor Class Library** (`Rtisan.Reporting`), a component package the app includes, not a separate application. The charts render inside the app's own pages, using the app's sign-in, styling and database connection. There is nothing extra to host or pay for.

## 2. Adding it to an app

1. Reference the package `Rtisan.Reporting`.
2. Run its database script (`RPT_01_reporting.sql`) once against the app's database. It is safe to run again.
3. Register it in `Program.cs` with the app's own adapter (section 5):
   ```csharp
   builder.Services.AddRtisanReporting<AceReportingHost>();
   ```
4. Use the components on any page:
   ```razor
   <SavedReport Name="ISO progress" />                      @* a saved report *@
   <ReportBuilder />                                        @* the designer screen *@
   <ChartView Type="ChartType.Line" Points="myPoints" />    @* draw data passed in directly, nothing saved *@
   ```
   `ChartView` is the "pass the data in, get a chart back" route: the app hands over a list of points and gets an interactive chart, with no table involved.

## 3. Data

Everything lives in its own schema, **`RPT`**, so it never clashes with an app's tables (AthenaCE's are in `ACE`).

### RPT.Report_Data: the data points

| Column | Type | Meaning |
|---|---|---|
| ReportDataID | bigint identity | key |
| TenantID | nvarchar(20) | whose data it is (AthenaCE: the OrganisationsID) |
| ReportName | varchar(100) | the data set, e.g. `ISO progress` |
| DataDate | date | when the value applies |
| DataTitle | varchar(100) | what it is, e.g. `Access control` |
| DataValue | decimal(18,4) | the number |
| Created | datetime | when it was written |

There is one row per value. A data set is all the rows with the same TenantID and ReportName. A unique index on (TenantID, ReportName, DataDate, DataTitle) means writing the same point twice updates it rather than duplicating it.

### RPT.Report_Definitions: saved reports

| Column | Meaning |
|---|---|
| ReportID, TenantID | key, owner |
| Title, Description | what people see |
| DataSource | the ReportName it reads |
| ChartType | Column, StackedColumn, Bar, Line, Area, Pie, Donut, Radar |
| DateRange | All, Latest, Last N periods, or From / To |
| SeriesShown | which DataTitles (or dates, for radar) are switched on when it opens. Viewers can still toggle them; that only affects their own view. |
| Options | JSON: stacked, 100 %, data labels, colours, axis titles, target line |
| CreatedBy, Created, ModifiedBy, Modified | who and when |

### Procedures

- `RPT.Report_Data_Write`: adds or updates points in bulk (a table-valued parameter).
- `RPT.Report_Save` / `RPT.Report_Delete`: save or delete a report definition.
- `RPT.Portal_Report_Data` / `RPT.Portal_Reports`: views that return **only the current tenant's** rows (section 6).

The module ships plain SQL, with no AthenaCE conventions built in. AthenaCE adds its own audit trigger and `Transactions_` table for `Report_Definitions` in an AthenaCE script, as it does for its other tables.

## 4. How each chart reads the data

The same four columns drive every chart type; only how they are read changes:

| Chart | Categories (x-axis / slices / spokes) | Series (toggle in legend) | Value |
|---|---|---|---|
| Column, Bar, Line, Area | DataDate | each DataTitle | DataValue |
| Stacked column (or 100 %) | DataDate | each DataTitle, stacked | DataValue |
| Pie, Donut | DataTitle | one date (latest by default) | DataValue |
| Radar | DataTitle (spokes) | each DataDate (one shape per date) | DataValue |

"Line" and "multi-line" are the same chart with one or several series switched on.

## 5. The host adapter: what keeps it portable

The module never assumes how an app signs people in. Each app supplies one small class:

```csharp
public interface IReportingHost
{
    Task<DbConnection> OpenConnectionAsync();   // the app's own database connection
    string? TenantId { get; }                   // whose data this user may see
    string? UserName { get; }                   // for CreatedBy / ModifiedBy
    bool CanDesign { get; }                     // may create, change and delete reports
}
```

- **AthenaCE (`AceReportingHost`):** opens the connection through `AceDb`, so `Session_Resume` runs as for every other screen. TenantId is the session organisation. CanDesign is Org Admin, and never while viewing as another user.
- **CFGC / QwikWins:** their own few lines over their own sign-in.

## 6. Security

- **The tenant filter is enforced in the database, not only on screen.** On every connection, the module sets `SESSION_CONTEXT('RPT.TenantID')` from the adapter, and the `RPT.Portal_` views and procedures only see that tenant's rows. This is the same pattern AthenaCE already uses.
- Only users the adapter marks CanDesign can save or delete reports. The procedures check the same flag through session context.
- Data is never put in page addresses. All SQL is parameterised. Titles and labels are encoded before display.
- Roll-ups across an organisation tree (AthenaCE) are an AthenaCE choice. Its snapshot (section 7) can write roll-up data sets for a parent organisation.

## 7. Getting data into the table

The engine draws only what is in `Report_Data`, so each app decides what to record.

- **AthenaCE, first data set:** `ACE.Report_Snapshot_Compliance` runs nightly from the task queue and writes, per organisation:
  - `Compliance progress`: % answered and % achieved per workbook;
  - `Compliance by category`: % achieved per category (radar-ready);
  - `Risks`: open High / Medium / Low counts.

  Trend charts need history, so the snapshot should start running as soon as the first release ships.
- Apps can also write points directly through `IReportDataWriter.WriteAsync(points)`.

## 8. Charts

The charts use **Blazor-ApexCharts** (MIT licence, open source, native Blazor). It covers every type above and gives legend toggling, tooltips, zoom and download as PNG/SVG. Colours follow the host app's MudBlazor theme, including dark mode. The AthenaCE executive report's hand-drawn spider chart moves onto it.

## 9. Packaging and sharing

- Its own folder and repository, `Rtisan.Reporting`, separate from AthenaCE.
- Published as a versioned NuGet package. To begin with this can be a local folder feed on this machine, moving to GitHub Packages when the GitHub/Azure work happens. Each app picks up a new version when it is ready.
- This becomes the first of the **common components** shared across the AthenaCE, CFGC and QwikWins streams.

## 10. Releases

| Release | Delivers |
|---|---|
| **1** | The library project, the `RPT` tables, views and procedures, `ChartView` and `SavedReport` with all chart types, `AceReportingHost`, the nightly compliance snapshot, and the executive report's radar moved onto the new charts. Reports set up by script. |
| **2** | The **Report builder** screen (data, chart type, series, date range, preview, name, save), a **Reports** list in the sidebar, and pinning saved reports to the dashboard. |
| **3** (optional) | Server-side SVG/PNG of a saved report, for PDFs and emails. |

## 11. Decisions

1. **MudBlazor everywhere:** confirmed (2 Nov 2026). The module depends on MudBlazor, like the apps.
2. **Who designs reports:** proposed: Org Admins design; everyone in the organisation views. *Rab to confirm.*
3. **Personal or shared reports:** proposed: shared across the organisation only; personal reports could follow later. *Rab to confirm.*
4. **Snapshot frequency:** proposed: nightly. *Rab to confirm.*
5. **Roll-ups:** should a parent organisation (e.g. The Firm Ltd) see the combined data of the organisations below it in its reports? *Open: Rab to answer.*
