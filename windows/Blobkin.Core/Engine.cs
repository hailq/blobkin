using System.Text.Json;

namespace Blobkin.Core;

/// <summary>Where Claude Code, Codex and the helper keep their files.</summary>
public sealed class Places
{
    public string Claude { get; }
    public string Codex { get; }
    /// <summary>Blobkin's own folder, AI Cockpit's folder, and Claude Code's settings.</summary>
    public string Own { get; }
    public string Cockpit { get; }
    public string Settings { get; }

    public Places(Func<string, string?>? env = null, string? home = null)
    {
        env ??= Environment.GetEnvironmentVariable;
        // Another home, as in the tests, never leads to the real folders.
        var local = home is null ? Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData) : Path.Combine(home, "AppData", "Local");
        home ??= Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        string Folder(string name, string otherwise) => env(name) is { Length: > 0 } set ? set : otherwise;
        var claude = Folder("CLAUDE_CONFIG_DIR", Path.Combine(home, ".claude"));
        Claude = Path.Combine(claude, "projects");
        Settings = Path.Combine(claude, "settings.json");
        Codex = Path.Combine(Folder("CODEX_HOME", Path.Combine(home, ".codex")), "sessions");
        Own = Folder("BLOBKIN_HOME", Path.Combine(local, "Blobkin"));
        Cockpit = Folder("COCKPIT_HOME", Path.Combine(home, ".ai-cockpit"));
    }

    /// <summary>The folders whose changes matter.</summary>
    public IEnumerable<string> Watched => [Claude, Codex, Events(Own), Status(Own), Events(Cockpit), Status(Cockpit)];

    internal static string Events(string folder) => Path.Combine(folder, "events");
    internal static string Status(string folder) => Path.Combine(folder, "status");

    /// <summary>AI Cockpit, whose helper writes the same notes, is here.</summary>
    public bool HasCockpit => Directory.Exists(Events(Cockpit));

    /// <summary>Claude Code's settings start Blobkin's own helper.</summary>
    internal bool HelperIsOn
    {
        get
        {
            if (Files.Contents(Settings) is not { } data) return false;
            using var parsed = Json.Parse(data);
            JsonElement? all = parsed?.RootElement;
            if (all.Object("hooks") is not { } hooks) return false;
            return hooks.EnumerateObject().Where(e => e.Value.ValueKind == JsonValueKind.Array).SelectMany(e => e.Value.EnumerateArray())
                .Where(g => g.ValueKind == JsonValueKind.Object && g.TryGetProperty("hooks", out var h) && h.ValueKind == JsonValueKind.Array)
                .SelectMany(g => g.GetProperty("hooks").EnumerateArray())
                .Any(h => Json.Text(h, "command") is { } c && IsHelper(c));
        }
    }

    /// <summary>A command that starts Blobkin's own helper.</summary>
    internal bool IsHelper(string command)
    {
        var program = Names.Slashes(Path.Combine(Own, "bin", "blobkin-helper"));
        return OperatingSystem.IsWindows() ? command.Replace('\\', '/').Contains(program, StringComparison.OrdinalIgnoreCase) : command.Contains(program, StringComparison.Ordinal);
    }
}

/// <summary>Turns the files on this computer into one snapshot. Reads only, never writes, never uses the network.
/// Not thread-safe: call it from one thread at a time.</summary>
public sealed class Engine
{
    readonly Places places;
    readonly ClaudeLogs claude;
    readonly CodexLogs codex;
    Tracker tracker = new();
    Tail events = new();
    string? eventFolder;

    public Engine(Places? places = null)
    {
        this.places = places ??= new Places();
        claude = new ClaudeLogs(places.Claude);
        codex = new CodexLogs(places.Codex);
    }

    public Snapshot Collect(double? at = null)
    {
        var now = at ?? Time.Now;
        // Three weeks are enough for the week view and for learning how fast limits fill.
        var since = DateTime.UnixEpoch.AddMilliseconds(now - 22 * Time.Day);
        claude.Scan(since);
        codex.Scan(since);
        // Never both: the same question noted twice would count as two. The helper can come and go while Blobkin runs.
        var folder = Places.Events(places.HelperIsOn ? places.Own : places.Cockpit);
        if (folder != eventFolder) (eventFolder, tracker, events) = (folder, new(), new());
        foreach (var (path, size) in Files.Logs(folder))
            events.Read(path, size, line => { using var e = Json.Parse(line); tracker.Apply(e?.RootElement); });
        foreach (var (id, s) in claude.Logs) if (s.Stopped) tracker.Interrupted(id, s.Last);

        var sessions = tracker.List(now).Select(s => s with { Place = claude.Logs.GetValueOrDefault(s.Id)?.Place })
            .Concat(claude.Sessions(now).Where(s => !tracker.Knows(s.Id)))
            .Select(s => s with { Title = claude.Title(s.Id) })
            .Concat(codex.Sessions(now))
            .OrderBy(s => s.State).ThenByDescending(s => s.Since).ThenBy(s => s.Id, StringComparer.Ordinal).ToList();

        var starts = Enumerable.Range(0, 7).Select(i => Time.StartOfDay(now, 6 - i)).ToArray();
        double[] byClaude = new double[7], byCodex = new double[7];
        var projects = new Dictionary<string, double>();
        var active = new HashSet<Provider>();
        foreach (var u in claude.Uses.Concat(codex.Uses))
        {
            if (u.T > now - Time.Day) active.Add(u.Provider);
            var i = Array.FindLastIndex(starts, s => u.T >= s);
            if (i < 0) continue;
            (u.Provider == Provider.Claude ? byClaude : byCodex)[i] += u.Output;
            projects[u.Project] = projects.GetValueOrDefault(u.Project) + u.Output;
        }

        var spend = claude.Uses.Select(u => new Spend(u.T, u.Cost)).ToList();
        var read = new[] { places.Own, places.Cockpit }.SelectMany(f => Limits.Readings(Places.Status(f))).ToList();
        var merged = Limits.Merge(read, t => spend.Exists(u => u.T > t));
        return new Snapshot(now, sessions, [.. Limits.Estimate(merged, read, spend, now), .. codex.CurrentLimits()],
            [.. starts.Select((s, i) => new DayTokens(s, byClaude[i], byCodex[i]))],
            [.. projects.Where(p => p.Value > 0).OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal).Take(4).Select(p => new ProjectTokens(p.Key, p.Value))],
            [.. new[] { Provider.Claude, Provider.Codex }.Where(active.Contains)]);
    }
}
