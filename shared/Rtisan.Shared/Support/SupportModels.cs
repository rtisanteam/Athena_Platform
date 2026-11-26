namespace Rtisan.Shared.Support;

/// <summary>A row of Portal_Support_Tickets.</summary>
public sealed class SupportTicketRow
{
    public string Support_TicketsID { get; set; } = "";
    public int TicketNumber { get; set; }
    public string Subject { get; set; } = "";
    public string? PageUrl { get; set; }
    public string? Organisation { get; set; }
    public string Type { get; set; } = "";
    public string TypeLabel { get; set; } = "";
    public string Category { get; set; } = "";
    public string CategoryLabel { get; set; } = "";
    public string Status { get; set; } = "";
    public string StatusLabel { get; set; } = "";
    public string? RaisedBy { get; set; }
    public DateTime Created { get; set; }
    public DateTime LastMessageDate { get; set; }
    public bool LastFromSupport { get; set; }
    public DateTime? ClosedDate { get; set; }
    public bool IsMine { get; set; }
    public bool ViewerIsSupport { get; set; }
    public bool IsUnread { get; set; }
    public int Messages { get; set; }
}

/// <summary>A row of Portal_Support_Messages: a message, or a status change.</summary>
public sealed class SupportMessageRow
{
    public string Support_MessagesID { get; set; } = "";
    public string Support_TicketsID { get; set; } = "";
    public string? Author { get; set; }
    public bool FromSupport { get; set; }
    public string? Body { get; set; }
    public string? StatusChange { get; set; }
    public DateTime Created { get; set; }
    public bool IsMine { get; set; }
}

/// <summary>A row of Portal_Support_Choices (keywords).</summary>
public sealed class SupportChoice
{
    public string Category { get; set; } = "";
    public string Value { get; set; } = "";
    public string Label { get; set; } = "";
    public int? SortOrder { get; set; }
}

public sealed class SupportCreated
{
    public string Support_TicketsID { get; set; } = "";
    public int TicketNumber { get; set; }
}
