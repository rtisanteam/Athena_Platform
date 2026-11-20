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

/// <summary>Where uploads go, decided by App settings (File storage) at the moment of each upload, so switching
/// "Use SharePoint for CFGC files" takes effect straight away. Yes: the SharePoint CFG_App folder, through the copy
/// OneDrive syncs on this server (Uploads\organisation\area\...); until the Graph connection exists. No, or the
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

    /// <summary>Where in the organisation's upload folder a file belongs: an area (Data, Workbooks, Organisation, Library,
    /// Reports ...) and the folders under it, e.g. new("Data", "Nova_Forge_AR", "2023-03-30").</summary>
    public sealed record Place(string Area, params string[] Folders);

    /// <summary>The upload folders, the same in SharePoint and on this server:
    ///   Uploads\&lt;organisation&gt;\&lt;area&gt;\&lt;folders&gt;\&lt;yyyy-MM-dd HHmmss&gt; &lt;file name&gt;
    /// e.g. Uploads\Nova Forge\Data\Nova_Forge_AR\2023-03-30\2026-11-20 081512 Nova_Forge_AR Transactional Data 2019-2020.csv
    ///      Uploads\Nova Forge\Workbooks\AR review Q4 2026\2.5 Transaction file\2026-11-20 081512 ledger.pdf
    /// The time in front keeps every upload: uploading the same file again never overwrites the earlier copy.</summary>
    public async Task<Saved> SaveAsync(Place place, string fileName, Stream content, IProgress<long>? progress = null, CancellationToken cancel = default)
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

        var parts = new List<string> { Folder(session.Current?.Organisation ?? session.Current?.OrganisationsID ?? "Unknown organisation"), Folder(place.Area) };
        parts.AddRange(place.Folders.Where(f => !string.IsNullOrWhiteSpace(f)).Select(f => Folder(f)));   // not Select(Folder): that passes the index as the length
        parts.Add($"{DateTime.Now:yyyy-MM-dd HHmmss} {Folder(Path.GetFileName(fileName), 150)}");
        var relative = Path.Combine([.. parts]);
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

    /// <summary>The full path of a file <see cref="SaveAsync"/> kept, from its StorageUri (to read it again, e.g. to import it
    /// once its columns are mapped).</summary>
    public async Task<string> PathOfAsync(string storageUri)
    {
        string root, relative;
        if (storageUri.StartsWith(SharePointPrefix, StringComparison.OrdinalIgnoreCase))
        {
            var setting = await db.FirstAsync<StorageRow>("select UseSharePoint, SyncFolder from {S}.Portal_File_Storage");
            if (string.IsNullOrWhiteSpace(setting?.SyncFolder))
                throw new AceUserException("The file is kept in SharePoint, but the synced folder is not set in App settings, so it cannot be read.");
            root = Path.Combine(setting.SyncFolder, "Uploads"); relative = storageUri[SharePointPrefix.Length..];
        }
        else { root = Path.IsPathRooted(o.Root) ? o.Root : Path.Combine(env.ContentRootPath, o.Root); relative = storageUri; }
        var full = Path.GetFullPath(Path.Combine(root, relative.Replace('/', Path.DirectorySeparatorChar)));
        if (!full.StartsWith(Path.GetFullPath(root), StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("Invalid upload path.");
        if (!File.Exists(full)) throw new AceUserException($"The uploaded file is no longer there ({relative}): upload it again.");
        return full;
    }

    /// <summary>A readable folder or file name: keeps letters, digits, spaces and . _ - ( ) &amp;; anything Windows or
    /// SharePoint refuses becomes _, no leading or trailing dots or spaces, and a sensible length.</summary>
    private static string Folder(string part, int max = 80)
    {
        var s = Unsafe().Replace(part, "_").Trim().Trim('.').Trim();
        if (s.Length > max) s = s[..max].Trim();
        return s.Length == 0 ? "_" : s;
    }

    [GeneratedRegex(@"[^\p{L}\p{N} ._()&'-]")]
    private static partial Regex Unsafe();
}
