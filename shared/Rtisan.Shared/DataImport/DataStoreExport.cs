using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.DataImport;

/// <summary>Downloads the signed-in organisation's data store for one kind of file (Transactions, Supplier ...) as CSV,
/// so the loaded data can be checked by hand, e.g. in Excel: <c>/data-store/{kind}</c>; or its processed data (the
/// workbook's calculations), one file at a time: <c>/data-store/{kind}?data=processed&amp;file={source file name}</c>.
/// Only the organisation's own data set is found (Portal_Data_Set reads the session), so nobody can download another's.
/// <code>app.MapDataStoreExport();</code></summary>
public static class DataStoreExport
{
    public const string UrlPrefix = "/data-store/";
    /// <summary>A document kept on a workbook's Upload item (DocumentUpload): <c>/answer-file/{answer data id}</c>.</summary>
    public const string AnswerFilePrefix = "/answer-file/";

    public static WebApplication MapDataStoreExport(this WebApplication app)
    {
        // a document on a workbook answer: found through Portal_Playbook_Content (the signed-in organisation's playbooks only)
        app.MapGet(AnswerFilePrefix + "{id}", async (string id, HttpContext http, IServiceProvider services) =>
        {
            await using var scope = services.CreateAsyncScope();
            var session = scope.ServiceProvider.GetRequiredService<UserSession>();
            var product = scope.ServiceProvider.GetRequiredService<Microsoft.Extensions.Options.IOptions<PortalProduct>>().Value;
            session.Start(http.Request.Cookies[product.TokenCookie], http.Request.Cookies[product.SchemaCookie]);
            var db = scope.ServiceProvider.GetRequiredService<AceDb>();
            Rtisan.Shared.Playbooks.PbContent? item;
            try { item = await db.FirstAsync<Rtisan.Shared.Playbooks.PbContent>("select top 1 * from {S}.Portal_Playbook_Content where Playbooks_AnswerDataID = @id and StorageURI is not null", new { id }); }
            catch (SessionExpiredException) { return Results.Unauthorized(); }
            if (item?.StorageURI is null) return Results.NotFound();
            string path;
            try { path = await scope.ServiceProvider.GetRequiredService<FileStorage>().PathOfAsync(item.StorageURI); }
            catch (AceUserException e) { return Results.Problem(e.Message, statusCode: 404); }
            var name = item.ValueText ?? Path.GetFileName(path);
            var type = new Microsoft.AspNetCore.StaticFiles.FileExtensionContentTypeProvider().TryGetContentType(name, out var t) ? t : "application/octet-stream";
            return Results.File(path, type, name);
        });

        app.MapGet(UrlPrefix + "{kind}", async (string kind, HttpContext http, IServiceProvider services) =>
        {
            await using var scope = services.CreateAsyncScope();
            var session = scope.ServiceProvider.GetRequiredService<UserSession>();
            var product = scope.ServiceProvider.GetRequiredService<Microsoft.Extensions.Options.IOptions<PortalProduct>>().Value;
            session.Start(http.Request.Cookies[product.TokenCookie], http.Request.Cookies[product.SchemaCookie]);
            var db = scope.ServiceProvider.GetRequiredService<AceDb>();
            DataSetRow? set;
            // ?set=<id>: a file check's own data set (Tools > Check a file); otherwise the organisation's for the kind of file
            var setId = http.Request.Query["set"].ToString();
            try
            {
                set = string.IsNullOrWhiteSpace(setId)
                    ? await db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set where FileKind = @k and IsCheck = 0", new { k = kind })
                    : await db.FirstAsync<DataSetRow>("select * from {S}.Portal_Data_Set where Data_SetsID = @id and FileKind = @k", new { id = setId, k = kind });
            }
            catch (SessionExpiredException) { return Results.Unauthorized(); }
            // ?data=processed: the processed data (the workbook's calculations, CFG.Data_Process); otherwise the cleaned data store.
            // The table is named from the data set; only letters, digits and _ are ever used in a table name here.
            var processed = string.Equals(http.Request.Query["data"], "processed", StringComparison.OrdinalIgnoreCase);
            // the processed data is downloaded one file at a time (Rab, 26 Nov 2026): never the whole data set
            var file = http.Request.Query["file"].ToString();
            if (processed && string.IsNullOrWhiteSpace(file)) return Results.Problem("Choose the file whose processed data to download.", statusCode: 400);
            var table = processed ? $"Data_Processed_{set?.ReportOwner}_{set?.ReportType}" : $"DHS_AData_Store_{set?.ReportOwner}_{set?.ReportType}";
            if (set is null || !Regex.IsMatch(table, "^[A-Za-z0-9_]+$")) return Results.NotFound();
            if (await db.CountAsync("select count(*) from sys.tables where name = @t and schema_id = schema_id(@s)", new { t = table, s = db.Session.Schema }) == 0)
                return Results.Problem(processed ? $"The {kind.ToLowerInvariant()} data has not been processed yet."
                                                 : $"Nothing has been loaded into the {kind.ToLowerInvariant()} data store yet.", statusCode: 404);

            // personal data (a playbook field marked IsPersonalData, e.g. a user name): administrators see it, everyone else sees it
            // anonymised - the same value always becomes the same User 0001, so the findings still line up (28 Nov 2026)
            var personal = session.IsOrgAdmin ? [] : (await db.QueryAsync<string>("""
                select distinct r.Name from {S}.Playbooks_Rules r
                join   {S}.Playbooks_AnswerData d on d.Playbooks_AnswerDataID = r.Playbooks_AnswerDataID
                join   {S}.Portal_Playbooks p on p.PlaybooksID = r.PlaybooksID
                where  r.IsPersonalData = 1 and d.DataSetKind = @k
                """, new { k = set.FileKind })).Select(DataUploader.MatchName).ToHashSet();
            var aliases = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            http.Response.ContentType = "text/csv; charset=utf-8";
            var name = processed ? $"{Path.GetFileNameWithoutExtension(file)}_processed" : $"{set.ReportType}_data_store";
            name = Regex.Replace(name, @"[^A-Za-z0-9 _.\-]", "_");
            http.Response.Headers.ContentDisposition = $"attachment; filename=\"{name}_{DateTime.Now:yyyyMMdd_HHmm}.csv\"";
            await using var w = new StreamWriter(http.Response.Body, new UTF8Encoding(true), 1 << 16);   // with the BOM, so Excel reads it as UTF-8
            await db.StreamAsync($"select * from {{S}}.[{table}]" + (processed ? " where [File] = @f order by [Row]" : ""), processed ? new { f = file } : null, async r =>
            {
                await w.WriteLineAsync(string.Join(",", Enumerable.Range(0, r.FieldCount).Select(i => Csv(r.GetName(i)))));
                var masked = Enumerable.Range(0, r.FieldCount).Where(i => personal.Contains(DataUploader.MatchName(r.GetName(i)))).ToArray();
                var values = new object[r.FieldCount];
                while (await r.ReadAsync(http.RequestAborted))
                {
                    r.GetValues(values);
                    foreach (var i in masked)
                        if (values[i] is string v && v.Length > 0)
                            values[i] = aliases.TryGetValue(v, out var a) ? a : aliases[v] = $"User {aliases.Count + 1:0000}";
                    await w.WriteLineAsync(string.Join(",", values.Select(Cell)));
                }
            });
            await w.FlushAsync();
            return Results.Empty;
        });
        return app;
    }

    private static string Cell(object v) => v switch
    {
        DBNull or null => "",
        DateTime d => d.TimeOfDay == TimeSpan.Zero ? d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) : d.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture),
        DateOnly d => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        IFormattable f => Csv(f.ToString(null, CultureInfo.InvariantCulture)),
        _ => Csv(v.ToString() ?? "")
    };

    private static string Csv(string s) =>
        s.IndexOfAny([',', '"', '\n', '\r']) >= 0 ? "\"" + s.Replace("\"", "\"\"") + "\"" : s;
}
