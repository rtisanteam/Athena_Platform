namespace Rtisan.Shared.Platform;

/// <summary>Lets a page ask the layout for "focus mode": a record open full screen, with the sidebar hidden so nothing
/// else can be picked until the user goes Back (view) or Saves / Cancels (edit).</summary>
public sealed class LayoutState
{
    public bool Focus { get; private set; }
    public event Action? Changed;

    /// <summary>Raised when the session's organisation or identity changed (e.g. switching organisation), so the
    /// header reloads.</summary>
    public event Func<Task>? HeaderStale;

    public Task RefreshHeaderAsync() => HeaderStale?.Invoke() ?? Task.CompletedTask;

    public void SetFocus(bool focus)
    {
        if (Focus == focus) return;
        Focus = focus;
        Changed?.Invoke();
    }
}
