using Microsoft.AspNetCore.Components;

namespace AthenaCE.Portal.Services;

public static class NavigationExtensions
{
    /// <summary>True while the browser is still on the given record page (e.g. "workbook/WB123"), with or without one of its
    /// tab names after it. MudTabs reports tab changes while it is being taken down on the way to another page; those must
    /// be ignored, or the old page would look up a tab that is gone and pull the browser back to itself.</summary>
    public static bool IsOn(this NavigationManager nav, string page, IEnumerable<string> tabs)
    {
        var current = nav.ToBaseRelativePath(nav.Uri).Split('?', '#')[0].Trim('/');
        page = page.Trim('/');
        if (current.Equals(page, StringComparison.OrdinalIgnoreCase)) return true;
        return current.StartsWith(page + "/", StringComparison.OrdinalIgnoreCase)
            && tabs.Contains(current[(page.Length + 1)..], StringComparer.OrdinalIgnoreCase);
    }
}
