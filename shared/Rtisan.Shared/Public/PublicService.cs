using System.Data;
using Dapper;
using Microsoft.AspNetCore.Http;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Options;
using Rtisan.Shared.Platform;

namespace Rtisan.Shared.Public;

/// <summary>A public page as a visitor sees it (Public_Visit PAGE).</summary>
public sealed class PublicPage
{
    public string PublicCode { get; set; } = "";
    public string Organisation { get; set; } = "";
    public string? LogoPath { get; set; }
    public string Title { get; set; } = "";
    public string? Welcome { get; set; }
    public string? ContactName { get; set; }
    public string? ContactEmail { get; set; }
    public string? ContactPhone { get; set; }
    public string? Website { get; set; }
    public bool FeedbackOn { get; set; }
    public bool RegisterOn { get; set; }
    public string? JoinOrganisation { get; set; }
    public string? CompanyCode { get; set; }
    public string? Quote { get; set; }
    public string? QuoteBy { get; set; }
}

/// <summary>A group's introduction on a public page (Public_Visit GROUPS).</summary>
public sealed class PublicGroup
{
    public string GroupName { get; set; } = "";
    public string? Intro { get; set; }
}

/// <summary>A workbook a public page offers (Public_Visit OFFERS).</summary>
public sealed class PublicOffer
{
    public string PlaybooksID { get; set; } = "";
    public string? OfferedBy { get; set; }
    public string Name { get; set; } = "";
    public string? Summary { get; set; }
    public string PlaybookKind { get; set; } = "Form";
    public string Availability { get; set; } = "Available";
    public bool IsFree { get; set; }
    public decimal? Price { get; set; }
    public string Currency { get; set; } = "GBP";
    public int Questions { get; set; }
    /// <summary>The group it shows in on the page (empty: More).</summary>
    public string? GroupName { get; set; }

    public bool CanStart => Availability == "Available";
    /// <summary>Free, £25.00, or Cost TBC.</summary>
    public string PriceText => IsFree ? "Free" : Price is { } p ? (Currency == "GBP" ? "£" : Currency + " ") + p.ToString("0.00") : "Cost TBC";
    public string AvailabilityText => Availability switch { "ComingSoon" => "Coming soon", "Closed" => "Closed", _ => "Available now" };
}

/// <summary>What a visitor who is not signed in can do on an organisation's public page (Rab, 5 Dec 2026,
/// docs/public-offer-design.md): read it, register, prove their email with a code and sign in. Each call runs
/// Public_Visit (Security_Permissions: Public) or the sign-in procedures on a connection of its own: no session needed.
/// Registering reuses account set-up (Session_BeginSetup: a code, then a password of their choosing), so no password
/// passes through anything new.</summary>
public sealed class PublicService(IPortalConnections connections, IOptions<PortalProduct> product)
{
    private string Schema => SchemaName.Check(product.Value.DefaultSchema);

    public Task<PublicPage?> PageAsync(string code) =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<PublicPage>($"[{Schema}].Public_Visit", new { inCmd = "PAGE", inCode = code }, commandType: CommandType.StoredProcedure));

    public Task<List<PublicOffer>> OffersAsync(string code) =>
        RunAsync(async c => (await c.QueryAsync<PublicOffer>($"[{Schema}].Public_Visit", new { inCmd = "OFFERS", inCode = code }, commandType: CommandType.StoredProcedure)).ToList());

    public Task<List<PublicGroup>> GroupsAsync(string code) =>
        RunAsync(async c => (await c.QueryAsync<PublicGroup>($"[{Schema}].Public_Visit", new { inCmd = "GROUPS", inCode = code }, commandType: CommandType.StoredProcedure)).ToList());

    public Task FeedbackAsync(string code, string? name, string? email, string message, string? from) =>
        RunAsync(c => c.ExecuteAsync($"[{Schema}].Public_Visit",
            new { inCmd = "FEEDBACK", inCode = code, inName = name, inEmail = email, inMessage = message, inFrom = from }, commandType: CommandType.StoredProcedure));

    /// <summary>Registers the visitor (a member with no password yet) and starts account set-up: the returned token is a
    /// session waiting for the code (stage TwoFactor).</summary>
    public Task<string> RegisterAsync(string code, string first, string last, string email, bool consent, string? from, string? clientInfo) =>
        RunAsync(async c =>
        {
            var acc = await c.QueryFirstOrDefaultAsync<(string CompanyCode, string LoginAccount)>($"[{Schema}].Public_Visit",
                new { inCmd = "REGISTER", inCode = code, inFirstName = first, inLastName = last, inEmail = email, inConsent = consent, inFrom = from },
                commandType: CommandType.StoredProcedure);
            if (acc.LoginAccount is null) throw new AceUserException("The registration did not complete. Please try again.");
            var setup = await c.QueryFirstOrDefaultAsync<(string SessionToken, string Stage)>($"[{Schema}].Session_BeginSetup",
                new { inOrg = acc.CompanyCode, inLoginAccount = acc.LoginAccount, inClientInfo = clientInfo }, commandType: CommandType.StoredProcedure);
            return setup.SessionToken ?? throw new AceUserException("The registration did not complete. Please try again.");
        });

    /// <summary>A new code for the session waiting for one (it lasts 10 minutes): the email it is for, and the code itself
    /// (shown on the screen until email is set up).</summary>
    public Task<(string? Email, string? Code)> StartCodeAsync(string token) =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<(string? Email, string? Code)>($"[{Schema}].Session_Start2FA", new { inToken = token }, commandType: CommandType.StoredProcedure));

    /// <summary>Checks the code: the next stage (ChangePassword for someone who has just registered).</summary>
    public Task<string?> VerifyCodeAsync(string token, string code) =>
        RunAsync(c => c.QueryFirstOrDefaultAsync<string?>($"[{Schema}].Session_Verify2FA", new { inToken = token, inCode = code.Trim() }, commandType: CommandType.StoredProcedure));

    /// <summary>Signs in with an email address and password: the email is looked up in the organisation people join from
    /// this page; anything that does not match fails in the same words.</summary>
    public Task<(string Token, string Stage)> SignInAsync(string code, string email, string password, string? clientInfo) =>
        RunAsync(async c =>
        {
            var acc = await c.QueryFirstOrDefaultAsync<(string CompanyCode, string LoginAccount)>($"[{Schema}].Public_Visit",
                new { inCmd = "ACCOUNT", inCode = code, inEmail = email }, commandType: CommandType.StoredProcedure);
            if (acc.LoginAccount is null) throw new AceUserException("Sign-in failed.");
            var r = await c.QueryFirstOrDefaultAsync<(string SessionToken, string Stage)>($"[{Schema}].Session_SignIn",
                new { inOrg = acc.CompanyCode, inLoginAccount = acc.LoginAccount, inPassword = password, inClientInfo = clientInfo },
                commandType: CommandType.StoredProcedure);
            return r.SessionToken is null ? throw new AceUserException("Sign-in failed.") : (r.SessionToken, r.Stage);
        });

    /// <summary>The session cookies, as the portal's own sign-in writes them (HttpOnly, the portal's names).</summary>
    public void WriteCookies(HttpContext http, string token)
    {
        var o = new CookieOptions { HttpOnly = true, Secure = http.Request.IsHttps, SameSite = SameSiteMode.Strict, Path = "/", IsEssential = true };
        http.Response.Cookies.Append(product.Value.TokenCookie, token, o);
        http.Response.Cookies.Append(product.Value.SchemaCookie, Schema, o);
    }

    public string? Token(HttpContext http) => http.Request.Cookies[product.Value.TokenCookie];

    /// <summary>Where each sign-in stage continues (the portals' account pages).</summary>
    public static string PageFor(string? stage) => stage switch
    {
        "TwoFactor" => "/account/two-factor",
        "ChangePassword" => "/account/password",
        "Active" => "/",
        _ => "/account/signin"
    };

    public static string ClientInfo(HttpContext http)
    {
        var s = $"{http.Connection.RemoteIpAddress}; {http.Request.Headers.UserAgent}";
        return s[..Math.Min(200, s.Length)];
    }

    public static string? Address(HttpContext http) => http.Connection.RemoteIpAddress?.ToString();

    private async Task<T> RunAsync<T>(Func<SqlConnection, Task<T>> work)
    {
        try
        {
            await using var c = new SqlConnection(connections.Portal);
            await c.OpenAsync();
            return await work(c);
        }
        catch (SqlException e) when (e.Number == 50000)
        {
            throw new AceUserException(e.Message);
        }
    }
}
