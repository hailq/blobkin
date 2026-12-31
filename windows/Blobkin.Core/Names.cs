using System.Text.RegularExpressions;

namespace Blobkin.Core;

public static partial class Names
{
    [GeneratedRegex(@"^.*/scratch-[^/]+(?=/|$)", RegexOptions.Singleline)]
    private static partial Regex Scratch();

    /// <summary>"C:\a\b" to "C:/a/b". Other paths stay as they are, because elsewhere a name may contain a backslash.</summary>
    internal static string Slashes(string path)
    {
        if (path.StartsWith(@"\\?\", StringComparison.Ordinal)) path = path[4..]; // the long form of a path, which Codex may write
        var windows = path.StartsWith(@"\\", StringComparison.Ordinal) || (path.Length >= 2 && char.IsAsciiLetter(path[0]) && path[1] == ':');
        return windows ? path.Replace('\\', '/') : path;
    }

    /// <summary>A folder's display name, without worktrees or the Claude app's own scratch folders.</summary>
    public static string Project(string? cwd, string? home = null)
    {
        if (string.IsNullOrEmpty(cwd)) return "Unknown";
        var path = Slashes(cwd);
        home = Slashes(home ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)).TrimEnd('/');
        var root = path.Split("/.claude/worktrees/")[0];
        if (Scratch().Match(path) is { Success: true } m) root = m.Value;
        if (path.Contains("/scratch-workspaces/", StringComparison.Ordinal)) return $"No folder ({root[Math.Max(0, root.Length - 4)..]})";
        root = root.TrimEnd('/');
        // Windows does not care about capital letters in paths.
        if (home.Length > 0 && root.Equals(home, home.Contains(':') ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal)) return "Home";
        var name = root[(root.LastIndexOf('/') + 1)..];
        return name.Length == 0 ? "Unknown" : name;
    }
}
