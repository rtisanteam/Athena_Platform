using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Rtisan.Shared.Journeys;

// The chart designer (QwikWins stage 4): a summary is a grid of items (Playbooks_Summaries.Layout, JSON), drawn over a
// person's results (Personal) or everyone's (Cohort). Design note section 6.

/// <summary>A summary as stored (Portal_Form_Summaries, Portal_Journey_Summaries).</summary>
public sealed class SummaryRow
{
    public string PlaybooksID { get; set; } = "";
    public string SummaryKey { get; set; } = "";
    public string Name { get; set; } = "";
    public string Audience { get; set; } = "Personal";
    public int DisplayOrder { get; set; }
    public bool IsDefault { get; set; }
    public string? Layout { get; set; }
    public bool IsIncluded { get; set; } = true;

    public List<SummaryItem> Items() => SummaryItem.Parse(Layout);
}

/// <summary>One item on a summary's 12-column grid.</summary>
public sealed class SummaryItem
{
    /// <summary>Chart | Kpi | Table | Text | Results | Glance</summary>
    public string Kind { get; set; } = "Chart";
    /// <summary>Chart: Radar | RadarLine | Bar | Column | StackedBar | Donut</summary>
    public string? ChartType { get; set; }
    public string? Title { get; set; }
    public string? Subtitle { get; set; }
    /// <summary>Columns of 12 it spans (3 to 12).</summary>
    public int Width { get; set; } = 12;
    /// <summary>Only the dimensions of this set (none: all).</summary>
    public string? Set { get; set; }
    /// <summary>Design (as designed) | Weakest (first) | Strongest (first)</summary>
    public string? Sort { get; set; }
    /// <summary>Kpi: Overall | Band | People | Strongest | Weakest</summary>
    public string? Measure { get; set; }
    /// <summary>Kpi Band: which band to count.</summary>
    public string? Band { get; set; }
    /// <summary>Text: with placeholders {Person} {Workbook} {Date} {People} {Overall} {Strongest} {Weakest} {Count:band}</summary>
    public string? Text { get; set; }
    /// <summary>Only the first n (after sorting).</summary>
    public int? Top { get; set; }
    /// <summary>Leave the numbers off (Rab, 5 Dec 2026, Change Blockers): bands, names and wording only; a chart keeps its
    /// shape but drops its values and scale.</summary>
    public bool HideScores { get; set; }

    private static readonly JsonSerializerOptions Options = new() { PropertyNameCaseInsensitive = true };

    public static List<SummaryItem> Parse(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return [];
        try { return JsonSerializer.Deserialize<List<SummaryItem>>(json, Options) ?? []; }
        catch (JsonException) { return []; }
    }

    public SummaryItem Copy() => (SummaryItem)MemberwiseClone();

    public static readonly (string Kind, string Label, string Icon)[] Kinds =
    [
        ("Chart", "Chart", MudBlazor.Icons.Material.Outlined.BarChart),
        ("Kpi", "Tile", MudBlazor.Icons.Material.Outlined.Pin),
        ("Glance", "At a glance", MudBlazor.Icons.Material.Outlined.Visibility),
        ("Results", "Result cards", MudBlazor.Icons.Material.Outlined.ViewAgenda),
        ("Table", "Table", MudBlazor.Icons.Material.Outlined.TableChart),
        ("Text", "Text", MudBlazor.Icons.Material.Outlined.Notes)
    ];

    public static readonly (string Type, string Label)[] ChartTypes =
    [
        ("Radar", "Radar (filled)"), ("RadarLine", "Radar (line)"), ("Bar", "Bars"), ("Column", "Columns"),
        ("StackedBar", "Bands, stacked"), ("Donut", "Bands, donut")
    ];

    public string Describe() => Kind switch
    {
        "Chart" => ChartTypes.FirstOrDefault(c => c.Type == ChartType).Label ?? "Chart",
        "Kpi" => $"Tile: {Measure ?? "Overall"}{(Measure == "Band" ? $" {Band}" : "")}",
        _ => Kinds.FirstOrDefault(k => k.Kind == Kind).Label ?? Kind
    };

    /// <summary>The standard layouts, for a new summary (and while none is designed).</summary>
    public static List<SummaryItem> Standard(string audience) => audience == "Cohort"
        ?
        [
            new() { Kind = "Kpi", Measure = "People", Width = 3 },
            new() { Kind = "Kpi", Measure = "Overall", Width = 3 },
            new() { Kind = "Kpi", Measure = "Strongest", Width = 3 },
            new() { Kind = "Kpi", Measure = "Weakest", Width = 3 },
            new() { Kind = "Chart", ChartType = "Radar", Title = "Average scores", Width = 6 },
            new() { Kind = "Chart", ChartType = "StackedBar", Title = "How people spread across the bands", Width = 6 },
            new() { Kind = "Table", Title = "Each one", Width = 12 }
        ]
        :
        [
            new() { Kind = "Chart", ChartType = "Radar", Title = "Your results", Width = 7 },
            new() { Kind = "Glance", Title = "At a glance", Width = 5 },
            new() { Kind = "Results", Title = "One by one", Subtitle = "What your answers say, and what to try. Weakest first.", Sort = "Weakest", Width = 12 }
        ];
}

/// <summary>A dimension's figures for a summary: a person's (Score, Band, texts) or everyone's (Score = the average,
/// Low and High, and how many people are in each band).</summary>
public sealed class SummaryDim
{
    public string Key { get; set; } = "";
    public string Name { get; set; } = "";
    public string Short { get; set; } = "";
    public string? Set { get; set; }
    public int Order { get; set; }
    public decimal? Max { get; set; }
    public decimal? Score { get; set; }
    public decimal? Low { get; set; }
    public decimal? High { get; set; }
    public string? Band { get; set; }
    public List<(string Band, int People, decimal Avg)> Bands { get; set; } = [];
    public int People { get; set; }
    public string? Tendency { get; set; }
    public string? Feedback { get; set; }
    public string? Advice { get; set; }
    public string? About { get; set; }
    public string? Helpful { get; set; }

    public double Pct => Score is not { } s ? 0 : Max is { } m && m > 0 ? (double)(s / m * 100) : (double)s;
}

/// <summary>What a summary is drawn over.</summary>
public sealed class SummaryData
{
    public bool Cohort { get; set; }
    public string? Workbook { get; set; }
    public string? Person { get; set; }
    public DateTime? Date { get; set; }
    public int People { get; set; }
    public bool Sample { get; set; }
    public List<SummaryDim> Dims { get; set; } = [];

    /// <summary>The bands from low to high (by the scores in them).</summary>
    public List<string> BandOrder()
    {
        if (Cohort)
            return Dims.SelectMany(d => d.Bands).Where(b => b.Band != "").GroupBy(b => b.Band)
                       .OrderBy(g => g.Average(x => (double)x.Avg)).Select(g => g.Key).ToList();
        return Dims.Where(d => d.Band is not null).GroupBy(d => d.Band!).OrderBy(g => g.Average(d => d.Pct)).Select(g => g.Key).ToList();
    }

    /// <summary>A band's colour: the usual three-step words by name, otherwise by its place from low to high.</summary>
    public string BandColour(string? band)
    {
        var named = JourneyText.BandColor(band);
        if (named != MudBlazor.Color.Default) return CssColour(named);
        var order = BandOrder();
        var at = band is null ? -1 : order.IndexOf(band);
        if (at < 0 || order.Count == 0) return "var(--mud-palette-primary)";
        var palette = new[] { "var(--mud-palette-warning)", "var(--mud-palette-info)", "var(--mud-palette-success)", "var(--mud-palette-primary)", "var(--mud-palette-secondary)" };
        return order.Count <= 3 ? palette[Math.Min(2, at * 2 / Math.Max(1, order.Count - 1))] : palette[at % palette.Length];
    }

    private static string CssColour(MudBlazor.Color c) => c switch
    {
        MudBlazor.Color.Warning => "var(--mud-palette-warning)",
        MudBlazor.Color.Info => "var(--mud-palette-info)",
        MudBlazor.Color.Success => "var(--mud-palette-success)",
        _ => "var(--mud-palette-primary)"
    };

    /// <summary>The dimensions an item shows: its set, its order, its top n.</summary>
    public List<SummaryDim> For(SummaryItem item)
    {
        IEnumerable<SummaryDim> list = Dims.Where(d => string.IsNullOrEmpty(item.Set) || d.Set == item.Set);
        list = item.Sort switch
        {
            "Weakest" => list.OrderBy(d => d.Pct).ThenBy(d => d.Order),
            "Strongest" => list.OrderByDescending(d => d.Pct).ThenBy(d => d.Order),
            _ => list.OrderBy(d => d.Order)
        };
        return (item.Top is > 0 ? list.Take(item.Top.Value) : list).ToList();
    }

    public decimal? Overall(SummaryItem? item = null)
    {
        var list = item is null ? Dims : For(item);
        return list.Count(d => d.Score is not null) == 0 ? null : Math.Round(list.Where(d => d.Score is not null).Average(d => d.Score!.Value), 1);
    }

    /// <summary>From a person's results (Portal_Session_Results).</summary>
    public static SummaryData FromSession(SessionRow s, IEnumerable<SessionResult> results) => new()
    {
        Workbook = s.Workbook, Person = s.Person, Date = s.SubmittedDate, People = 1, Sample = s.IsSample,
        Dims = results.Select(r => new SummaryDim
        {
            Key = r.DimensionKey, Name = r.Name, Short = r.ShortName, Set = r.DimensionSet, Order = r.DisplayOrder, Max = r.MaxScore, Score = r.Score,
            Band = r.Band, Tendency = r.Tendency, Feedback = r.Feedback, Advice = r.Advice, About = r.DimensionSummary, Helpful = r.DimensionGuidance, People = 1
        }).ToList()
    };

    /// <summary>From everyone's results (Portal_Cohort_Results: one row per dimension and band).</summary>
    public static SummaryData FromCohort(string? workbook, IEnumerable<CohortRow> rows)
    {
        var dims = rows.GroupBy(r => r.DimensionKey).Select(g =>
        {
            var f = g.First();
            return new SummaryDim
            {
                Key = f.DimensionKey, Name = f.Name, Short = f.ShortName ?? f.Name, Set = f.DimensionSet, Order = f.DisplayOrder, Max = f.MaxScore,
                Score = f.AvgScore, Low = f.LowScore, High = f.HighScore, People = f.People,
                Bands = g.Select(r => (r.Band ?? "", r.BandPeople, r.BandAvg ?? 0)).OrderBy(b => b.Item3).ToList()
            };
        }).ToList();
        return new SummaryData { Cohort = true, Workbook = workbook, People = dims.Count == 0 ? 0 : dims.Max(d => d.People), Dims = dims };
    }
}

/// <summary>A row of Portal_Cohort_Results.</summary>
public sealed class CohortRow
{
    public string PlaybooksID { get; set; } = "";
    public string DimensionKey { get; set; } = "";
    public string Name { get; set; } = "";
    public string? ShortName { get; set; }
    public string? DimensionSet { get; set; }
    public int DisplayOrder { get; set; }
    public decimal? MaxScore { get; set; }
    public string? Band { get; set; }
    public int BandPeople { get; set; }
    public decimal? BandAvg { get; set; }
    public int People { get; set; }
    public decimal? AvgScore { get; set; }
    public decimal? LowScore { get; set; }
    public decimal? HighScore { get; set; }
}

/// <summary>Band rules as Session_Manage reads them: "Emerging: <= 2 | Building: <= 4 | Thriving: otherwise".</summary>
public static partial class BandRules
{
    public static string? Evaluate(string? rules, decimal score)
    {
        if (string.IsNullOrWhiteSpace(rules)) return null;
        foreach (var part in rules.Split('|'))
        {
            var colon = part.IndexOf(':');
            if (colon < 0) continue;
            var label = part[..colon].Trim();
            var cond = part[(colon + 1)..].Trim();
            if (cond.Equals("otherwise", StringComparison.OrdinalIgnoreCase)) return label;
            var m = Condition().Match(cond);
            if (!m.Success || !decimal.TryParse(m.Groups[2].Value, NumberStyles.Number, CultureInfo.InvariantCulture, out var lim)) continue;
            var ok = m.Groups[1].Value switch { "<=" => score <= lim, ">=" => score >= lim, "<" => score < lim, ">" => score > lim, _ => score == lim };
            if (ok) return label;
        }
        return null;
    }

    [GeneratedRegex(@"^(<=|>=|<|>|=)?\s*(-?[0-9.]+)$")]
    private static partial Regex Condition();
}
