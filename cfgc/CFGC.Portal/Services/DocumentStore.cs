using System.Text.RegularExpressions;
using Microsoft.Extensions.Options;
using CFGC.Portal.Data;

namespace CFGC.Portal.Services;

public sealed class DocumentStoreOptions
{
    /// <summary>Folder for uploaded documents (outside wwwroot, so they cannot be fetched directly).</summary>
    public string Root { get; set; } = "App_Data/uploads";
    public long MaxBytes { get; set; } = 50 * 1024 * 1024;   // client ledgers run to 15 MB and more
    public string[] AllowedExtensions { get; set; } = [".pdf", ".docx", ".doc", ".xlsx", ".xls", ".txt", ".md", ".png", ".jpg", ".jpeg"];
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

/// <summary>Where uploads go, decided by App settings (File storage) at the moment of each upload, so switching
/// "Use SharePoint for CFGC files" takes effect straight away. Yes: the SharePoint CFG_App folder, through the copy
/// OneDrive syncs on this server (Uploads\organisation\workbook\...); until the Graph connection exists. No, or the
/// synced folder cannot be found: the portal's own folder, as before, and the caller is told why.</summary>
public sealed partial class FileStorage(AceDb db, UserSession session, IOptions<DocumentStoreOptions> options, IWebHostEnvironment env)
{
    public const string SharePointPrefix = "sharepoint-sync:";
    private readonly DocumentStoreOptions o = options.Value;

    public sealed record Saved(string StorageUri, bool InSharePoint, string Where, string? Note, string FullPath);

    private sealed class StorageRow { public bool UseSharePoint { get; set; } public string? SyncFolder { get; set; } }

    public string? Validate(string fileName, long size)
    {
        var ext = Path.GetExtension(fileName).ToLowerInvariant();
        if (!o.AllowedExtensions.Contains(ext)) return $"{ext} files cannot be uploaded. Allowed: {string.Join(", ", o.AllowedExtensions)}.";
        if (size > o.MaxBytes) return $"The file is larger than {o.MaxBytes / (1024 * 1024)} MB.";
        return null;
    }

    public long MaxBytes => o.MaxBytes;

    public async Task<Saved> SaveAsync(string workbookId, string fileName, Stream content, IProgress<long>? progress = null, CancellationToken cancel = default)
    {
        var setting = await db.FirstAsync<StorageRow>("select UseSharePoint, SyncFolder from {S}.Portal_File_Storage");
        string? note = null;
        string root, prefix, where;
        if (setting?.UseSharePoint == true && !string.IsNullOrWhiteSpace(setting.SyncFolder) && Directory.Exists(setting.SyncFolder))
        {
            root = Path.Combine(setting.SyncFolder, "Uploads"); prefix = SharePointPrefix; where = "SharePoint (CFG_App\\Uploads)";
        }
        else
        {
            if (setting?.UseSharePoint == true)
                note = "SharePoint is switched on but its synced folder was not found on this server, so the file was kept here instead.";
            root = Path.IsPathRooted(o.Root) ? o.Root : Path.Combine(env.ContentRootPath, o.Root); prefix = ""; where = "this server";
        }

        var org = Safe(session.Current?.Organisation ?? session.Current?.OrganisationsID ?? "Unknown");
        var relative = Path.Combine(org, Safe(workbookId), $"{DateTime.Now:yyyyMMdd-HHmmss}_{Safe(Path.GetFileName(fileName))}");
        var full = Path.GetFullPath(Path.Combine(root, relative));
        if (!full.StartsWith(Path.GetFullPath(root), StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("Invalid upload path.");

        Directory.CreateDirectory(Path.GetDirectoryName(full)!);
        await using (var file = File.Create(full))
        {
            var buffer = new byte[81920];
            long total = 0;
            int read;
            while ((read = await content.ReadAsync(buffer, cancel)) > 0)
            {
                await file.WriteAsync(buffer.AsMemory(0, read), cancel);
                total += read;
                progress?.Report(total);
            }
        }
        return new Saved(prefix + relative.Replace('\\', '/'), prefix.Length > 0, where, note, full);
    }

    private static string Safe(string part) => SafeName().Replace(part, "_").Trim();

    [GeneratedRegex(@"[^A-Za-z0-9._ -]")]
    private static partial Regex SafeName();
}
