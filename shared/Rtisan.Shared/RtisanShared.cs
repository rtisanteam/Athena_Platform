using System.Reflection;
using Microsoft.Extensions.DependencyInjection;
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
