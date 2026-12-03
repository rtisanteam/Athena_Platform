namespace Rtisan.Shared.Journeys;

// The forms builder (QwikWins stage 3): rows of Portal_Form_Questions / _Options / _Dimensions, and what Form_Design saves.
// Property names match the JSON Form_Design reads (@inValues).

public sealed class FormQuestion
{
    public string Playbooks_QuestionsID { get; set; } = "";
    public string PlaybooksID { get; set; } = "";
    public string QuestionKey { get; set; } = "";
    public string? SectionName { get; set; }
    public int DisplayOrder { get; set; }
    public string? QuestionNumber { get; set; }
    public string? Title { get; set; }
    public string QuestionFormal { get; set; } = "";
    public string? Question { get; set; }
    public string? Guidance { get; set; }
    public string QuestionType { get; set; } = "Choice";
    public string? DimensionKey { get; set; }
    public bool IsRequired { get; set; }
    public bool PageBreak { get; set; }
    public string? ShowWhen { get; set; }
    public int? MaxAttempts { get; set; }
    public bool IsIncluded { get; set; } = true;
    public int Options { get; set; }

    public bool IsInfo => QuestionType is "Info" or "Content";
    public bool HasOptions => QuestionType is "Choice" or "MultiChoice" or "Ranking" or "Likert";

    /// <summary>What Form_Design QUESTIONSAVE takes.</summary>
    public object Values() => new
    {
        SectionName, QuestionNumber, Title, QuestionFormal, Question, Guidance, QuestionType, DimensionKey, IsRequired, PageBreak, ShowWhen, MaxAttempts
    };

    public FormQuestion Copy() => (FormQuestion)MemberwiseClone();

    /// <summary>As the person taking it sees it (the preview).</summary>
    public SessionQuestion AsSession() => new()
    {
        Playbooks_QuestionsID = Playbooks_QuestionsID, QuestionKey = QuestionKey, SectionName = SectionName, DisplayOrder = DisplayOrder,
        QuestionNumber = QuestionNumber, Title = Title, QuestionFormal = QuestionFormal, Question = Question, Guidance = Guidance,
        QuestionType = QuestionType, IsRequired = IsRequired, PageBreak = PageBreak
    };
}

public sealed class FormOption
{
    public string Playbooks_AnswersID { get; set; } = "";
    public string Playbooks_QuestionsID { get; set; } = "";
    public string AnswerKey { get; set; } = "";
    public int AnswerOrder { get; set; }
    public string AnswerFormal { get; set; } = "";
    public string? Answer { get; set; }
    /// <summary>The tendency (e.g. "Emerging: ...").</summary>
    public string? Description { get; set; }
    public decimal? Score { get; set; }
    public string? Band { get; set; }
    /// <summary>What it says about the person (the pattern).</summary>
    public string? Feedback { get; set; }
    /// <summary>What to do about it (the strategy).</summary>
    public string? Advice { get; set; }
    public string? NextStepKey { get; set; }
    public bool IsIncluded { get; set; } = true;

    public object Values() => new { AnswerFormal, Answer, Score, Band, Description, Feedback, Advice, NextStepKey };
    public FormOption Copy() => (FormOption)MemberwiseClone();
    public SessionOption AsSession() => new()
    {
        Playbooks_AnswersID = Playbooks_AnswersID, Playbooks_QuestionsID = Playbooks_QuestionsID, AnswerOrder = AnswerOrder, AnswerFormal = AnswerFormal, Answer = Answer
    };
}

public sealed class FormDimension
{
    public string PlaybooksID { get; set; } = "";
    public string DimensionKey { get; set; } = "";
    public string? DimensionSet { get; set; }
    public string Name { get; set; } = "";
    public string? ShortName { get; set; }
    public int DisplayOrder { get; set; }
    public string? Description { get; set; }
    public string? Guidance { get; set; }
    public string? ScoreFormula { get; set; }
    public decimal? MaxScore { get; set; }
    public string? Bands { get; set; }
    public string? Colour { get; set; }
    public bool IsIncluded { get; set; } = true;
    public int Questions { get; set; }

    public object Values() => new { Name, ShortName, DimensionSet, Description, Guidance, ScoreFormula, MaxScore, Bands, Colour };
    public FormDimension Copy() => (FormDimension)MemberwiseClone();
}

public sealed class FormulaCheck
{
    public string? Problem { get; set; }
    public string? Refs { get; set; }
    public string? Formula { get; set; }
}

public sealed class FormWorkbook
{
    public string PlaybooksID { get; set; } = "";
    public string Workbook { get; set; } = "";
    public DateTime Created { get; set; }
    public int Sessions { get; set; }
    public int Submitted { get; set; }
    public int InProgress { get; set; }
    public DateTime? LastUpdated { get; set; }
}

/// <summary>The question types the builder offers, in the palette's order.</summary>
public static class FormTypes
{
    public sealed record TypeInfo(string Type, string Label, string Icon, string Hint);

    public static readonly TypeInfo[] All =
    [
        new("Choice", "Single choice", MudBlazor.Icons.Material.Outlined.RadioButtonChecked, "Pick one option"),
        new("MultiChoice", "Multiple choice", MudBlazor.Icons.Material.Outlined.CheckBox, "Tick any that apply"),
        new("Ranking", "Ranking", MudBlazor.Icons.Material.Outlined.FormatListNumbered, "Put the options in order"),
        new("Likert", "Agree scale", MudBlazor.Icons.Material.Outlined.LinearScale, "Strongly disagree to strongly agree"),
        new("Rating", "Rating", MudBlazor.Icons.Material.Outlined.StarOutline, "One to five stars"),
        new("Text", "Short text", MudBlazor.Icons.Material.Outlined.ShortText, "A line of text"),
        new("LongText", "Long text", MudBlazor.Icons.Material.Outlined.Notes, "A paragraph"),
        new("Number", "Number", MudBlazor.Icons.Material.Outlined.Pin, "A number"),
        new("Date", "Date", MudBlazor.Icons.Material.Outlined.Event, "A date"),
        new("Email", "Email", MudBlazor.Icons.Material.Outlined.AlternateEmail, "An email address"),
        new("Info", "Information", MudBlazor.Icons.Material.Outlined.Info, "Text to read, no answer")
    ];

    public static TypeInfo Of(string? type) => All.FirstOrDefault(t => t.Type == type) ?? All[0];
}
