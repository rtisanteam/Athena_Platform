namespace Rtisan.Shared.Actions;

/// <summary>A question the signed-in person's groups are responsible or accountable for (Portal_My_Actions).</summary>
public sealed class MyActionRow
{
    public string PlaybooksID { get; set; } = "";
    public string Workbook { get; set; } = "";
    public string? StandardName { get; set; }
    public DateTime? WorkbookDue { get; set; }
    public bool IsSample { get; set; }
    public string Playbooks_QuestionsID { get; set; } = "";
    public string? SectionName { get; set; }
    public int DisplayOrder { get; set; }
    public string? QuestionNumber { get; set; }
    public string? Title { get; set; }
    public string? QuestionFormal { get; set; }
    public string? Question { get; set; }
    public string? WhyItMatters { get; set; }
    public string? Guidance { get; set; }
    public string? ResponsibleGroup { get; set; }
    public string? AccountableGroup { get; set; }
    public string MyPart { get; set; } = "Responsible";
    public string Status { get; set; } = "";
    public bool NeedsAction { get; set; }
    public string? Answer { get; set; }
    public string? AnsweredBy { get; set; }
    public DateTime? AnsweredDate { get; set; }
    public string? RiskLevel { get; set; }
    public DateTime? DueDate { get; set; }

    public bool Late => NeedsAction && DueDate is { } d && d.Date < DateTime.Today;
    /// <summary>The words people read: the plain question if there is one, else the formal one.</summary>
    public string Ask => !string.IsNullOrWhiteSpace(Question) ? Question! : QuestionFormal ?? Title ?? "";
}
