using Microsoft.AspNetCore.Components;
using Microsoft.Extensions.Options;
using MudBlazor;

namespace Rtisan.Shared.Platform;

/// <summary>Base for portal pages: database access, the session, messages, and one way of handling errors.</summary>
public abstract class AcePage : ComponentBase
{
    [Inject] protected AceDb Db { get; set; } = default!;
    [Inject] protected UserSession Session { get; set; } = default!;
    [Inject] protected ISnackbar Snackbar { get; set; } = default!;
    [Inject] protected NavigationManager Nav { get; set; } = default!;
    [Inject] private IOptions<PortalProduct> ProductOptions { get; set; } = default!;

    /// <summary>Which product this portal is (name, community, schema), for the few words that differ.</summary>
    protected PortalProduct Product => ProductOptions.Value;

    protected bool Loading { get; set; } = true;

    /// <summary>Run database work; a message from the database is shown to the user, an ended session goes to sign-in.</summary>
    protected async Task<bool> TryAsync(Func<Task> work, string? success = null)
    {
        try
        {
            await work();
            if (success is not null) Snackbar.Add(success, Severity.Success);
            return true;
        }
        catch (AceUserException e)
        {
            Snackbar.Add(e.Message, Severity.Warning);
            return false;
        }
        catch (SessionExpiredException)
        {
            Nav.NavigateTo("/account/signin?expired=1", forceLoad: true);
            return false;
        }
        catch (Microsoft.Data.SqlClient.SqlException e)
        {
            // e.g. a timeout or a deadlock while a long import or check runs: say so, instead of the page stopping
            Snackbar.Add($"The database did not finish that ({(e.Number is -2 ? "it took too long" : e.Number is 1205 ? "it was busy with another step" : e.Message)}). Try again in a moment.", Severity.Error);
            return false;
        }
    }

    /// <summary>The page's first load, with the loading indicator.</summary>
    protected async Task LoadAsync(Func<Task> work)
    {
        Loading = true;
        await TryAsync(work);
        Loading = false;
    }
}
