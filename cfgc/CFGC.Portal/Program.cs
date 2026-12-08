using Rtisan.Shared.DataImport;
using Microsoft.AspNetCore.DataProtection;
using CFGC.Portal.Components;
using CFGC.Portal.Data;
using CFGC.Portal.Services;
using MudBlazor.Services;

var builder = WebApplication.CreateBuilder(RtisanShared.BuilderOptions(args)).UseRtisanHosting();   // Windows service + server connection file (Rtisan.Shared)

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddMudServices();

builder.Services.Configure<PortalOptions>(builder.Configuration.GetSection("Portal"));
builder.Services.AddSingleton<AceConnections>();
builder.Services.AddRtisanShared<AceConnections>(p =>
{
    p.Name = "CFGC";
    p.CommunityName = "Cash for Growth Club";
    p.DefaultSchema = "CFG";
    p.TokenCookie = AccountService.TokenCookie;      // the session cookies, for shared endpoints outside a circuit (support pictures)
    p.SchemaCookie = AccountService.SchemaCookie;
    p.IsOwnSchema = s => s == "CFG" || s.StartsWith("CFG_", StringComparison.Ordinal);   // another product's cookie is ignored
    p.UploadComponent = typeof(Rtisan.Shared.DataImport.Components.WorkbookUpload);          // a workbook's upload: into the Data Harvester
});
builder.Services.AddScoped<AccountService>();

builder.Services.Configure<DocumentStoreOptions>(builder.Configuration.GetSection("Documents"));
builder.Services.AddSingleton<IDocumentStore, LocalDocumentStore>();
builder.Services.AddRtisanDataImport(builder.Configuration);   // a client data file into the Data Harvester (CFG.Data_Upload); uploads (FileStorage)
System.Text.Encoding.RegisterProvider(System.Text.CodePagesEncodingProvider.Instance);   // code page 850, as BULK INSERT read the files
builder.Services.AddSingleton<LogoStore>();

// app setting secrets (and antiforgery) are encrypted with keys kept outside the app and the repo, in the user's
// profile (not AppData, which the Claude desktop app virtualises), protected with Windows DPAPI
builder.Services.AddDataProtection()
    .SetApplicationName("CFGC.Portal")
    .PersistKeysToFileSystem(new DirectoryInfo(builder.Configuration["DataProtection:KeysFolder"]
        ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "CFGC", "keys")))
    .ProtectKeysWithDpapi();
builder.Services.AddSingleton<AppSecrets>();

builder.Services.Configure<WorkerOptions>(builder.Configuration.GetSection("Worker"));
builder.Services.AddHostedService<TaskQueueWorker>();

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
    app.UseHsts();
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);
app.UseHttpsRedirection();
app.UseRtisanPublicHosts();                          // JERLS.<Public:HostSuffix>/ -> that organisation's public page (Rtisan.Shared)

app.UseAntiforgery();

app.MapStaticAssets();
app.MapRtisanShared();                                // shared endpoints: support pictures
app.MapDataStoreExport();                             // CFGC: a data store as CSV, to check the loaded data by hand
// organisation logos (shown in the header, so not secret); only names LogoStore made are served
app.MapGet(LogoStore.UrlPrefix + "{name}", (string name, LogoStore logos) =>
    logos.Find(name) is { } logo ? Results.File(logo.Path, logo.ContentType) : Results.NotFound());
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode()
    .AddAdditionalAssemblies(RtisanShared.Assembly);

app.Run();
