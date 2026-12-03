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

    public static string Kind(string? kind) => kind switch { "Course" => "Course", "Check" => "Knowledge check", _ => "Form" };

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
