using System.Text.Json;
using System.Text.RegularExpressions;
using ExcelDataReader;
using Rtisan.Shared.DataImport;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.Playbooks;

/// <summary>Reads the Excel playbook template (wwwroot/templates/playbook-template.xlsx, built by
/// docs/templates/build-playbook-template.ps1) into the JSON Playbook_Import (sql/cfgc/code/58) checks and imports.
/// Sheets and headings are matched loosely (case, spaces and the * of a required heading do not matter), so a sheet
/// renamed "questions" or a heading "Question Key" still reads; a heading it does not know is ignored. Every value is
/// sent as the text the cell shows, with its row on the sheet, so the procedure can say where a problem is.</summary>
public static partial class PlaybookTemplate
{
    /// <summary>A sheet: its name in the workbook, its name in the JSON, and its headings (compacted) to fields.</summary>
    private sealed record Sheet(string Name, string Json, Dictionary<string, string> Fields);

    private static Dictionary<string, string> Map(params (string Header, string Field)[] cols) =>
        cols.ToDictionary(c => Compact(c.Header), c => c.Field);

    private static readonly Sheet[] Tables =
    [
        new("Questions", "Questions", Map(("Question key", "QuestionKey"), ("Section", "SectionName"), ("Order", "DisplayOrder"), ("Number", "QuestionNumber"),
            ("Title", "Title"), ("Question", "QuestionFormal"), ("Plain wording", "Question"), ("Guidance", "Guidance"), ("Requirement basis", "RequirementBasis"),
            ("Requirement", "RequirementText"), ("Why it matters", "WhyItMatters"), ("Weighting", "Weighting"), ("Impact", "Impact"), ("Risk statement", "RiskStatement"),
            ("Comment required", "CommentRequired"), ("Responsible", "ResponsibleGroup"), ("Accountable", "AccountableGroup"), ("Consulted", "ConsultedGroup"),
            ("Informed", "InformedGroup"), ("Question type", "QuestionType"), ("Dimension key", "DimensionKey"), ("Required", "IsRequired"), ("Page break", "PageBreak"),
            ("Show when", "ShowWhen"), ("Max attempts", "MaxAttempts"))),
        new("Answers", "Answers", Map(("Question key", "QuestionKey"), ("Answer key", "AnswerKey"), ("Order", "AnswerOrder"), ("Answer", "AnswerFormal"),
            ("Plain wording", "Answer"), ("Description", "Description"), ("Score", "Score"), ("Risk level", "RiskLevel"), ("Requires comment", "RequiresComment"),
            ("Band", "Band"), ("Feedback", "Feedback"), ("Advice", "Advice"), ("Next step key", "NextStepKey"), ("Select when", "SelectWhen"))),
        new("Items", "Items", Map(("Question key", "QuestionKey"), ("Answer key", "AnswerKey"), ("Item key", "DataKey"), ("Order", "DataOrder"), ("Prompt", "Prompt"),
            ("Name", "Name"), ("Type", "ResponseType"), ("Required", "IsRequired"), ("Help text", "HelpText"), ("Link URL", "LinkUrl"), ("Options", "Options"),
            ("Data set kind", "DataSetKind"))),
        new("Dimensions", "Dimensions", Map(("Dimension key", "DimensionKey"), ("Set", "DimensionSet"), ("Name", "Name"), ("Short name", "ShortName"),
            ("Order", "DisplayOrder"), ("Description", "Description"), ("Guidance", "Guidance"), ("Score formula", "ScoreFormula"), ("Max score", "MaxScore"),
            ("Bands", "Bands"), ("Colour", "Colour"))),
        new("Rules", "Rules", Map(("Question key", "QuestionKey"), ("Answer key", "AnswerKey"), ("Item key", "DataKey"), ("Rule key", "RuleKey"), ("Order", "RuleOrder"),
            ("Kind", "RuleKind"), ("Name", "Name"), ("Description", "Description"), ("Requirement", "Requirement"), ("Allow empty", "AllowEmpty"),
            ("Result type", "ResultType"), ("Max length", "MaxLength"), ("Expression", "Expression"), ("Key fields", "KeyFields"), ("Action", "Action"),
            ("Score", "Score"), ("Risk level", "RiskLevel"), ("Risk value", "RiskValue"), ("Message", "Message"), ("Mandatory", "IsMandatory"),
            ("Personal data", "IsPersonalData"))),
        new("Rule lines", "RuleLines", Map(("Rule key", "RuleKey"), ("Order", "LineOrder"), ("Field", "FieldRef"), ("Operator", "Operator"), ("Value 1", "Value1"),
            ("Value 2", "Value2"), ("Compare with", "ValueRef"), ("Result label", "ResultLabel"), ("Score", "Score"), ("Risk level", "RiskLevel"), ("Risk value", "RiskValue"))),
    ];

    private static readonly Dictionary<string, string> PlaybookFields = Map(("Name", "Name"), ("Summary", "Summary"), ("Description", "Description"),
        ("Standard name", "StandardName"), ("Standard version", "StandardVersion"), ("Kind", "Kind"), ("Run mode", "RunMode"));

    /// <summary>The template's sheets as JSON for Playbook_Import. Throws <see cref="AceUserException"/> when it is not the template.</summary>
    public static string ToJson(Stream xlsx)
    {
        var sheets = ReadSheets(xlsx);
        var root = new Dictionary<string, object>();

        // Playbook: field names down column A, values in column B
        var pb = new Dictionary<string, string>();
        if (Find(sheets, "Playbook") is { } p)
            foreach (var row in p.Skip(1))
                if (row.Length > 1 && PlaybookFields.TryGetValue(Compact(row[0]), out var f) && !string.IsNullOrWhiteSpace(row[1])) pb[f] = row[1].Trim();
        root["Playbook"] = pb;

        var found = 0;
        foreach (var t in Tables)
        {
            var list = new List<Dictionary<string, object>>();
            if (Find(sheets, t.Name) is { Count: > 0 } rows)
            {
                found++;
                var head = rows[0];
                var at = new Dictionary<int, string>();
                for (var i = 0; i < head.Length; i++)
                    if (t.Fields.TryGetValue(Compact(head[i]), out var f) && !at.ContainsValue(f)) at[i] = f;
                for (var r = 1; r < rows.Count; r++)
                {
                    var row = rows[r];
                    if (row.All(string.IsNullOrWhiteSpace)) continue;
                    var o = new Dictionary<string, object> { ["Row"] = r + 1 };
                    foreach (var (i, f) in at)
                        if (i < row.Length && !string.IsNullOrWhiteSpace(row[i])) o[f] = row[i].Trim();
                    if (o.Count > 1) list.Add(o);
                }
            }
            root[t.Json] = list;
        }
        if (found == 0 && pb.Count == 0)
            throw new AceUserException("This is not the playbook template: it has no Playbook, Questions or Answers sheet. Download the template from this page and fill it in.");
        return JsonSerializer.Serialize(root);
    }

    /// <summary>Every sheet, by name: its rows (row 1 first) as the text each cell shows.</summary>
    private static Dictionary<string, List<string[]>> ReadSheets(Stream xlsx)
    {
        var result = new Dictionary<string, List<string[]>>(StringComparer.OrdinalIgnoreCase);
        try
        {
            using var reader = ExcelReaderFactory.CreateReader(xlsx);
            do
            {
                var rows = new List<string[]>();
                while (reader.Read())
                {
                    var row = new string[reader.FieldCount];
                    for (var i = 0; i < reader.FieldCount; i++) row[i] = DataFileReader.CellText(reader.GetValue(i), reader.GetNumberFormatString(i));
                    rows.Add(row);
                }
                result[Compact(reader.Name)] = rows;
            } while (reader.NextResult());
        }
        catch (Exception e) when (e is not AceUserException)
        {
            throw new AceUserException("The file could not be read as an Excel workbook (.xlsx). Save it from Excel and try again.");
        }
        return result;
    }

    private static List<string[]>? Find(Dictionary<string, List<string[]>> sheets, string name) =>
        sheets.TryGetValue(Compact(name), out var rows) ? rows : null;

    /// <summary>A heading or sheet name to match on: letters and digits only, lower case ("Question key *" = "questionkey").</summary>
    private static string Compact(string? s) => s is null ? "" : NonAlnum().Replace(s, "").ToLowerInvariant();

    [GeneratedRegex("[^A-Za-z0-9]")]
    private static partial Regex NonAlnum();
}

/// <summary>One line of Playbook_Import CHECK: a problem (Error, Warning) or what it would make (Info).</summary>
public sealed class PbImportLine
{
    public string? Sheet { get; set; }
    public int? RowNo { get; set; }
    public string? Problem { get; set; }
    public string? Severity { get; set; }
}
