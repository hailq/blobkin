namespace Blobkin.Core;

/// <summary>The link that opens one session in its app, instead of only the app.</summary>
public static class Doorway
{
    /// <summary>Null when there is no such link. Then the app itself has to do. That is also so for the Claude app: how it
    /// stores its sessions on Windows is not known, and Blobkin does not guess.</summary>
    public static string? Link(Session s) =>
        // Documented by OpenAI: codex://threads/<thread id>
        s.Place == Place.CodexApp && Guid.TryParseExact(s.Id, "D", out _) ? $"codex://threads/{s.Id}" : null;
}
