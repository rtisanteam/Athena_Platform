using AthenaCE.Portal.Data;
using Microsoft.AspNetCore.Components;
using MudBlazor;

namespace AthenaCE.Portal.Components.Shared;

/// <summary>Base for portal pages: database access, the session, messages, and one way of handling errors.</summary>
public abstract class AcePage : ComponentBase
{
    [Inject] protected AceDb Db { get; set; } = default!;
    [Inject] protected UserSession Session { get; set; } = default!;
    [Inject] protected ISnackbar Snackbar { get; set; } = default!;
    [Inject] protected NavigationManager Nav { get; set; } = default!;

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
    }

    /// <summary>The page's first load, with the loading indicator.</summary>
    protected async Task LoadAsync(Func<Task> work)
    {
        Loading = true;
        await TryAsync(work);
        Loading = false;
    }
}
