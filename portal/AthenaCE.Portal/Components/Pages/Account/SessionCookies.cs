using AthenaCE.Portal.Data;

namespace AthenaCE.Portal.Components.Pages.Account;

/// <summary>The session token and schema live in HttpOnly cookies: page scripts cannot read them.</summary>
public static class SessionCookies
{
    public static (string? Token, string? Schema) Read(HttpContext http) =>
        (http.Request.Cookies[AccountService.TokenCookie], http.Request.Cookies[AccountService.SchemaCookie]);

    public static void Write(HttpContext http, string token, string schema)
    {
        var options = Options(http);
        http.Response.Cookies.Append(AccountService.TokenCookie, token, options);
        http.Response.Cookies.Append(AccountService.SchemaCookie, schema, options);
    }

    public static void Clear(HttpContext http)
    {
        http.Response.Cookies.Delete(AccountService.TokenCookie, Options(http));
        http.Response.Cookies.Delete(AccountService.SchemaCookie, Options(http));
    }

    private static CookieOptions Options(HttpContext http) => new()
    {
        HttpOnly = true,
        Secure = http.Request.IsHttps,
        SameSite = SameSiteMode.Strict,
        Path = "/",
        IsEssential = true
    };
}
