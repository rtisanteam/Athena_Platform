using System.Data;
using System.Text;
using Dapper;
using CFGC.Portal.Data;

namespace CFGC.Portal.Services;

/// <summary>A client's data file, from the workbook into the Data Harvester, through CFG.Data_Upload (sql/cfg/code/30).
/// The file is read the way BULK INSERT read it (the data set's code page, 850 by default; rows end with CR+LF only, so a
/// line break typed inside an Excel cell stays in its row), then sent in a few large batches (a table-valued parameter,
/// streamed like a bulk copy) to the staging table, and DHS_ImportFile reads it from there. No bulk rights or file access
/// are needed on the database server, so it works the same on Azure SQL.</summary>
public sealed class DataUploader(AceDb db)
{
    private const int BatchLines = 20_000;
    private const int LongSeconds = 900;          // a check of a few hundred thousand rows takes minutes

    public sealed record Step(string Text, double Percent);

    public Task<DataSetRow?> DataSetAsync() => db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set");

    public async Task<DataUploadRow?> ImportAsync(string workbookId, string? questionId, string fileName, string storageUri, string fullPath,
                                                  DateTime dataDate, DateTime? fileDate, IProgress<Step>? progress = null)
    {
        var set = await DataSetAsync();
        progress?.Report(new Step("Reading the file", 0));
        var text = await File.ReadAllTextAsync(fullPath, Encoding.GetEncoding(set?.CodePage ?? 850));
        var lines = text.Split("\r\n");
        var count = lines.Length > 0 && lines[^1].Length == 0 ? lines.Length - 1 : lines.Length;
        if (count < 2) throw new AceUserException("The file has no data rows.");

        for (var start = 0; start < count; start += BatchLines)
        {
            var table = new DataTable();
            table.Columns.Add("LineNumber", typeof(int));
            table.Columns.Add("LineText", typeof(string));
            for (var i = start; i < Math.Min(count, start + BatchLines); i++) table.Rows.Add(i + 1, lines[i]);
            await db.ProcAsync<object>("Data_Upload", new
            {
                inCmd = "STAGE", inWorkbookID = workbookId, inAppend = start > 0,
                inLines = table.AsTableValuedParameter(db.TypeName("Data_Upload_Lines"))
            }, LongSeconds);
            progress?.Report(new Step($"Sending lines ({Math.Min(count, start + BatchLines):N0} of {count:N0})", 60.0 * Math.Min(count, start + BatchLines) / count));
        }

        progress?.Report(new Step("Importing into the Data Harvester", 70));
        var result = await db.ProcAsync<DataUploadRow>("Data_Upload", new
        {
            inCmd = "IMPORT", inWorkbookID = workbookId, inQuestionID = questionId, inFileName = fileName, inStorageURI = storageUri,
            inDataDate = dataDate.Date, inFileDate = fileDate
        }, LongSeconds);
        progress?.Report(new Step("Imported", 100));
        return result.FirstOrDefault();
    }

    public Task<List<DataValidationRow>> CheckAsync(string workbookId, bool rebuildStore = false) =>
        db.ProcAsync<DataValidationRow>("Data_Upload", new { inCmd = "BUILD", inWorkbookID = workbookId, inRebuild = rebuildStore }, LongSeconds);

    /// <summary>Saves the column map's changes, then checks again with the store rebuilt.</summary>
    public Task<List<DataValidationRow>> SaveMapAsync(string workbookId, IEnumerable<ColumnMapRow> changed) =>
        db.ProcAsync<DataValidationRow>("Data_Upload", new
        {
            inCmd = "MAP", inWorkbookID = workbookId,
            inJson = System.Text.Json.JsonSerializer.Serialize(changed.Select(c => new
            {
                c.DataKey, c.ForDataHub, c.DesiredTitle, c.DesiredType, c.DesiredLength, c.DeDuplicateField, c.LoadIfNotNULL
            }))
        }, LongSeconds);

    public async Task<DataLoadRow?> LoadAsync(string workbookId) =>
        (await db.ProcAsync<DataLoadRow>("Data_Upload", new { inCmd = "LOAD", inWorkbookID = workbookId }, LongSeconds)).FirstOrDefault();

    /// <summary>Every row a rule flagged: Reject (its warnings), Accept (its rejections) or Clear (undo those decisions).</summary>
    public Task OverrideRuleAsync(string workbookId, string ruleCode, string action, string? reason) =>
        db.ProcAsync<object>("Data_Upload", new { inCmd = "OVERRIDERULE", inWorkbookID = workbookId, inRuleCode = ruleCode, inAction = action, inReason = reason }, 300);

    /// <summary>Accept (load it anyway), Reject (keep it out) or Clear (undo) a row.</summary>
    public Task OverrideAsync(string workbookId, int rawRowId, string action, string? reason) =>
        db.ProcAsync<object>("Data_Upload", new { inCmd = "OVERRIDE", inWorkbookID = workbookId, inRowID = rawRowId, inAction = action, inReason = reason }, 120);
}
