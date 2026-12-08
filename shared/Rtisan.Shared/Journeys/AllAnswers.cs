using System.Globalization;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.Journeys;

/// <summary>One answer given in a session, in words (Portal_Session_Answers).</summary>
public sealed class SessionAnswer
{
    public string Workbook_SessionsID { get; set; } = "";
    public string PlaybooksID { get; set; } = "";
    public string Playbooks_QuestionsID { get; set; } = "";
    public string QuestionKey { get; set; } = "";
    public string? QuestionNumber { get; set; }
    public string? Title { get; set; }
    public string? Question { get; set; }
    public string QuestionType { get; set; } = "Choice";
    public int QuestionOrder { get; set; }
    public string? SectionName { get; set; }
    public int? ResponseRank { get; set; }
    public string? Answer { get; set; }
    public int? AnswerOrder { get; set; }
    public decimal? Score { get; set; }
    public string? ValueText { get; set; }
    public decimal? ValueNumber { get; set; }
    public DateTime? ValueDate { get; set; }
}

/// <summary>A submitted session's result in one dimension, with its session (Portal_Session_Results).</summary>
public sealed class SessionResultRow
{
    public string Workbook_SessionsID { get; set; } = "";
    public string DimensionKey { get; set; } = "";
    public string Name { get; set; } = "";
    public int DisplayOrder { get; set; }
    public decimal? Score { get; set; }
    public decimal? MaxScore { get; set; }
    public string? Band { get; set; }
}

/// <summary>Everyone's answers to a course or form as a table: one row per session (each attempt), one column per
/// question, each cell the answer in words (Rab, 6 Dec 2026: "build the all answers and excel download"). Rankings show
/// in order, first choice first; several ticked answers are joined; typed values as given.</summary>
public sealed class AllAnswers
{
    public sealed record Column(string QuestionID, string Heading, string Question);

    public List<Column> Columns { get; }
    private readonly Dictionary<(string Session, string Question), List<SessionAnswer>> cells;

    public AllAnswers(IEnumerable<SessionAnswer> answers)
    {
        var list = answers.Where(a => a.QuestionType is not ("Info" or "Content")).ToList();
        Columns = list.GroupBy(a => a.Playbooks_QuestionsID)
                      .Select(g => g.First())
                      .OrderBy(a => a.QuestionOrder).ThenBy(a => a.QuestionKey)
                      .Select(a => new Column(a.Playbooks_QuestionsID,
                                              string.Join(" ", new[] { a.QuestionNumber, a.Title ?? a.Question }.Where(s => !string.IsNullOrWhiteSpace(s))),
                                              a.Question ?? a.Title ?? ""))
                      .ToList();
        cells = list.GroupBy(a => (a.Workbook_SessionsID, a.Playbooks_QuestionsID)).ToDictionary(g => g.Key, g => g.ToList());
    }

    /// <summary>The answer a session gave to a question, in words ("" when none).</summary>
    public string Cell(string sessionID, string questionID)
    {
        if (!cells.TryGetValue((sessionID, questionID), out var given) || given.Count == 0) return "";
        var first = given[0];
        return first.QuestionType switch
        {
            "Ranking" => string.Join("\n", given.OrderBy(a => a.ResponseRank ?? int.MaxValue).Select(a => $"{a.ResponseRank}. {a.Answer}")),
            "MultiChoice" => string.Join("; ", given.OrderBy(a => a.AnswerOrder).Select(a => a.Answer)),
            "Text" or "LongText" or "Email" => first.ValueText ?? "",
            "Number" or "Rating" => first.ValueNumber?.ToString("0.####", CultureInfo.CurrentCulture) ?? "",
            "Date" => first.ValueDate?.ToString("d MMM yyyy") ?? "",
            _ => first.Answer ?? first.ValueText ?? ""
        };
    }

    /// <summary>The Excel workbook: Answers (a row per session), Results (each session's score and band per dimension)
    /// and Questions (each column's full wording).</summary>
    public byte[] ToExcel(IEnumerable<SessionRow> sessions, IEnumerable<SessionResultRow> results)
    {
        var people = sessions.ToList();
        var answers = new List<object?[]> { new object?[] { "Person", "Email", "Attempt", "Status", "Started", "Submitted" }.Concat(Columns.Select(c => (object?)c.Heading)).ToArray() };
        foreach (var s in people)
            answers.Add(new object?[] { s.Person, s.Email, s.Attempt, s.Done ? "Submitted" : "In progress", s.StartedDate, s.SubmittedDate }
                        .Concat(Columns.Select(c => (object?)Cell(s.Workbook_SessionsID, c.QuestionID))).ToArray());

        var byId = people.ToDictionary(s => s.Workbook_SessionsID);
        var res = new List<object?[]> { new object?[] { "Person", "Attempt", "Submitted", "Area", "Score", "Out of", "Band" } };
        foreach (var r in results.Where(r => byId.ContainsKey(r.Workbook_SessionsID))
                                 .OrderBy(r => byId[r.Workbook_SessionsID].Person).ThenBy(r => byId[r.Workbook_SessionsID].Attempt).ThenBy(r => r.DisplayOrder))
        {
            var s = byId[r.Workbook_SessionsID];
            res.Add([s.Person, s.Attempt, s.SubmittedDate, r.Name, r.Score, r.MaxScore, r.Band]);
        }

        var qs = new List<object?[]> { new object?[] { "Column", "Question" } };
        qs.AddRange(Columns.Select(c => new object?[] { c.Heading, c.Question }));

        var x = new XlsxWriter().Sheet("Answers", answers);
        if (res.Count > 1) x.Sheet("Results", res);
        return x.Sheet("Questions", qs).ToBytes();
    }
}
