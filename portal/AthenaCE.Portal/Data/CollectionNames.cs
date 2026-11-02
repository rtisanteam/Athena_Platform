namespace AthenaCE.Portal.Data;

/// <summary>How a collection is named on screen: the organisation and its own description of the collection,
/// e.g. "TF-DemoClient (charity therapy services)", with the standard it is based on shown separately,
/// e.g. "ISO/IEC 27001:2022 Information Security v1.0".</summary>
public static class CollectionNames
{
    public static string Name(string? organisation, string? title, string? playbook) =>
        string.IsNullOrWhiteSpace(title) || string.Equals(title.Trim(), playbook?.Trim(), StringComparison.OrdinalIgnoreCase)
            ? organisation ?? ""
            : $"{organisation} ({title.Trim()})";

    public static string Standard(string? playbook, string? version) =>
        string.IsNullOrWhiteSpace(version) ? playbook ?? "" : $"{playbook} v{version}";
}
