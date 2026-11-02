using AthenaCE.Portal.Components;
using AthenaCE.Portal.Data;
using AthenaCE.Portal.Services;
using MudBlazor.Services;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

builder.Services.AddMudServices();

builder.Services.Configure<PortalOptions>(builder.Configuration.GetSection("Portal"));
builder.Services.AddSingleton<AceConnections>();
builder.Services.AddScoped<UserSession>();
builder.Services.AddScoped<LayoutState>();
builder.Services.AddScoped<AceDb>();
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

app.UseAntiforgery();

app.MapStaticAssets();
// organisation logos (shown in the header, so not secret); only names LogoStore made are served
app.MapGet(LogoStore.UrlPrefix + "{name}", (string name, LogoStore logos) =>
    logos.Find(name) is { } logo ? Results.File(logo.Path, logo.ContentType) : Results.NotFound());
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();

app.Run();
