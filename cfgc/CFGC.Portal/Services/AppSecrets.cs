using System.Text;
using Microsoft.AspNetCore.DataProtection;

namespace CFGC.Portal.Services;

/// <summary>Encrypts app setting secrets (passwords, client secrets) before they are saved, and decrypts them when the
/// app needs one (e.g. to sign in to SharePoint). The keys live in %USERPROFILE%\CFGC\keys, protected with Windows
/// DPAPI, so the database only ever holds the encrypted bytes and a secret is never shown back in the portal.</summary>
public sealed class AppSecrets(IDataProtectionProvider provider)
{
    private readonly IDataProtector protector = provider.CreateProtector("CFGC.AppSettings.Secret.v1");

    public byte[] Protect(string secret) => protector.Protect(Encoding.UTF8.GetBytes(secret));

    public string Unprotect(byte[] protectedSecret) => Encoding.UTF8.GetString(protector.Unprotect(protectedSecret));
}
