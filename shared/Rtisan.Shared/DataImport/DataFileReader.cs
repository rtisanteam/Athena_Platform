using Rtisan.Shared.Platform;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using ExcelDataReader;

namespace Rtisan.Shared.DataImport;

/// <summary>Reads a client's data file the way a person sees it, whatever produced it:
///  - Excel (.xlsx, .xls): the first sheet. Dates come out as dd/MM/yyyy and numbers as plain numbers, as in a CSV.
///  - CSV / text: the separator is detected (~ , ; tab |). Quoted values may hold separators and line breaks, so a
///    header typed on two lines in Excel ("COUNTRY" + "(if there are differing countries)") stays one column. The text is
///    read as UTF-8 when it is valid UTF-8, otherwise as Windows-1252 (where € is byte 0x80).
/// Every column gets a <see cref="FileColumn.Key"/>: its header made safe for a column name (letters, digits and _),
/// unique in the file. The real header is kept as it is, line break included.</summary>
public static partial class DataFileReader
{
    public const int SampleCount = 3;

    public sealed record FileColumn(int Position, string Header, string Key, int MaxLength, string[] Samples);

    /// <summary>The file as read. <see cref="RowNumbers"/>[i] is the row <see cref="Rows"/>[i] was on in the file, numbered as Excel numbers
    /// rows (the first record of the file is row 1, so the header is usually row 1); blank rows are left out.</summary>
    public sealed record ParsedFile(string Format, string? Separator, IReadOnlyList<FileColumn> Columns, List<string[]> Rows, List<int> RowNumbers);

    public static ParsedFile Read(string path, int headerLine = 1, int fallbackCodePage = 1252)
    {
        var ext = Path.GetExtension(path).ToLowerInvariant();
        List<string[]> records;
        string format; string? sep = null;
        if (ext is ".xlsx" or ".xls")
        {
            records = ReadExcel(path);
            format = ext == ".xlsx" ? "Excel (.xlsx)" : "Excel (.xls)";
        }
        else
        {
            var text = Decode(File.ReadAllBytes(path), fallbackCodePage, out var encodingName);
            sep = DetectSeparator(text);
            records = ParseDelimited(text, sep[0]);
            format = $"Text ({encodingName}, separated by {SeparatorName(sep)})";
        }

        var h = Math.Max(1, headerLine) - 1;
        if (records.Count <= h) throw new AceUserException("The file is empty: no header row was found.");
        var header = records[h];
        // blank rows are left out; each row keeps its number in the file (record index + 1, as Excel numbers rows)
        var kept = Enumerable.Range(h + 1, records.Count - h - 1).Where(i => records[i].Any(v => !string.IsNullOrWhiteSpace(v))).ToList();
        var rows = kept.Select(i => records[i]).ToList();
        var rowNumbers = kept.Select(i => i + 1).ToList();
        var width = Math.Max(header.Length, rows.Count == 0 ? 0 : rows.Max(r => r.Length));
        // drop trailing columns that have neither a header nor any value (Excel's empty right-hand columns)
        while (width > 0 && string.IsNullOrWhiteSpace(At(header, width - 1)) && rows.All(r => string.IsNullOrWhiteSpace(At(r, width - 1)))) width--;
        if (width == 0) throw new AceUserException("The file has no columns.");

        var keys = UniqueKeys(Enumerable.Range(0, width).Select(i => At(header, i)).ToList());
        var columns = new List<FileColumn>(width);
        for (var i = 0; i < width; i++)
        {
            var max = 0; var samples = new List<string>();
            foreach (var r in rows)
            {
                var v = At(r, i);
                if (v.Length > max) max = v.Length;
                if (samples.Count < SampleCount && !string.IsNullOrWhiteSpace(v)) samples.Add(v.Length > 60 ? v[..60] + "…" : v);
            }
            columns.Add(new FileColumn(i + 1, At(header, i).Trim(), keys[i], max, [.. samples]));
        }
        // every row as wide as the header, so a value is always found by position
        for (var r = 0; r < rows.Count; r++)
            if (rows[r].Length != width) { var a = new string[width]; for (var i = 0; i < width; i++) a[i] = At(rows[r], i); rows[r] = a; }
        return new ParsedFile(format, sep, columns, rows, rowNumbers);
    }

    private static string At(string[] row, int i) => i < row.Length ? row[i] ?? "" : "";

    /// <summary>The column key: the header without line breaks, anything other than letters and digits as _, no repeated
    /// or outer _, at most 100 characters (it becomes a column name). An empty header is Column_N. A key that appears twice
    /// is &lt;key&gt;_Column_N for the second and later ones, so the person can decide which to use.</summary>
    public static string KeyOf(string header, int position)
    {
        var s = NonWord().Replace(header.Replace("\r", " ").Replace("\n", " ").Trim(), "_");
        s = Underscores().Replace(s, "_").Trim('_');
        if (s.Length > 100) s = s[..100].TrimEnd('_');
        if (s.Length == 0) s = $"Column_{position}";
        else if (char.IsDigit(s[0])) s = "C_" + s;
        return s;
    }

    private static List<string> UniqueKeys(List<string> headers)
    {
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var keys = new List<string>(headers.Count);
        for (var i = 0; i < headers.Count; i++)
        {
            var k = KeyOf(headers[i], i + 1);
            if (!seen.Add(k)) { k = $"{k}_Column_{i + 1}"; seen.Add(k); }
            keys.Add(k);
        }
        return keys;
    }

    /// <summary>A store field name from a heading or key: its words joined, each capitalised (Business Type, Business_Type and
    /// BUSINESS_TYPE are all BusinessType), letters and digits only, starting with a letter (C before a digit), at most 100.</summary>
    public static string TitleOf(string? text)
    {
        var words = NonWord().Split(text ?? "").Where(w => w.Length > 0)
            .Select(w => w.Length > 1 && w.All(c => !char.IsLower(c)) ? char.ToUpperInvariant(w[0]) + w[1..].ToLowerInvariant()
                                                                     : char.ToUpperInvariant(w[0]) + w[1..]);
        var s = string.Concat(words);
        if (s.Length > 0 && char.IsDigit(s[0])) s = "C" + s;
        return s.Length > 100 ? s[..100] : s;
    }

    /// <summary>For suggesting a match when the key differs: lower case, letters and digits only.</summary>
    public static string Compact(string? s) => s is null ? "" : NonAlnum().Replace(s, "").ToLowerInvariant();

    // ------------------------------------------------------------------ text files
    private static string Decode(byte[] bytes, int fallbackCodePage, out string name)
    {
        if (bytes.Length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) { name = "UTF-8"; return Encoding.UTF8.GetString(bytes, 3, bytes.Length - 3); }
        if (bytes.Length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) { name = "UTF-16"; return Encoding.Unicode.GetString(bytes, 2, bytes.Length - 2); }
        try { var s = new UTF8Encoding(false, true).GetString(bytes); name = "UTF-8"; return s; }
        catch (DecoderFallbackException)
        {
            var enc = Encoding.GetEncoding(fallbackCodePage is 0 or 850 ? 1252 : fallbackCodePage);
            name = enc.WebName; return enc.GetString(bytes);
        }
    }

    private static string DetectSeparator(string text)
    {
        // the header record, outside quotes
        var counts = new Dictionary<char, int> { ['~'] = 0, [','] = 0, [';'] = 0, ['\t'] = 0, ['|'] = 0 };
        var quoted = false;
        foreach (var c in text)
        {
            if (c == '"') quoted = !quoted;
            else if (!quoted && (c == '\n' || c == '\r')) break;
            else if (!quoted && counts.ContainsKey(c)) counts[c]++;
        }
        var best = counts.OrderByDescending(kv => kv.Value).First();
        return best.Value == 0 ? "," : best.Key.ToString();
    }

    private static string SeparatorName(string sep) => sep switch { "\t" => "tab", "," => "comma", ";" => "semicolon", _ => sep };

    /// <summary>Delimited text with quotes ("" inside quotes is one "). A record ends at CR+LF when the file uses CR+LF
    /// (so a bare LF typed in a cell stays in its value, as BULK INSERT read these files), otherwise at LF.</summary>
    private static List<string[]> ParseDelimited(string text, char sep)
    {
        var crlf = text.Contains("\r\n");
        var records = new List<string[]>();
        var row = new List<string>();
        var cell = new StringBuilder();
        var quoted = false; var wasQuoted = false;
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (quoted)
            {
                if (c == '"')
                {
                    if (i + 1 < text.Length && text[i + 1] == '"') { cell.Append('"'); i++; }
                    else quoted = false;
                }
                else cell.Append(c);
                continue;
            }
            if (c == '"' && cell.Length == 0 && !wasQuoted) { quoted = true; wasQuoted = true; continue; }
            if (c == sep) { row.Add(Finish(cell, wasQuoted)); wasQuoted = false; continue; }
            var end = crlf ? (c == '\r' && i + 1 < text.Length && text[i + 1] == '\n') : c == '\n';
            if (end)
            {
                if (crlf) i++;
                row.Add(Finish(cell, wasQuoted)); wasQuoted = false;
                records.Add([.. row]); row.Clear();
                continue;
            }
            cell.Append(c);
        }
        if (cell.Length > 0 || row.Count > 0) { row.Add(Finish(cell, wasQuoted)); records.Add([.. row]); }
        return records;
    }

    private static string Finish(StringBuilder cell, bool wasQuoted)
    {
        var s = cell.ToString(); cell.Clear();
        return wasQuoted ? s : s.TrimEnd('\r');
    }

    // ------------------------------------------------------------------ Excel
    private static List<string[]> ReadExcel(string path)
    {
        using var stream = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        using var reader = ExcelReaderFactory.CreateReader(stream);
        var records = new List<string[]>();
        while (reader.Read())
        {
            var row = new string[reader.FieldCount];
            for (var i = 0; i < reader.FieldCount; i++) row[i] = CellText(reader.GetValue(i), reader.GetNumberFormatString(i));
            records.Add(row);
        }
        return records;
    }

    internal static string CellText(object? v, string? format) => v switch
    {
        null => "",
        DateTime d when d.TimeOfDay == TimeSpan.Zero => d.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture),
        DateTime d => d.ToString("dd/MM/yyyy HH:mm:ss", CultureInfo.InvariantCulture),
        double n => n.ToString("0.###############", CultureInfo.InvariantCulture),
        bool b => b ? "TRUE" : "FALSE",
        _ => Convert.ToString(v, CultureInfo.InvariantCulture) ?? ""
    };

    [GeneratedRegex(@"[^A-Za-z0-9]+")] private static partial Regex NonWord();
    [GeneratedRegex(@"_+")] private static partial Regex Underscores();
    [GeneratedRegex(@"[^A-Za-z0-9]")] private static partial Regex NonAlnum();
}
