using System.Data;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CFGC.Portal.Data;

public sealed class SignInResult
{
    public string? SessionToken { get; set; }
    public string? Stage { get; set; }
    public string? UserName { get; set; }
    public string? Organisation { get; set; }
}

public sealed class TwoFactorCode
{
    public string? Email { get; set; }
    public string? Code { get; set; }
    public DateTime? ExpiresAt { get; set; }
}

/// <summary>The sign-in steps, used by the (non-interactive) account pages, which own the session cookie.</summary>
public sealed class AccountService(AceConnections connections)
{
    public const string TokenCookie = "cfgc_session";
    public const string SchemaCookie = "cfgc_schema";

    /// <summary>Step 0: which schema holds this company code. Null = unknown code.</summary>
    public Task<string?> ResolveSchemaAsync(string companyCode) =>
        RunAsync(connections.DirectorySchema, async c =>
        {
            var row = await c.QueryFirstOrDefaultAsync<(string LoginCode, string Organisation, string SchemaName)>(
                $"[{connections.DirectorySchema}].Directory_Resolve", new { inCode = companyCode.Trim() }, commandType: CommandType.StoredProcedure);
            return row.SchemaName is null ? null : AceConnections.CheckProductSchema(row.SchemaName);
        });

    public Task<SignInResult?> SignInAsync(string schema, string companyCode, string userId, string password, string? clientInfo) =>
        RunAsync(schema, c => c.QueryFirstOrDefaultAsync<SignInResult>($"[{schema}].Session_SignIn",
            new { inOrg = companyCode.Trim(), inLoginAccount = userId.Trim(), inPassword = password, inClientInfo = clientInfo },
            commandType: CommandType.StoredProcedure));

    public Task<TwoFactorCode?> StartTwoFactorAsync(string schema, string token) =>
        RunAsync(schema, c => c.QueryFirstOrDefaultAsync<TwoFactorCode>($"[{schema}].Session_Start2FA", new { inToken = token },
            commandType: CommandType.StoredProcedure));

    public Task<string?> VerifyTwoFactorAsync(string schema, string token, string code) =>
        RunAsync(schema, c => c.QueryFirstOrDefaultAsync<string>($"[{schema}].Session_Verify2FA", new { inToken = token, inCode = code.Trim() },
            commandType: CommandType.StoredProcedure));

    public Task<string?> SetPasswordAsync(string schema, string token, string newPassword, string? currentPassword) =>
        RunAsync(schema, c => c.QueryFirstOrDefaultAsync<string>($"[{schema}].Session_SetPassword",
            new { inToken = token, inNewPassword = newPassword, inCurrentPassword = string.IsNullOrEmpty(currentPassword) ? null : currentPassword },
            commandType: CommandType.StoredProcedure));

    public Task EndAsync(string schema, string token) =>
        RunAsync(schema, c => c.ExecuteAsync($"[{schema}].Session_End", new { inToken = token }, commandType: CommandType.StoredProcedure));

    private async Task<T> RunAsync<T>(string schema, Func<SqlConnection, Task<T>> work)
    {
        AceConnections.CheckSchema(schema);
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

    /// <summary>Where each sign-in stage continues.</summary>
    public static string PageFor(string? stage) => stage switch
    {
        "TwoFactor" => "/account/two-factor",
        "ChangePassword" => "/account/password",
        "Active" => "/",
        _ => "/account/signin"
    };
}
