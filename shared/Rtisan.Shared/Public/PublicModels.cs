namespace Rtisan.Shared.Public;

/// <summary>An organisation's public page settings (Portal_Public_Pages).</summary>
public sealed class PublicPageRow
{
    public string OrganisationsID { get; set; } = "";
    public string Organisation { get; set; } = "";
    public string? CompanyCode { get; set; }
    public bool HasPage { get; set; }
    public string? PublicCode { get; set; }
    public bool IsOn { get; set; }
    public string? Title { get; set; }
    public string? Welcome { get; set; }
    public string? ContactName { get; set; }
    public string? ContactEmail { get; set; }
    public string? ContactPhone { get; set; }
    public string? Website { get; set; }
    public bool FeedbackOn { get; set; } = true;
    public bool RegisterOn { get; set; } = true;
    public string? JoinOrganisationsID { get; set; }
    public string? JoinOrganisation { get; set; }
    public string? Quote { get; set; }
    public string? QuoteBy { get; set; }
    public int Unread { get; set; }
    public int Members { get; set; }
}

/// <summary>A workbook and how it is offered on the public page (Portal_Public_Workbooks).</summary>
public sealed class PublicWorkbookRow
{
    public string PlaybooksID { get; set; } = "";
    public string OrganisationsID { get; set; } = "";
    public string Name { get; set; } = "";
    public string? Summary { get; set; }
    public string PlaybookKind { get; set; } = "";
    public string? RunMode { get; set; }
    public bool IsPublic { get; set; }
    public string Availability { get; set; } = "Available";
    public bool IsFree { get; set; } = true;
    public decimal? Price { get; set; }
    public string Currency { get; set; } = "GBP";
    public string? CardTitle { get; set; }
    public string? CardSummary { get; set; }
    public int DisplayOrder { get; set; }
    public string? GroupName { get; set; }
    /// <summary>The Library playbook it was made from.</summary>
    public string? SourcePlaybooksID { get; set; }
    /// <summary>It belongs to the signed-in organisation (only then can it be changed).</summary>
    public bool IsMine { get; set; }

    public PublicWorkbookRow Copy() => (PublicWorkbookRow)MemberwiseClone();
    public string PriceText => IsFree ? "Free" : Price is { } p ? "£" + p.ToString("0.00") : "Cost TBC";
    public string AvailabilityText => Availability switch { "ComingSoon" => "Coming soon", "Closed" => "Closed", _ => "Available" };
}

/// <summary>A visitor's comment (Portal_Public_Feedback).</summary>
public sealed class PublicFeedbackRow
{
    public string Public_FeedbackID { get; set; } = "";
    public string OrganisationsID { get; set; } = "";
    public string? Name { get; set; }
    public string? Email { get; set; }
    public string Message { get; set; } = "";
    public DateTime Created { get; set; }
    public bool IsRead { get; set; }
}

/// <summary>A group's introduction on a public page (Portal_Public_Groups).</summary>
public sealed class PublicGroupRow
{
    public string OrganisationsID { get; set; } = "";
    public string GroupName { get; set; } = "";
    public string? Intro { get; set; }
}
