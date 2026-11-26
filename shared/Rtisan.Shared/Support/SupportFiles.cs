using System.Text.RegularExpressions;
using AngleSharp.Dom;
using Ganss.Xss;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using Microsoft.JSInterop;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.Support;

/// <summary>Pictures in support messages (pasted, uploaded, or the screenshot of the page). They are files, never in the
/// database: <c>&lt;Documents root&gt;\..\support\yyyyMMdd-&lt;guid&gt;.png</c> (on the server <c>Store\&lt;Portal&gt;\support</c>), linked from
/// the message as <c>/support-file/&lt;name&gt;</c>. That address only serves a file to someone who can see a message that
/// links to it (Portal_Support_Messages), so the database's access rules decide.</summary>
public sealed partial class SupportFiles(IConfiguration config, IWebHostEnvironment env)
{
    public const string UrlPrefix = "/support-file/";
    public const long MaxBytes = 10 * 1024 * 1024;

    private static readonly Dictionary<string, string> Extensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ["image/png"] = ".png", ["image/jpeg"] = ".jpg", ["image/gif"] = ".gif", ["image/webp"] = ".webp",
    };

    /// <summary>Beside the uploads folder (Documents:Root), as the logos are.</summary>
    public string Folder
    {
        get
        {
            var root = config["Documents:Root"] ?? "App_Data/uploads";
            var full = Path.IsPathRooted(root) ? root : Path.Combine(env.ContentRootPath, root);
            return Path.GetFullPath(Path.Combine(full, "..", "support"));
        }
    }

    /// <summary>Saves a picture and returns its address (/support-file/...).</summary>
    public async Task<string> SaveAsync(Stream picture, string contentType)
    {
        if (!Extensions.TryGetValue(contentType ?? "", out var ext))
            throw new AceUserException("Only pictures (PNG, JPEG, GIF or WebP) can be added.");
        Directory.CreateDirectory(Folder);
        var name = $"{DateTime.UtcNow:yyyyMMdd}-{Guid.NewGuid():N}{ext}";
        var path = Path.Combine(Folder, name);
        await using (var file = File.Create(path)) await picture.CopyToAsync(file);
        return UrlPrefix + name;
    }

    /// <summary>The file for a name from the address, or null (only names this class makes are accepted).</summary>
    public string? PathFor(string name)
    {
        if (!NamePattern().IsMatch(name)) return null;
        var path = Path.Combine(Folder, name);
        return File.Exists(path) ? path : null;
    }

    public static string ContentTypeFor(string name) => Path.GetExtension(name).ToLowerInvariant() switch
    {
        ".png" => "image/png", ".jpg" => "image/jpeg", ".gif" => "image/gif", ".webp" => "image/webp", _ => "application/octet-stream",
    };

    [GeneratedRegex(@"^\d{8}-[0-9a-f]{32}\.(png|jpg|gif|webp)$")]
    private static partial Regex NamePattern();
}

/// <summary>Receives pictures from the browser (the editor and the screenshot) for one component.</summary>
public sealed class SupportUploader(SupportFiles files)
{
    [JSInvokable]
    public async Task<string?> UploadImage(IJSStreamReference picture, string contentType)
    {
        await using var stream = await picture.OpenReadStreamAsync(SupportFiles.MaxBytes);
        return await files.SaveAsync(stream, contentType);
    }
}

/// <summary>Message text is HTML from the editor: cleaned here before it is saved, so only plain formatting, links and
/// our own pictures remain (no scripts, styles, other sites' images or embedded data).</summary>
public static class SupportHtml
{
    private static readonly string[] Tags = ["p", "br", "div", "span", "b", "strong", "i", "em", "u", "s", "ul", "ol", "li", "a", "img", "blockquote", "pre", "code", "h3", "h4"];

    public static string Clean(string? html)
    {
        var s = new HtmlSanitizer();
        s.AllowedTags.Clear(); foreach (var t in Tags) s.AllowedTags.Add(t);
        s.AllowedAttributes.Clear(); s.AllowedAttributes.Add("href"); s.AllowedAttributes.Add("src"); s.AllowedAttributes.Add("alt");
        s.AllowedCssProperties.Clear();
        s.AllowedSchemes.Clear(); s.AllowedSchemes.Add("https"); s.AllowedSchemes.Add("http"); s.AllowedSchemes.Add("mailto");
        s.AllowDataAttributes = false;
        s.PostProcessNode += (_, e) =>
        {
            if (e.Node is not IElement el) return;
            if (el.LocalName == "img" && !(el.GetAttribute("src") ?? "").StartsWith(UrlPrefixOnly, StringComparison.Ordinal)) el.Remove();
            if (el.LocalName == "a") { el.SetAttribute("target", "_blank"); el.SetAttribute("rel", "noopener noreferrer"); }
        };
        return TidyBlankLines(s.Sanitize(html ?? ""));
    }

    // empty lines (the ones put in to show where to start typing): none at the start or end, at most one in a row
    private const string Blank = @"<(?<t>p|div)>\s*(?:<br\s*/?>|&nbsp;)?\s*</\k<t>>";
    private static string TidyBlankLines(string html)
    {
        html = Regex.Replace(html, $@"^(?:\s*{Blank})+", "");
        html = Regex.Replace(html, $@"(?:\s*{Blank})+\s*$", "");
        html = Regex.Replace(html, $@"(?<one>{Blank})(?:\s*{Blank})+", "${one}");
        return html.Trim();
    }

    /// <summary>True when there is nothing to send: no words and no picture.</summary>
    public static bool IsEmpty(string? cleaned) =>
        string.IsNullOrWhiteSpace(cleaned) ||
        (!cleaned.Contains("<img", StringComparison.OrdinalIgnoreCase) &&
         string.IsNullOrWhiteSpace(Regex.Replace(Regex.Replace(cleaned, "<[^>]+>", " "), "&nbsp;", " ")));

    private const string UrlPrefixOnly = SupportFiles.UrlPrefix;
}
