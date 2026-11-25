using System.Reflection;
using Microsoft.AspNetCore.Builder;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Hosting.WindowsServices;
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
        return services;
    }
}
