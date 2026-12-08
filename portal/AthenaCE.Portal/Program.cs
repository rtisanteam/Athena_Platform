using Rtisan.Shared.DataImport;
using AthenaCE.Portal.Components;
using AthenaCE.Portal.Data;
using AthenaCE.Portal.Services;
using MudBlazor.Services;

var builder = WebApplication.CreateBuilder(RtisanShared.BuilderOptions(args)).UseRtisanHosting();   // Windows service + server connection file (Rtisan.Shared)

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddMudServices();

builder.Services.Configure<PortalOptions>(builder.Configuration.GetSection("Portal"));
builder.Services.AddSingleton<AceConnections>();
builder.Services.AddRtisanShared<AceConnections>(p =>
{
    p.Name = "Athena-CE";
    p.CommunityName = "Athena-CE";
    p.DefaultSchema = "ACE";       // premium clients have schemas of their own (ACE_RVER ...), so any valid schema name is accepted
    p.TokenCookie = AccountService.TokenCookie;      // the session cookies, for shared endpoints outside a circuit (support pictures)
    p.SchemaCookie = AccountService.SchemaCookie;
    p.UploadComponent = typeof(Rtisan.Shared.DataImport.Components.WorkbookUpload);   // a system report: column map, checks, load, processed data (ACE.Data_Upload)
    p.DefaultFileKind = null;                       // an Upload item with no kind of file is a document (a policy), kept as it is
});
builder.Services.AddRtisanDataImport(builder.Configuration);   // the data import (as CFGC's) and uploads (FileStorage)
builder.Services.AddScoped<AccountService>();

builder.Services.Configure<DocumentStoreOptions>(builder.Configuration.GetSection("Documents"));
builder.Services.AddSingleton<IDocumentStore, LocalDocumentStore>();
builder.Services.AddSingleton<LogoStore>();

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
// organisation logos (shown in the header, so not secret); only names LogoStore made are served
app.MapGet(LogoStore.UrlPrefix + "{name}", (string name, LogoStore logos) =>
    logos.Find(name) is { } logo ? Results.File(logo.Path, logo.ContentType) : Results.NotFound());
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode()
    .AddAdditionalAssemblies(RtisanShared.Assembly);

app.MapDataStoreExport();                             // a data set as CSV, and documents kept on workbook answers
app.Run();
