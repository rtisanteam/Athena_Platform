namespace Rtisan.Shared.Journeys;

// QwikWins journeys (docs/qwikwins-journeys-design.md, stage 2): what the Courses and apps pages read.
// Rows of the Portal_Journeys, Portal_Sessions, Portal_Session_* views.

/// <summary>A course or form the person can take (Portal_Journeys), with their own latest session.</summary>
public sealed class JourneyRow
{
    public string PlaybooksID { get; set; } = "";
    public string Name { get; set; } = "";
    /// <summary>The organisation that offers it (it may be one above the person's).</summary>
    public string? OfferedBy { get; set; }
    public bool IsOwn { get; set; }
    /// <summary>The Library playbook it was made from (the forms builder).</summary>
    public string? DesignID { get; set; }
    public decimal? Price { get; set; }
    public string? Currency { get; set; }
    /// <summary>How many summaries the person has had from it.</summary>
    public int MyResults { get; set; }
    public string? Description { get; set; }
    public string? Summary { get; set; }
    public string PlaybookKind { get; set; } = "Form";
    public string? Version { get; set; }
    public int Questions { get; set; }
    public int MySessions { get; set; }
    public string? Workbook_SessionsID { get; set; }
    public string? SessionStatus { get; set; }
    public int? Attempt { get; set; }
    public DateTime? StartedDate { get; set; }
    public DateTime? SubmittedDate { get; set; }
    public int Answered { get; set; }
    /// <summary>Administrators: how many people have submitted it.</summary>
    public int? Taken { get; set; }

    /// <summary>How it is offered (Public_Workbooks, 5 Dec 2026): Available | ComingSoon | Closed.</summary>
    public string Availability { get; set; } = "Available";
    public bool IsPublic { get; set; }
    public bool IsFree { get; set; } = true;
    public decimal? PublicPrice { get; set; }
    public string? CardSummary { get; set; }
    public int PublicOrder { get; set; }

    /// <summary>Offered by an organisation below the person's (an administrator sees it, with its responses, but does not take it).</summary>
    public bool ForBelow { get; set; }

    public bool CanStart => Availability == "Available";
    /// <summary>The price as offered: Free, a price, or Cost TBC (a workbook not offered publicly: its playbook price).</summary>
    public string PriceText => !IsPublic ? JourneyText.Price(Price, Currency)
                             : IsFree ? "Free" : PublicPrice is { } p ? JourneyText.Price(p, Currency) : "Cost TBC";

    public bool InProgress => SessionStatus == "Started";
    public bool Done => SessionStatus is "Submitted" or "Complete";
}

/// <summary>A session: one person's run through a course or form (Portal_Sessions).</summary>
public sealed class SessionRow
{
    public string Workbook_SessionsID { get; set; } = "";
    public string PlaybooksID { get; set; } = "";
    public string Workbook { get; set; } = "";
    public string PlaybookKind { get; set; } = "Form";
    public string? Person { get; set; }
    public string? GuestEmail { get; set; }
    public int Attempt { get; set; }
    public string SessionStatus { get; set; } = "";
    public DateTime StartedDate { get; set; }
    public DateTime? SubmittedDate { get; set; }
    public bool IsSample { get; set; }
    public bool IsMine { get; set; }
    public int Answered { get; set; }
    /// <summary>The person's email (theirs, or the guest's).</summary>
    public string? Email { get; set; }

    public bool Done => SessionStatus is "Submitted" or "Complete";
}

/// <summary>A step of the form, as the person sees it (Portal_Session_Questions).</summary>
public sealed class SessionQuestion
{
    public string Playbooks_QuestionsID { get; set; } = "";
    public string QuestionKey { get; set; } = "";
    public string? SectionName { get; set; }
    public int DisplayOrder { get; set; }
    public string? QuestionNumber { get; set; }
    public string? Title { get; set; }
    public string QuestionFormal { get; set; } = "";
    public string? Question { get; set; }
    public string? Guidance { get; set; }
    public string QuestionType { get; set; } = "Choice";
    public bool IsRequired { get; set; }
    public bool PageBreak { get; set; }

    /// <summary>Shown, not answered (an introduction, a heading, content).</summary>
    public bool IsInfo => QuestionType is "Info" or "Content";
}

/// <summary>An option of a question (Portal_Session_Options): no score.</summary>
public sealed class SessionOption
{
    public string Playbooks_AnswersID { get; set; } = "";
    public string Playbooks_QuestionsID { get; set; } = "";
    public int AnswerOrder { get; set; }
    public string AnswerFormal { get; set; } = "";
    public string? Answer { get; set; }
}

/// <summary>An answer given (Portal_Session_Responses).</summary>
public sealed class SessionResponse
{
    public string Playbooks_QuestionsID { get; set; } = "";
    public string? Playbooks_AnswersID { get; set; }
    public int? ResponseRank { get; set; }
    public string? ValueText { get; set; }
    public decimal? ValueNumber { get; set; }
    public DateTime? ValueDate { get; set; }
}

/// <summary>A dimension's result in a submitted session (Portal_Session_Results).</summary>
public sealed class SessionResult
{
    public string DimensionKey { get; set; } = "";
    public string Name { get; set; } = "";
    public string ShortName { get; set; } = "";
    public string? DimensionSet { get; set; }
    public int DisplayOrder { get; set; }
    public decimal? MaxScore { get; set; }
    public string? Colour { get; set; }
    public string? DimensionSummary { get; set; }
    public string? DimensionGuidance { get; set; }
    public decimal? Score { get; set; }
    public string? Band { get; set; }
    public int? Questions { get; set; }
    public string? Tendency { get; set; }
    public string? Feedback { get; set; }
    public string? Advice { get; set; }
}

/// <summary>What the person has given for one question (the runner and the builder's preview), and whether it changed
/// since it was saved.</summary>
public sealed class AnswerState
{
    public string? Choice { get; set; }
    public HashSet<string> Ticks { get; set; } = [];
    public List<SessionOption> Order { get; set; } = [];
    public bool Touched { get; set; }
    public string? Text { get; set; }
    public decimal? Number { get; set; }
    public DateTime? Date { get; set; }
    public bool Dirty { get; set; }

    public bool IsAnswered(SessionQuestion q) => q.QuestionType switch
    {
        "Choice" or "Likert" => Choice is not null,
        "MultiChoice" => Ticks.Count > 0,
        "Ranking" => Touched,
        "Number" or "Rating" => Number is not null,
        "Date" => Date is not null,
        _ => !string.IsNullOrWhiteSpace(Text)
    };

    /// <summary>The questions in pages: a question with PageBreak starts a new one.</summary>
    public static List<List<SessionQuestion>> Pages(IEnumerable<SessionQuestion> questions)
    {
        List<List<SessionQuestion>> pages = [];
        foreach (var q in questions)
        {
            if (pages.Count == 0 || q.PageBreak && pages[^1].Count > 0) pages.Add([]);
            pages[^1].Add(q);
        }
        return pages;
    }
}

public static class JourneyText
{
    /// <summary>A band's colour: the usual three-step words first (low, middle, high), anything else neutral.</summary>
    public static MudBlazor.Color BandColor(string? band) => band?.Trim().ToLowerInvariant() switch
    {
        "emerging" or "low" or "red" or "outside" => MudBlazor.Color.Warning,
        "building" or "medium" or "amber" or "close" => MudBlazor.Color.Info,
        "thriving" or "high" or "green" or "meets" => MudBlazor.Color.Success,
        _ => MudBlazor.Color.Default
    };

    /// <summary>What a kind is called on screen: a Form is an app (Rab, 3 Dec 2026: "courses and forms become courses and apps").</summary>
    public static string Kind(string? kind) => kind switch { "Course" => "Course", "Check" => "Knowledge check", _ => "App" };

    /// <summary>A member of a community (QwikWins: a User of a Community organisation, not an administrator): they get the
    /// shop (Dashboard, Courses and apps, My results) instead of the Library, Workbooks and Store (Rab, 3 Dec 2026). The
    /// ACTIVE role decides, so an administrator viewing as a member (a persona, which keeps their Full access) sees what
    /// the member sees.</summary>
    public static bool IsMember(string? orgType, string? role, string? accessLevel) =>
        orgType == "Community" && role is not ("OrgAdmin" or "PortalAdmin");

    /// <summary>Roughly how long it takes: half a minute a question, at least five minutes.</summary>
    public static string Duration(int questions) => $"about {Math.Max(5, (int)Math.Ceiling(questions * 0.5 / 5) * 5)} minutes";

    public static string Price(decimal? price, string? currency) =>
        price is null or 0 ? "Free" : $"{(currency is null or "GBP" ? "£" : currency + " ")}{price:0.00}";
}
