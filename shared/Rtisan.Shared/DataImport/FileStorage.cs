using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Options;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.DataImport;

/// <summary>Where uploads are kept and what may be uploaded (configuration section "Documents" of each portal).</summary>
public sealed class FileStorageOptions
{
    /// <summary>Folder for uploads (outside wwwroot, so they cannot be fetched directly).</summary>
    public string Root { get; set; } = "App_Data/uploads";
    public long MaxBytes { get; set; } = 50 * 1024 * 1024;   // client ledgers and system reports run to 15 MB and more
    public string[] AllowedExtensions { get; set; } = [".pdf", ".docx", ".doc", ".xlsx", ".xls", ".csv", ".txt", ".md", ".png", ".jpg", ".jpeg"];
}

/// <summary>Where uploads go, decided by App settings (File storage, Portal_File_Storage) at the moment of each upload, so
/// switching SharePoint on takes effect straight away. Yes: the SharePoint folder, through the copy OneDrive syncs on this
/// server (Uploads\organisation\area\...); until the Graph connection exists. No, the synced folder cannot be found, or the
/// portal has no such setting (Athena-CE for now): the portal's own folder, and the caller is told why when SharePoint was
/// meant. Moved from the CFGC portal (28 Nov 2026) so every portal keeps its uploads the same way.</summary>
public sealed partial class FileStorage(AceDb db, UserSession session, IOptions<FileStorageOptions> options, IWebHostEnvironment env)
{
    public const string SharePointPrefix = "sharepoint-sync:";
    private readonly FileStorageOptions o = options.Value;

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

    /// <summary>The storage setting, when the portal has one (CFG: Portal_File_Storage); none means this server.</summary>
    private async Task<StorageRow?> SettingAsync()
    {
        try { return await db.FirstAsync<StorageRow>("select UseSharePoint, SyncFolder from {S}.Portal_File_Storage"); }
        catch (Microsoft.Data.SqlClient.SqlException) { return null; }   // the portal keeps everything on this server
    }

    /// <summary>The upload folders, the same in SharePoint and on this server:
    ///   Uploads\&lt;organisation&gt;\&lt;area&gt;\&lt;folders&gt;\&lt;yyyy-MM-dd HHmmss&gt; &lt;file name&gt;
    /// e.g. Uploads\Nova Forge\Data\Nova_Forge_AR\2023-03-30\2026-11-20 081512 Nova_Forge_AR Transactional Data 2019-2020.csv
    /// The time in front keeps every upload: uploading the same file again never overwrites the earlier copy.</summary>
    public async Task<Saved> SaveAsync(Place place, string fileName, Stream content, IProgress<long>? progress = null, CancellationToken cancel = default)
    {
        var setting = await SettingAsync();
        string? note = null;
        string root, prefix, where;
        if (setting?.UseSharePoint == true && !string.IsNullOrWhiteSpace(setting.SyncFolder) && Directory.Exists(setting.SyncFolder))
        {
            root = Path.Combine(setting.SyncFolder, "Uploads"); prefix = SharePointPrefix; where = "SharePoint (Uploads)";
        }
        else
        {
            if (setting?.UseSharePoint == true)
                note = "SharePoint is switched on but its synced folder was not found on this server, so the file was kept here instead.";
            root = LocalRoot(); prefix = ""; where = "this server";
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
    /// once its columns are mapped, or to download it).</summary>
    public async Task<string> PathOfAsync(string storageUri)
    {
        string root, relative;
        if (storageUri.StartsWith(SharePointPrefix, StringComparison.OrdinalIgnoreCase))
        {
            var setting = await SettingAsync();
            if (string.IsNullOrWhiteSpace(setting?.SyncFolder))
                throw new AceUserException("The file is kept in SharePoint, but the synced folder is not set in App settings, so it cannot be read.");
            root = Path.Combine(setting.SyncFolder, "Uploads"); relative = storageUri[SharePointPrefix.Length..];
        }
        else { root = LocalRoot(); relative = storageUri; }
        var full = Path.GetFullPath(Path.Combine(root, relative.Replace('/', Path.DirectorySeparatorChar)));
        if (!full.StartsWith(Path.GetFullPath(root), StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("Invalid upload path.");
        if (!File.Exists(full)) throw new AceUserException($"The uploaded file is no longer there ({relative}): upload it again.");
        return full;
    }

    private string LocalRoot() => Path.IsPathRooted(o.Root) ? o.Root : Path.Combine(env.ContentRootPath, o.Root);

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
