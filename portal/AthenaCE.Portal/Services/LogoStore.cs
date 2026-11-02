using System.Text.RegularExpressions;
using Microsoft.Extensions.Options;

namespace AthenaCE.Portal.Services;

/// <summary>Organisation logos: small images kept in App_Data/logos and served by /org-logo/{file}. The database stores
/// the site path (/org-logo/...). SVG is not accepted, because an SVG can carry script.</summary>
public sealed partial class LogoStore(IOptions<DocumentStoreOptions> options, IWebHostEnvironment env)
{
    public const long MaxBytes = 1024 * 1024;
    public const string UrlPrefix = "/org-logo/";

    private static readonly Dictionary<string, string> Types = new(StringComparer.OrdinalIgnoreCase)
    {
        [".png"] = "image/png", [".jpg"] = "image/jpeg", [".jpeg"] = "image/jpeg", [".webp"] = "image/webp"
    };

    private string Root => Path.GetFullPath(Path.Combine(
        Path.IsPathRooted(options.Value.Root) ? options.Value.Root : Path.Combine(env.ContentRootPath, options.Value.Root), "..", "logos"));

    public static string Accept => string.Join(",", Types.Keys);

    public static string? Validate(string fileName, long size)
    {
        if (!Types.ContainsKey(Path.GetExtension(fileName))) return "Use a PNG, JPG or WebP image.";
        if (size > MaxBytes) return "The logo must be 1 MB or smaller.";
        return null;
    }

    /// <summary>Saves the image under a new random name and returns its site path.</summary>
    public async Task<string> SaveAsync(string organisationsId, string fileName, Stream content, CancellationToken cancel = default)
    {
        var name = $"{SafeName().Replace(organisationsId, "_")}_{Guid.NewGuid():N}{Path.GetExtension(fileName).ToLowerInvariant()}";
        Directory.CreateDirectory(Root);
        await using var file = File.Create(Path.Combine(Root, name));
        await content.CopyToAsync(file, cancel);
        return UrlPrefix + name;
    }

    /// <summary>The file and content type for a logo name from the URL, or null when it is not one of ours.</summary>
    public (string Path, string ContentType)? Find(string name)
    {
        if (!LogoName().IsMatch(name) || !Types.TryGetValue(Path.GetExtension(name), out var type)) return null;
        var full = Path.Combine(Root, name);
        return File.Exists(full) ? (full, type) : null;
    }

    [GeneratedRegex(@"[^A-Za-z0-9_-]")]
    private static partial Regex SafeName();

    [GeneratedRegex(@"^[A-Za-z0-9_-]+_[0-9a-f]{32}\.(png|jpe?g|webp)$")]
    private static partial Regex LogoName();
}
