using MudBlazor;

namespace QWS.Portal.Components.Layout;

public static class AceTheme
{
    public static readonly MudTheme Theme = new()
    {
        PaletteLight = new PaletteLight
        {
            Primary = "#1B3A6B",
            Secondary = "#B8862B",
            Tertiary = "#F28C28",
            AppbarBackground = "#FFFFFF",
            AppbarText = "#1B3A6B",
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
