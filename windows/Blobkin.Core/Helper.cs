using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Blobkin.Core;

/// <summary>Adds Blobkin's helper to Claude Code's settings and takes it out again. Only ever called from a button or switch in the window.</summary>
public sealed partial class Helper(Places places, string? home = null)
{
    public enum Trouble { Settings, Changed, Missing }
    public sealed class Problem(Trouble what) : Exception(what.ToString()) { public Trouble What => what; }

    public static string File { get; } = OperatingSystem.IsWindows() ? "blobkin-helper.exe" : "blobkin-helper";
    string Folder(string name) => Path.Combine(places.Own, name);
    string Program => Path.Combine(places.Own, "bin", File);

    /// <summary>Claude Code has been used on this computer.</summary>
    public bool Possible => Directory.Exists(Path.GetDirectoryName(places.Settings));
    public bool IsOn => places.HelperIsOn;

    /// <summary>The helper has written something since it was added.</summary>
    public bool Heard
    {
        get { try { return Directory.EnumerateFiles(Folder("events")).Any(); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; } }
    }

    /// <summary>Someone's own status line is too special to share, so Claude's limits stay unknown.</summary>
    public bool NoLimits
    {
        get
        {
            if (Files.Contents(places.Settings) is not { } data) return false;
            using var parsed = Json.Parse(data);
            JsonElement? all = parsed?.RootElement;
            return all.Object("statusLine").Text("command") is not { } c || !(Same(c, Own) || Same(c, Before, start: true) || Cockpit(c));
        }
    }

    public void Add(string source)
    {
        try { Copy(source); Edit(true); }
        catch (Exception e) when (e is Problem or IOException or UnauthorizedAccessException)
        {
            if (!IsOn) Clear();
            throw e as Problem ?? new Problem(Trouble.Settings);
        }
    }

    public void Remove()
    {
        try { Edit(false); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new Problem(Trouble.Settings); }
        Clear();
    }

    /// <summary>After an update of Blobkin: the same helper in its new version. Leaves the settings alone.</summary>
    public void Update(string source)
    {
        try { if (IsOn && Files.Contents(source) is { } fresh && !(Files.Contents(Program) is { } now && now.AsSpan().SequenceEqual(fresh))) Copy(source); }
        catch (Exception e) when (e is Problem or IOException or UnauthorizedAccessException) { } // the old one goes on working
    }

    /// <summary>A copy outside the app, so moving or deleting Blobkin never leaves Claude Code calling a program that is gone.</summary>
    void Copy(string source)
    {
        var data = Files.Contents(source) ?? throw new Problem(Trouble.Missing);
        foreach (var d in new[] { "bin", "events", "status" }) Directory.CreateDirectory(Folder(d));
        // Windows lets nobody overwrite a program while it runs, but it can be moved aside.
        foreach (var old in Directory.GetFiles(Folder("bin"), "*.old")) Try(() => System.IO.File.Delete(old));
        var fresh = Program + ".new";
        System.IO.File.WriteAllBytes(fresh, data);
        if (!OperatingSystem.IsWindows()) System.IO.File.SetUnixFileMode(fresh, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        if (!Try(() => System.IO.File.Move(fresh, Program, true)))
        {
            System.IO.File.Move(Program, $"{Program}.{Guid.NewGuid():N}.old");
            System.IO.File.Move(fresh, Program);
        }
    }

    static bool Try(Action act)
    {
        try { act(); return true; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    void Clear()
    {
        // The helper may be running right now. If it stays busy, one small unused file stays behind.
        foreach (var d in new[] { "bin", "events", "status" })
            for (var i = 0; i < 10 && Directory.Exists(Folder(d)) && !Try(() => Directory.Delete(Folder(d), true)); i++) Thread.Sleep(50);
        Try(() => Directory.Delete(places.Own)); // only works when nothing else is in it
    }

    // MARK: The commands

    /// <summary>The program as one plain word. Claude Code runs a status line with Git Bash or with PowerShell, and the two only agree
    /// on commands without quotes. "~" hides a space in the person's name. Null when even that does not help.</summary>
    internal static string? Word(string program, string home)
    {
        static bool Easy(string s) => s.All(c => char.IsLetterOrDigit(c) || "/:._-".Contains(c));
        program = Names.Slashes(program);
        home = Names.Slashes(home).TrimEnd('/') + "/";
        if (Easy(program)) return program;
        return program.StartsWith(home, StringComparison.OrdinalIgnoreCase) && program[home.Length..] is var rest && Easy(rest) ? "~/" + rest : null;
    }
    string? word => Word(Program, home ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
    string? Own => word is { } w ? w + " status" : null;
    string? Before => word is { } w ? w + " pass | " : null;

    static bool Same(string? command, string? mine, bool start = false)
    {
        var how = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        return command is not null && mine is not null && (start ? command.StartsWith(mine, how) : command.Equals(mine, how));
    }
    static bool Cockpit(string command) => command.Replace('\\', '/').Contains("/.ai-cockpit/", StringComparison.Ordinal);

    /// <summary>One program, or several with a "|" between them. Those can get their input from Blobkin's helper in Git Bash and in PowerShell alike.</summary>
    internal static bool Shareable(string command)
    {
        if (command.Length == 0 || !(char.IsLetterOrDigit(command[0]) || "~/.\"'".Contains(command[0]))) return false;
        char quote = '\0';
        for (var i = 0; i < command.Length; i++)
        {
            var c = command[i];
            if (c is '\n' or '\r') return false;
            if (quote != '\0') { if (c == quote) quote = '\0'; continue; }
            if (c is '"' or '\'') quote = c;
            else if (";&<>(){}#`".Contains(c) || (c == '|' && i + 1 < command.Length && command[i + 1] == '|')) return false;
        }
        // "A=1 program" only works in Git Bash, and there it would still work. A lone "A=1" is not a program.
        return quote == '\0';
    }

    // MARK: Claude Code's settings

    void Edit(bool on)
    {
        // Some people keep this file elsewhere and link to it. Write to the real one.
        var file = new FileInfo(places.Settings) is { LinkTarget: not null } link ? link.ResolveLinkTarget(true)!.FullName : places.Settings;
        var exists = System.IO.File.Exists(file);
        var before = Files.Contents(file);
        if (exists && before is null) throw new Problem(Trouble.Settings);
        if (!exists && !on) return;
        before ??= [];
        string text, after;
        try
        {
            text = new UTF8Encoding(false, true).GetString(Json.Unmarked(before).Span);
            after = Change(text, on);
        }
        catch (Exception e) when (e is JsonException or ArgumentException or InvalidOperationException or FormatException) { throw new Problem(Trouble.Settings); }
        if (after == text) return;

        var fresh = $"{file}.blobkin-{Environment.ProcessId}";
        try
        {
            System.IO.File.WriteAllBytes(fresh, [.. before.AsSpan(0, before.Length - Json.Unmarked(before).Length), .. Encoding.UTF8.GetBytes(after)]);
            if (exists && !OperatingSystem.IsWindows()) System.IO.File.SetUnixFileMode(fresh, System.IO.File.GetUnixFileMode(file));
            Notes.Patiently(() =>
            {
                if (!(Files.Contents(file) ?? []).AsSpan().SequenceEqual(before)) throw new Problem(Trouble.Changed);
                // Swaps the whole file in one step, so nobody ever reads half of it. Replace also keeps who may read it.
                if (exists) System.IO.File.Replace(fresh, file, null); else System.IO.File.Move(fresh, file);
            });
        }
        finally { Try(() => System.IO.File.Delete(fresh)); }
    }

    static readonly string[] Now = ["SessionStart", "UserPromptSubmit", "PermissionRequest", "Stop", "StopFailure", "SessionEnd"];

    string Change(string text, bool on)
    {
        JsonNode? Read() => JsonNode.Parse(text, null, new JsonDocumentOptions { AllowDuplicateProperties = false, MaxDepth = 256 });
        var s = text.Trim().Length == 0 ? new JsonObject() : Read() as JsonObject ?? throw new FormatException();
        var hooks = s["hooks"] as JsonObject;
        if (s.ContainsKey("hooks") && hooks is null) throw new FormatException();

        // Take out whatever Blobkin added before.
        foreach (var (name, groups) in hooks?.ToList() ?? [])
        {
            if (groups is not JsonArray all) throw new FormatException();
            var took = false;
            foreach (var g in all.ToList())
            {
                if ((g as JsonObject)?["hooks"] is not JsonArray each) continue;
                var mine = each.Where(h => (h as JsonObject)?["command"] is JsonValue v && v.TryGetValue<string>(out var c) && places.IsHelper(c)).ToList();
                foreach (var h in mine) each.Remove(h);
                if (mine.Count > 0) took = true;
                if (mine.Count > 0 && each.Count == 0) all.Remove(g);
            }
            if (took && all.Count == 0) hooks!.Remove(name);
            if (took && hooks!.Count == 0) s.Remove("hooks");
        }
        var status = s["statusLine"] as JsonObject;
        string? Line() => status?["command"] is JsonValue v && v.TryGetValue<string>(out var c) ? c : null;
        if (Same(Line(), Own)) s.Remove("statusLine");
        else if (Same(Line(), Before, start: true)) status!["command"] = JsonValue.Create(Line()![Before!.Length..]);

        if (on)
        {
            // With "args", Claude Code starts the program itself, without a shell. It goes on working if the program is ever gone.
            void Hook(string name, bool later = false, string? matcher = null)
            {
                if (s["hooks"] is not JsonObject h) s["hooks"] = h = [];
                if (h[name] is not JsonArray groups) h[name] = groups = [];
                var run = new JsonObject { ["type"] = "command", ["command"] = Names.Slashes(Program), ["args"] = new JsonArray((JsonNode)"hook"), ["timeout"] = 5 };
                if (later) run["async"] = true;
                var group = new JsonObject();
                if (matcher is not null) group["matcher"] = matcher;
                group["hooks"] = new JsonArray(run);
                groups.Add((JsonNode)group);
            }
            foreach (var name in Now) Hook(name);
            Hook("PreToolUse", matcher: "AskUserQuestion|ExitPlanMode");
            Hook("Notification", matcher: "elicitation_dialog|elicitation_url_dialog");
            Hook("PostToolUse", later: true);
            Hook("PostToolUseFailure", later: true);

            // AI Cockpit's line already saves the limits, and Blobkin reads those too.
            if (Own is { } own && !s.ContainsKey("statusLine")) s["statusLine"] = new JsonObject { ["type"] = "command", ["command"] = own };
            else if (Before is { } before && status is not null && Line() is { } line && !Cockpit(line) && Shareable(line)) status["command"] = before + line;
        }

        // Laid out the way it was.
        var indent = Indent().Match(text) is { Success: true } m ? m.Groups[1].Value : "  ";
        var end = text.Length == 0 ? "\n" : text[text.TrimEnd().Length..];
        var all2 = new StringBuilder(text[..^text.TrimStart().Length]);
        Lay(all2, s, text.Contains("\r\n") ? "\r\n" : "\n", indent);
        return all2.Append(end).ToString();
    }

    [GeneratedRegex("\n([ \t]+)\"")] private static partial Regex Indent();

    /// <summary>Numbers and texts stay exactly as someone wrote them.</summary>
    static void Lay(StringBuilder to, JsonNode? node, string line, string indent)
    {
        var deeper = line + indent;
        switch (node)
        {
            case null: to.Append("null"); break;
            case JsonObject { Count: 0 }: to.Append("{}"); break;
            case JsonArray { Count: 0 }: to.Append("[]"); break;
            case JsonObject o:
                foreach (var (i, (key, value)) in o.Index()) { to.Append(i == 0 ? "{" : ",").Append(deeper); Quote(to, key); to.Append(": "); Lay(to, value, deeper, indent); }
                to.Append(line).Append('}');
                break;
            case JsonArray a:
                foreach (var (i, value) in a.Index()) { to.Append(i == 0 ? "[" : ",").Append(deeper); Lay(to, value, deeper, indent); }
                to.Append(line).Append(']');
                break;
            case JsonValue v when v.TryGetValue<JsonElement>(out var e): to.Append(e.GetRawText()); break;
            case JsonValue v when v.TryGetValue<string>(out var s): Quote(to, s); break;
            default: to.Append(node.ToJsonString()); break;
        }
    }

    static void Quote(StringBuilder to, string s)
    {
        to.Append('"');
        foreach (var c in s) _ = c switch { '"' => to.Append("\\\""), '\\' => to.Append(@"\\"), '\n' => to.Append(@"\n"), '\r' => to.Append(@"\r"), '\t' => to.Append(@"\t"), < ' ' => to.Append($"\\u{(int)c:x4}"), _ => to.Append(c) };
        to.Append('"');
    }
}
