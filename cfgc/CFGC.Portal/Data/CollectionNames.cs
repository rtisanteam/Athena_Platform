namespace CFGC.Portal.Data;

/// <summary>How a collection is named on screen: the organisation and its own description of the collection,
/// e.g. "Nova Forge (AR review)", with the standard it is based on shown separately,
/// e.g. "Accounts Receivable Model v0.1".</summary>
public static class CollectionNames
{
    public static string Name(string? organisation, string? title, string? playbook) =>
        string.IsNullOrWhiteSpace(title) || string.Equals(title.Trim(), playbook?.Trim(), StringComparison.OrdinalIgnoreCase)
            ? organisation ?? ""
            : $"{organisation} ({title.Trim()})";

    public static string Standard(string? playbook, string? version) =>
        string.IsNullOrWhiteSpace(version) ? playbook ?? "" : $"{playbook} v{version}";
}
