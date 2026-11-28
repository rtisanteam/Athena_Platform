using System.Text.RegularExpressions;
using Microsoft.Extensions.Options;
using CFGC.Portal.Data;

namespace CFGC.Portal.Services;

public sealed class DocumentStoreOptions
{
    /// <summary>Folder for uploaded documents (outside wwwroot, so they cannot be fetched directly).</summary>
    public string Root { get; set; } = "App_Data/uploads";
    public long MaxBytes { get; set; } = 50 * 1024 * 1024;   // client ledgers run to 15 MB and more
    public string[] AllowedExtensions { get; set; } = [".pdf", ".docx", ".doc", ".xlsx", ".xls", ".csv", ".txt", ".md", ".png", ".jpg", ".jpeg"];
}

/// <summary>Where uploaded evidence documents are kept. Local disk for now; Azure Blob Storage replaces this in
/// production without changing the screens (the database only stores the returned path).</summary>
public interface IDocumentStore
{
    Task<string> SaveAsync(string schema, string workbookId, string fileName, Stream content, CancellationToken cancel = default);
    string? Validate(string fileName, long size);
}

public sealed partial class LocalDocumentStore(IOptions<DocumentStoreOptions> options, IWebHostEnvironment env) : IDocumentStore
{
    private readonly DocumentStoreOptions o = options.Value;

    public string? Validate(string fileName, long size)
    {
        var ext = Path.GetExtension(fileName).ToLowerInvariant();
        if (!o.AllowedExtensions.Contains(ext)) return $"{ext} files cannot be uploaded. Allowed: {string.Join(", ", o.AllowedExtensions)}.";
        if (size > o.MaxBytes) return $"The file is larger than {o.MaxBytes / (1024 * 1024)} MB.";
        return null;
    }

    public async Task<string> SaveAsync(string schema, string workbookId, string fileName, Stream content, CancellationToken cancel = default)
    {
        var safeName = SafeName().Replace(Path.GetFileName(fileName), "_");
        var relative = Path.Combine(Safe(schema), Safe(workbookId), $"{Guid.NewGuid():N}_{safeName}");
        var root = Path.IsPathRooted(o.Root) ? o.Root : Path.Combine(env.ContentRootPath, o.Root);
        var full = Path.GetFullPath(Path.Combine(root, relative));
        if (!full.StartsWith(Path.GetFullPath(root), StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("Invalid upload path.");

        Directory.CreateDirectory(Path.GetDirectoryName(full)!);
        await using var file = File.Create(full);
        await content.CopyToAsync(file, cancel);
        return relative.Replace('\\', '/');
    }

    private static string Safe(string part) => SafeName().Replace(part, "_");

    [GeneratedRegex(@"[^A-Za-z0-9._ -]")]
    private static partial Regex SafeName();
}

// FileStorage (where uploads go) is in Rtisan.Shared.DataImport since 28 Nov 2026.
