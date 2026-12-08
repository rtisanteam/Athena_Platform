using System.Reflection;
using Microsoft.AspNetCore.Builder;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Hosting.WindowsServices;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Options;
using Rtisan.Shared.Support;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared;

/// <summary>Adds the shared screens and plumbing to a portal.
/// <code>
/// builder.Services.AddSingleton&lt;AceConnections&gt;();
/// builder.Services.AddRtisanShared&lt;AceConnections&gt;(p => { p.Name = "QwikWins"; p.CommunityName = "QwikWins"; p.DefaultSchema = "QWS"; });
/// ...
/// app.MapRazorComponents&lt;App&gt;().AddInteractiveServerRenderMode().AddAdditionalAssemblies(RtisanShared.Assembly);
/// </code>
/// and in Routes.razor: <c>AdditionalAssemblies="new[] { Rtisan.Shared.RtisanShared.Assembly }"</c>.</summary>
public static class RtisanShared
{
    /// <summary>The assembly holding the shared pages (Store, Library, Workbooks, the playbook record), for routing.</summary>
    public static Assembly Assembly => typeof(RtisanShared).Assembly;

    /// <summary>Builder options for every portal: when started as a Windows service (on the server), the content root
    /// is the program's folder (a service starts in System32), so appsettings, App_Data and logos are found.
    /// <code>var builder = WebApplication.CreateBuilder(RtisanShared.BuilderOptions(args)).UseRtisanHosting();</code></summary>
    public static WebApplicationOptions BuilderOptions(string[] args) => new()
    {
        Args = args,
        ContentRootPath = WindowsServiceHelpers.IsWindowsService() ? AppContext.BaseDirectory : null,
    };

    /// <summary>Server hosting, the same for every portal:
    /// - runs as a Windows service when the service manager starts it (no effect otherwise, e.g. dotnet run);
    /// - reads the database connection from appsettings.Connection.json in the program's folder when present. That file
    ///   is written on the server by set-connection.ps1 (never in the repo, never published), locked to administrators
    ///   and the portal's own service account, and is kept when a new version is installed.</summary>
    public static WebApplicationBuilder UseRtisanHosting(this WebApplicationBuilder builder)
    {
        builder.Services.AddWindowsService();
        builder.Configuration.AddJsonFile(Path.Combine(builder.Environment.ContentRootPath, "appsettings.Connection.json"),
                                          optional: true, reloadOnChange: false);
        return builder;
    }

    public static IServiceCollection AddRtisanShared<TConnections>(this IServiceCollection services, Action<PortalProduct> product)
        where TConnections : class, IPortalConnections
    {
        services.Configure(product);
        services.AddSingleton<IPortalConnections>(sp => sp.GetRequiredService<TConnections>());
        services.AddScoped<UserSession>();
        services.AddScoped<LayoutState>();
        services.AddScoped<AceDb>();
        services.AddSingleton<SupportFiles>();
        services.AddScoped<Public.PublicService>();
        return services;
    }

    /// <summary>An organisation's public page by its own web address (Rab, 5 Dec 2026): with the setting
    /// <c>Public:HostSuffix</c> (e.g. <c>portal.qwikwins.co.uk</c>), a visitor to <c>JERLS.portal.qwikwins.co.uk/</c> who
    /// is not signed in is sent to <c>/welcome/JERLS</c>. It needs a wildcard DNS entry and certificate for the suffix.
    /// Without the setting it does nothing. <code>app.UseRtisanPublicHosts();</code> (before the endpoints).</summary>
    public static WebApplication UseRtisanPublicHosts(this WebApplication app)
    {
        var suffix = app.Configuration["Public:HostSuffix"]?.Trim().TrimStart('.').ToLowerInvariant();
        if (string.IsNullOrEmpty(suffix)) return app;
        var product = app.Services.GetRequiredService<IOptions<PortalProduct>>().Value;
        app.Use(async (http, next) =>
        {
            var host = http.Request.Host.Host.ToLowerInvariant();
            if (http.Request.Path == "/" && host.EndsWith("." + suffix, StringComparison.Ordinal)
                && http.Request.Cookies[product.TokenCookie] is null)
            {
                var label = host[..^(suffix.Length + 1)];
                if (label.Length is >= 3 and <= 20 && !label.Contains('.') && label.All(c => char.IsAsciiLetterOrDigit(c) || c == '-'))
                {
                    http.Response.Redirect("/welcome/" + label.ToUpperInvariant());
                    return;
                }
            }
            await next();
        });
        return app;
    }

    /// <summary>The shared endpoints that are not pages: the pictures in support messages (/support-file/{name}).
    /// A picture is served only to someone signed in to this portal who can see a message linking to it.
    /// <code>app.MapRtisanShared();</code> (after MapStaticAssets).</summary>
    public static WebApplication MapRtisanShared(this WebApplication app)
    {
        app.MapGet(SupportFiles.UrlPrefix + "{name}", async (string name, HttpContext http, SupportFiles files, IServiceProvider services) =>
        {
            var path = files.PathFor(name);
            if (path is null) return Results.NotFound();
            var product = services.GetRequiredService<IOptions<PortalProduct>>().Value;
            await using var scope = services.CreateAsyncScope();
            var session = scope.ServiceProvider.GetRequiredService<UserSession>();
            session.Start(http.Request.Cookies[product.TokenCookie], http.Request.Cookies[product.SchemaCookie]);
            try
            {
                var db = scope.ServiceProvider.GetRequiredService<AceDb>();
                var linked = await db.CountAsync("select count(*) from {S}.Portal_Support_Messages where Body like @p",
                                                 new { p = "%" + SupportFiles.UrlPrefix + name + "%" });
                if (linked == 0) return Results.NotFound();
            }
            catch (SessionExpiredException) { return Results.Unauthorized(); }
            http.Response.Headers.CacheControl = "private, max-age=86400";
            return Results.File(path, SupportFiles.ContentTypeFor(name));
        });
        return app;
    }
}
