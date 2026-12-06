namespace Metra.Api.Infrastructure;

/// <summary>
/// Shared rules for the server-side Supabase base URL.
/// Production and any non-local host must use HTTPS.
/// HTTP is permitted only for loopback so <c>supabase start</c> on the workstation can be used without Render or cloud linking.
/// </summary>
public static class SupabaseEndpointRules
{
    public static bool IsAllowedBaseUrl(string? url)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri))
            return false;

        if (uri.Scheme == Uri.UriSchemeHttps)
            return true;

        // Local Supabase CLI serves Auth/PostgREST on http://127.0.0.1:54321
        return uri.Scheme == Uri.UriSchemeHttp && uri.IsLoopback;
    }
}
