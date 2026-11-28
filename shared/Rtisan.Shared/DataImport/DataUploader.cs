using Rtisan.Shared.Platform;
using System.Data;
using System.Text.Json;
using Dapper;

namespace Rtisan.Shared.DataImport;

/// <summary>A client's data file, from the workbook into the Data Harvester, through CFG.Data_Upload (sql/cfg/code/30).
/// The portal reads the file itself (<see cref="DataFileReader"/>: CSV or Excel) and works by column NAME:
///   1. Profile  the file's columns are matched to the data set's fields: by key, by an alias learned earlier, or (where the
///               field allows it) suggested by a similar name. All matched = Mapped; otherwise Needs mapping.
///   2. Map      the person maps each remaining column to a field, or adds it as a new field (the first file of a data set
///               builds the whole map this way).
///   3. Import   the rows are sent in the column map's own order (first line = the field keys), so DHS_ImportFile, which
///               works by position, always sees the same order whatever the client's file had. Sent in a few large
///               batches (a table-valued parameter, streamed like a bulk copy); no bulk rights or file access are needed on
///               the database server, so it works the same on Azure SQL.</summary>
public sealed class DataUploader(AceDb db, FileStorage files)
{
    private const int BatchLines = 20_000;
    private const int LongSeconds = 900;          // a check of a few hundred thousand rows takes minutes
    private const char StageSeparator = '\u001F'; // the unit separator: never typed in a value

    public sealed record Step(string Text, double Percent);

    /// <summary>A person's decision for one column of the file: Map (to <see cref="DataKey"/>) or Add (a new field).</summary>
    public sealed class ColumnDecision
    {
        public int Position { get; set; }
        public string Action { get; set; } = "Add";
        public string? DataKey { get; set; }
        public bool ForDataHub { get; set; } = true;
        public string? DesiredTitle { get; set; }
        public string DeDuplicateField { get; set; } = "NO";
        public string DesiredType { get; set; } = "varchar";
        public int? DesiredLength { get; set; }
        public string LoadIfNotNULL { get; set; } = "YES";
        public string ForHubAutoDetect { get; set; } = "YES";
    }

    /// <summary>Which workbook and which kind of file (Transactions, Supplier ...): each kind has its own data set. A file check
    /// (Tools > Check a file) gives its own data set too (DataSetId), so nothing it does touches the workbook's data.</summary>
    public sealed record DataScope(string PlaybookId, string FileKind, string? DataSetId = null)
    {
        public bool IsCheck => DataSetId is not null;
    }

    /// <summary>The signed-in organisation's data set for a kind of file (none until its first file is uploaded); not a file check.</summary>
    public Task<DataSetRow?> DataSetAsync(string fileKind) =>
        db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set where FileKind = @k and IsCheck = 0", new { k = fileKind });

    /// <summary>The data set a scope works on: the file check's own, or the organisation's for the kind of file.</summary>
    public Task<DataSetRow?> DataSetAsync(DataScope s) => s.DataSetId is { } id
        ? db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set where Data_SetsID = @id", new { id })
        : DataSetAsync(s.FileKind);

    public Task<DataSetRow?> DataSetOfTypeAsync(string reportType) =>
        db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set where ReportType = @t", new { t = reportType });

    /// <summary>The data set's fields (the column map, without the harvester's own System rows), in map order.</summary>
    public Task<List<ColumnMapRow>> FieldsAsync(string reportType) =>
        db.QueryAsync<ColumnMapRow>("select * from {S}.Portal_Data_ColumnMap where IsSystem = 0 and ReportType = @t order by SourceColumnNumber", new { t = reportType });

    public Task<DataUploadRow?> UploadAsync(string uploadId) =>
        db.FirstAsync<DataUploadRow>("select * from {S}.Portal_Data_Uploads where Data_UploadsID = @id", new { id = uploadId });

    /// <summary>What was done to the upload, oldest first.</summary>
    public Task<List<UploadEventRow>> EventsAsync(string uploadId) =>
        db.QueryAsync<UploadEventRow>("select * from {S}.Portal_Data_Upload_Events where Data_UploadsID = @id order by EventDate, ID", new { id = uploadId });

    /// <summary>The uploads a new file would replace when it is loaded: the same file name or the same data date (not those
    /// rejected, replaced already, or already being replaced by another upload).</summary>
    public Task<List<DataUploadRow>> WouldReplaceAsync(string reportType, string fileName, DateTime dataDate) =>
        db.QueryAsync<DataUploadRow>("""
            select * from {S}.Portal_Data_Uploads
            where  ReportType = @t and (SourceFileName = @f or DataDate = @d) and UploadStatus not in ('Rejected', 'Superseded') and SupersededByID is null
            order  by UploadedDate
            """, new { t = reportType, f = fileName, d = dataDate.Date });

    public Task<List<UploadColumnRow>> UploadColumnsAsync(string uploadId) =>
        db.QueryAsync<UploadColumnRow>("select * from {S}.Portal_Data_Upload_Columns where Data_UploadsID = @id order by FilePosition", new { id = uploadId });

    /// <summary>The choices for the column map's options (keywords DHS_Map_*), first = the default.</summary>
    public Task<List<DataChoice>> ChoicesAsync() =>
        db.QueryAsync<DataChoice>("select Category, Value, Label, SortOrder from {S}.Portal_Choices where Category like 'DHS[_]Map[_]%' order by Category, SortOrder");

    // ------------------------------------------------------------------ 1. profile
    public async Task<DataUploadRow?> ProfileAsync(DataScope scope, string? answerDataId, string fileName, string storageUri, string fullPath,
                                                   DateTime dataDate, DateTime? fileDate)
    {
        var set = await DataSetAsync(scope);
        var parsed = DataFileReader.Read(fullPath, set?.HeaderLine ?? 1, set?.CodePage ?? 1252);
        if (parsed.Rows.Count == 0) throw new AceUserException("The file has a header but no data rows.");
        var fields = set is null ? [] : await FieldsAsync(set.ReportType!);
        var json = JsonSerializer.Serialize(Match(parsed.Columns, fields).Select(m => new
        {
            m.Column.Position, m.Column.Header, Key = m.Column.Key, m.Column.MaxLength, Samples = string.Join("\n", m.Column.Samples),
            m.MatchType, m.DataKey
        }));
        return (await db.ProcAsync<DataUploadRow>("Data_Upload", new
        {
            inCmd = "PROFILE", inPlaybookID = scope.PlaybookId, inDataSetID = scope.DataSetId, inAnswerDataID = answerDataId, inFileKind = scope.FileKind, inFileName = fileName, inStorageURI = storageUri,
            inFormat = parsed.Format, inRows = parsed.Rows.Count, inDataDate = dataDate.Date, inFileDate = fileDate, inJson = json
        }, LongSeconds)).FirstOrDefault();
    }

    public sealed record ColumnMatch(DataFileReader.FileColumn Column, string MatchType, string? DataKey);

    /// <summary>Each file column against the fields: the same key (Matched), a key mapped to the field before (Alias), or a
    /// similar name on a field that allows it (Suggested: shown to the person to confirm). A field feeds one column only.</summary>
    public static List<ColumnMatch> Match(IReadOnlyList<DataFileReader.FileColumn> columns, List<ColumnMapRow> fields)
    {
        var used = new HashSet<string>();
        var result = new ColumnMatch?[columns.Count];
        static IEnumerable<string> Aliases(ColumnMapRow f) => (f.SourceColumnAliases ?? "").Split('|', StringSplitOptions.RemoveEmptyEntries);
        for (var i = 0; i < columns.Count; i++)
        {
            var key = columns[i].Key;
            var f = fields.FirstOrDefault(x => !used.Contains(x.DataKey!) && string.Equals(x.SourceColumnName, key, StringComparison.OrdinalIgnoreCase));
            var type = "Matched";
            if (f is null) { f = fields.FirstOrDefault(x => !used.Contains(x.DataKey!) && Aliases(x).Contains(key, StringComparer.OrdinalIgnoreCase)); type = "Alias"; }
            if (f is not null) { used.Add(f.DataKey!); result[i] = new(columns[i], type, f.DataKey); }
        }
        for (var i = 0; i < columns.Count; i++)
        {
            if (result[i] is not null) continue;
            var c = DataFileReader.Compact(columns[i].Key);
            var f = fields.Where(x => !used.Contains(x.DataKey!) && !string.Equals(x.ForHubAutoDetect, "NO", StringComparison.OrdinalIgnoreCase))
                          .FirstOrDefault(x => Similar(c, DataFileReader.Compact(x.SourceColumnName)) || Similar(c, DataFileReader.Compact(x.DesiredTitle))
                                               || Aliases(x).Any(a => Similar(c, DataFileReader.Compact(a))));
            if (f is not null) { used.Add(f.DataKey!); result[i] = new(columns[i], "Suggested", f.DataKey); }
            else result[i] = new(columns[i], "New", null);
        }
        return result.Select(r => r!).ToList();
    }

    private static bool Similar(string a, string b) =>
        a.Length > 0 && b.Length > 0 && (a == b || (Math.Min(a.Length, b.Length) >= 4 && (a.StartsWith(b) || b.StartsWith(a))));

    // ------------------------------------------------------------------ 2. map
    public async Task<DataUploadRow?> MapColumnsAsync(string uploadId, IEnumerable<ColumnDecision> decisions) =>
        (await db.ProcAsync<DataUploadRow>("Data_Upload", new
        {
            inCmd = "MAPCOLUMNS", inUploadID = uploadId,
            inJson = JsonSerializer.Serialize(decisions.Select(d => new
            {
                d.Position, d.Action, d.DataKey, d.ForDataHub, d.DesiredTitle, d.DeDuplicateField, d.DesiredType,
                DesiredLength = d.DesiredType == "varchar" ? d.DesiredLength : 0, d.LoadIfNotNULL, d.ForHubAutoDetect
            }))
        }, LongSeconds)).FirstOrDefault();

    public async Task<DataUploadRow?> RejectAsync(string uploadId, string reason) =>
        (await db.ProcAsync<DataUploadRow>("Data_Upload", new { inCmd = "REJECTFILE", inUploadID = uploadId, inReason = reason }, LongSeconds)).FirstOrDefault();

    // ------------------------------------------------------------------ 3. import
    /// <summary>Reads the saved file again and sends its rows in the column map's order (a field this file does not have is
    /// left empty), then imports them.</summary>
    public async Task<DataUploadRow?> ImportAsync(string uploadId, IProgress<Step>? progress = null)
    {
        var up = await UploadAsync(uploadId) ?? throw new AceUserException("Upload not found.");
        if (up.UploadStatus is "Profiled" or "Needs mapping") throw new AceUserException("Map the columns of the file first.");
        var set = await DataSetOfTypeAsync(up.ReportType!);
        progress?.Report(new Step("Reading the file", 0));
        var parsed = DataFileReader.Read(await files.PathOfAsync(up.StorageURI!), set?.HeaderLine ?? 1, set?.CodePage ?? 1252);
        var columns = await UploadColumnsAsync(uploadId);
        if (parsed.Columns.Count != columns.Count) throw new AceUserException("The saved file no longer matches this upload: upload it again.");
        var Line = StagedLine(parsed, columns, await FieldsAsync(up.ReportType!));
        var count = parsed.Rows.Count + 1;
        for (var start = 0; start < count; start += BatchLines)
        {
            var table = new DataTable();
            table.Columns.Add("LineNumber", typeof(int));
            table.Columns.Add("LineText", typeof(string));
            for (var i = start; i < Math.Min(count, start + BatchLines); i++) { var (number, text) = Line(i); table.Rows.Add(number, text); }
            await db.ProcAsync<object>("Data_Upload", new
            {
                inCmd = "STAGE", inUploadID = uploadId, inAppend = start > 0,
                inLines = table.AsTableValuedParameter(db.TypeName("Data_Upload_Lines"))
            }, LongSeconds);
            progress?.Report(new Step($"Sending rows ({Math.Min(count, start + BatchLines) - 1:N0} of {count - 1:N0})", 60.0 * Math.Min(count, start + BatchLines) / count));
        }

        progress?.Report(new Step("Importing into the Data Harvester", 70));
        var result = await db.ProcAsync<DataUploadRow>("Data_Upload", new { inCmd = "IMPORT", inUploadID = uploadId }, LongSeconds);
        progress?.Report(new Step("Imported", 100));
        return result.FirstOrDefault();
    }

    /// <summary>Line i of what is staged: 0 = the field keys (line number 1), then each row of the file under its row number
    /// in the file (which DHS_ImportFile keeps as SourceRowNumber), its values in the column map's order (taken from whichever
    /// file column feeds each field; empty where the file has none), separated by the unit separator.</summary>
    public static Func<int, (int Number, string Text)> StagedLine(DataFileReader.ParsedFile parsed, List<UploadColumnRow> columns, List<ColumnMapRow> fields)
    {
        var at = fields.Select(f => columns.FirstOrDefault(c => c.DataKey == f.DataKey)?.FilePosition - 1 ?? -1).ToArray();
        return i => i == 0
            ? (1, string.Join(StageSeparator, fields.Select(f => f.SourceColumnName)))
            : (parsed.RowNumbers[i - 1], string.Join(StageSeparator, at.Select(p => p < 0 ? "" : parsed.Rows[i - 1][p].Replace(StageSeparator, ' '))));
    }

    // ------------------------------------------------------------------ checks, map changes, load, row decisions
    public Task<List<DataValidationRow>> CheckAsync(DataScope s, bool rebuildStore = false) =>
        db.ProcAsync<DataValidationRow>("Data_Upload", new { inCmd = "BUILD", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId, inRebuild = rebuildStore }, LongSeconds);

    /// <summary>Saves the column map's changes, then checks again with the store rebuilt.</summary>
    public Task<List<DataValidationRow>> SaveMapAsync(DataScope s, IEnumerable<ColumnMapRow> changed) =>
        db.ProcAsync<DataValidationRow>("Data_Upload", new
        {
            inCmd = "MAP", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId,
            inJson = JsonSerializer.Serialize(changed.Select(c => new
            {
                c.DataKey, c.ForDataHub, c.DesiredTitle, c.DesiredType, c.DesiredLength, c.DeDuplicateField, c.LoadIfNotNULL, c.ForHubAutoDetect,
                c.Confirmed
            }))
        }, LongSeconds);

    public async Task<DataLoadRow?> LoadAsync(DataScope s) =>
        (await db.ProcAsync<DataLoadRow>("Data_Upload", new { inCmd = "LOAD", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId }, LongSeconds)).FirstOrDefault();

    /// <summary>The fields the workbook asks for in this kind of file, in rule order: those of the kind's upload item, otherwise the
    /// Transactions item's (as CFG.Data_Process uses them).</summary>
    public async Task<List<WorkbookFieldRow>> WorkbookFieldsAsync(DataScope s)
    {
        var all = await db.QueryAsync<WorkbookFieldRow>("""
            select r.Name, IsMandatory = cast(isnull(r.IsMandatory, 0) as bit), r.AllowEmpty, AnswerDataId = r.Playbooks_AnswerDataID, d.DataSetKind
            from   {S}.Playbooks_Rules r
            join   {S}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
            join   {S}.Portal_Playbooks p on p.PlaybooksID = r.PlaybooksID
            where  r.PlaybooksID = @p and {S}.KWName(r.RuleKindID) = 'Field' and r.IsIncluded = 1
            order  by r.RuleOrder, r.ID
            """, new { p = s.PlaybookId });
        var item = all.FirstOrDefault(f => f.DataSetKind == s.FileKind)?.AnswerDataId
                   ?? all.FirstOrDefault(f => f.DataSetKind == "Transactions")?.AnswerDataId
                   ?? all.FirstOrDefault()?.AnswerDataId;
        return all.Where(f => f.AnswerDataId == item).ToList();
    }

    /// <summary>A name as the matching sees it: spaces, _ - . / ? and capitals ignored (as CFG.Data_Process).</summary>
    public static string MatchName(string? name) =>
        new string((name ?? "").Where(c => c is not (' ' or '_' or '-' or '.' or '/' or '?')).ToArray()).ToLowerInvariant();

    // ------------------------------------------------------------------ 5. process (CFG.Data_Process, sql/cfg/code/40)
    /// <summary>Works out the workbook's calculations on the loaded data, into the processed data (rebuilt every time).</summary>
    public async Task<DataProcessRow?> ProcessAsync(DataScope s) =>
        (await db.ProcAsync<DataProcessRow>("Data_Process", new { inCmd = "RUN", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId }, LongSeconds)).FirstOrDefault();

    /// <summary>What the processed data holds now (when, rows, the ageing date, whether a load has happened since).</summary>
    public async Task<DataProcessRow?> ProcessStatusAsync(DataScope s) =>
        (await db.ProcAsync<DataProcessRow>("Data_Process", new { inCmd = "STATUS", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId })).FirstOrDefault();

    /// <summary>Every row a rule flagged: Exclude (its warnings), Include (its rejections) or Clear (undo those decisions).</summary>
    public Task OverrideRuleAsync(DataScope s, string ruleCode, string action, string? reason) =>
        db.ProcAsync<object>("Data_Upload", new { inCmd = "OVERRIDERULE", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId, inRuleCode = ruleCode, inAction = action, inReason = reason }, 300);

    /// <summary>Include (load it although a check flagged it), Exclude (keep it out) or Clear (undo) a row.</summary>
    public Task OverrideAsync(DataScope s, int rawRowId, string action, string? reason) =>
        db.ProcAsync<object>("Data_Upload", new { inCmd = "OVERRIDE", inPlaybookID = s.PlaybookId, inFileKind = s.FileKind, inDataSetID = s.DataSetId, inRowID = rawRowId, inAction = action, inReason = reason }, 120);

    // ------------------------------------------------------------------ file checks (Tools > Check a file; CFG.Data_Check, sql/cfg/code/32)
    /// <summary>The checks an organisation can have at once (CFG.Data_Check keeps to it too).</summary>
    public const int MaxChecks = 4;

    /// <summary>The signed-in organisation's file checks, newest first, each with its file.</summary>
    public Task<List<DataCheckRow>> ChecksAsync() =>
        db.QueryAsync<DataCheckRow>("select * from {S}.Portal_Data_Checks order by Created desc");

    public Task<DataCheckRow?> CheckAsync(string dataSetId) =>
        db.FirstAsync<DataCheckRow>("select * from {S}.Portal_Data_Checks where Data_SetsID = @id", new { id = dataSetId });

    /// <summary>Starts a check: its own data set, with a copy of the organisation's column map for the kind of file.</summary>
    public async Task<string?> NewCheckAsync(string playbookId, string fileKind, string name) =>
        (await db.ProcAsync<DataCheckRow>("Data_Check", new { inCmd = "NEW", inPlaybookID = playbookId, inFileKind = fileKind, inName = name })).FirstOrDefault()?.Data_SetsID;

    /// <summary>Deletes a check with all its tables, column map, files and history.</summary>
    public Task DeleteCheckAsync(string dataSetId) =>
        db.ProcAsync<object>("Data_Check", new { inCmd = "DELETE", inDataSetID = dataSetId }, LongSeconds);
}