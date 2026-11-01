using AthenaCE.Portal.Data;
using Microsoft.AspNetCore.Components;
using Microsoft.AspNetCore.Components.Rendering;
using Microsoft.AspNetCore.Components.Web;

namespace AthenaCE.Portal.Components.Layout;

/// <summary>Catches errors a page did not handle: an ended session goes back to sign-in; anything else shows a message
/// with a "Try again" button instead of breaking the whole portal.</summary>
public sealed class AppErrorBoundary : ErrorBoundary
{
    [Inject] private NavigationManager Nav { get; set; } = default!;
    [Inject] private ILogger<AppErrorBoundary> Log { get; set; } = default!;

    protected override Task OnErrorAsync(Exception exception)
    {
        if (exception is SessionExpiredException)
            Nav.NavigateTo("/account/signin?expired=1", forceLoad: true);
        else if (exception is not AceUserException)
            Log.LogError(exception, "Unhandled error on {Uri}", Nav.Uri);
        return Task.CompletedTask;
    }

    protected override void BuildRenderTree(RenderTreeBuilder builder)
    {
        if (CurrentException is null)
        {
            builder.AddContent(0, ChildContent);
            return;
        }
        var message = CurrentException is AceUserException ? CurrentException.Message
                    : "Something went wrong on this screen. It has been logged.";
        builder.OpenElement(1, "div");
        builder.AddAttribute(2, "class", "ace-error");
        builder.OpenElement(3, "p");
        builder.AddContent(4, message);
        builder.CloseElement();
        builder.OpenElement(5, "button");
        builder.AddAttribute(6, "class", "ace-error-retry");
        builder.AddAttribute(7, "onclick", EventCallback.Factory.Create<MouseEventArgs>(this, Recover));
        builder.AddContent(8, "Try again");
        builder.CloseElement();
        builder.CloseElement();
    }
}
