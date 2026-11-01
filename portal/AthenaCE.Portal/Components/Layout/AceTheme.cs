using MudBlazor;

namespace AthenaCE.Portal.Components.Layout;

public static class AceTheme
{
    public static readonly MudTheme Theme = new()
    {
        PaletteLight = new PaletteLight
        {
            Primary = "#1F3A5F",
            Secondary = "#1F8A8A",
            Tertiary = "#C9A227",
            AppbarBackground = "#FFFFFF",
            AppbarText = "#1F3A5F",
            Background = "#F5F7FA",
            DrawerBackground = "#FFFFFF",
            DrawerText = "#33415C",
            Success = "#2E7D32",
            Warning = "#B26A00",
            Error = "#C62828",
        },
        Typography = new Typography
        {
            Default = new DefaultTypography { FontFamily = ["Inter", "Segoe UI", "Arial", "sans-serif"] }
        },
        LayoutProperties = new LayoutProperties { DefaultBorderRadius = "6px", DrawerWidthLeft = "240px" }
    };
}
