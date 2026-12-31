using System.Text.Json;

namespace Blobkin.Core;

/// <summary>Reads Claude Code's own logs. Only names, times and token counts are kept.</summary>
sealed class ClaudeLogs(string folder)
{
    public sealed class Log
    {
        public required string Project;
        public double Last, TurnStart;
        public bool Done, Stopped;
        public Place? Place;
    }

    readonly Dictionary<string, Use> uses = [];
    readonly Dictionary<string, Log> logs = [];
    readonly Dictionary<string, string> projects = [];
    readonly Dictionary<string, (string Text, bool Custom)> titles = [];
    readonly Tail tail = new();

    public IReadOnlyCollection<Use> Uses => uses.Values;
    public IReadOnlyDictionary<string, Log> Logs => logs;
    public string? Title(string id) => titles.TryGetValue(id, out var t) ? t.Text : null;

    public void Scan(DateTime since)
    {
        foreach (var (path, size) in Files.Logs(folder, since)) tail.Read(path, size, line => Line(line, path));
    }

    void Line(ReadOnlyMemory<byte> raw, string file)
    {
        var title = raw.Length < 2000 && raw.Has("itle\""u8);
        var message = raw.Has("\"type\":\"assistant\""u8) || raw.Has("\"type\":\"user\""u8);
        if (!title && !message) return;
        using var parsed = Json.Parse(raw);
        JsonElement? d = parsed?.RootElement;
        if (d.Text("sessionId") is not { } id) return;
        if (title)
        {
            // A name the user typed wins over a generated one.
            if (d.Text("customTitle") is { Length: > 0 } typed) titles[id] = (typed, true);
            else if (d.Text("aiTitle") is { Length: > 0 } made && !(titles.TryGetValue(id, out var old) && old.Custom)) titles[id] = (made, false);
        }
        if (!message || d.Text("type") is not ("assistant" or "user") || Time.Millis(d.Text("timestamp")) is not { } t) return;

        var assistant = d.Text("type") == "assistant";
        if (!projects.ContainsKey(file) && d.Text("cwd") is { } cwd) projects[file] = Names.Project(cwd);
        var project = projects.GetValueOrDefault(file, "Unknown");
        var m = d.Object("message");
        var model = m.Text("model") ?? "";
        if (assistant && m.Object("usage") is { } u && m.Text("id") is { } reply && model != "<synthetic>")
        {
            // One reply is logged several times. Count it once and keep the largest output figure.
            var use = uses.GetValueOrDefault(reply) ?? new Use(t, Provider.Claude, project, 0, 0);
            uses[reply] = use with { Output = Math.Max(use.Output, Json.Number(u, "output_tokens")), Cost = Math.Max(use.Cost, Prices.Weigh(model, u)) };
        }
        if (d.IsTrue("isSidechain") || d.IsTrue("isMeta")) return;
        if (!logs.TryGetValue(id, out var s)) logs[id] = s = new Log { Project = project, TurnStart = t };
        if (t < s.Last) return;
        if (s.Done || s.Stopped) s.TurnStart = t;
        s.Last = t;
        s.Stopped = !assistant && raw.Has("\"text\":\"[Request interrupted by user"u8);
        s.Done = assistant && (m.Text("stop_reason") == "end_turn" || model == "<synthetic>");
        if (d.Text("entrypoint") is { } e) s.Place = e switch { "claude-desktop" => Place.ClaudeApp, "cli" => Place.Terminal, _ => null };
    }

    /// <summary>Best guess from logs, for sessions the helper has not reported.</summary>
    public IEnumerable<Session> Sessions(double now) =>
        from entry in logs
        let s = entry.Value
        let quiet = now - s.Last
        where !(quiet > 8 * Time.Hour || s.Stopped || (!s.Done && quiet > 30 * Time.Minute))
        select new Session(entry.Key, Provider.Claude, s.Project, s.Done ? State.Finished : State.Working, s.Done ? "Finished" : "Working", s.Done ? s.Last : s.TurnStart, s.Last)
        { Place = s.Place, Took = s.Done ? s.Last - s.TurnStart : null };
}

/// <summary>Anthropic's list prices in USD per million tokens: input, cache read, output (December 2026).
/// Only used to weigh tokens against each other when estimating limits. It is not a bill.
/// Keep in step with ClaudeLogs.swift.</summary>
static class Prices
{
    static readonly (string[] Models, double Input, double Cached, double Output)[] All =
    [
        (["fable-5-2", "fable-5-3", "fable-5-4", "mythos-5-2", "mythos-5-3", "mythos-5-4"], 8, 0.2, 40),
        (["fable-5-1", "mythos-5-1"], 10, 0.25, 50), (["fable", "mythos"], 10, 1, 50),
        (["opus-5-5", "opus-5-6", "opus-5-7", "opus-5-8", "opus-5-9"], 4, 0.2, 20), (["opus"], 5, 0.5, 25),
        (["sonnet-5-5", "sonnet-5-6", "sonnet-5-7", "sonnet-5-8", "sonnet-5-9"], 2, 0.1, 10), (["sonnet-5"], 2, 0.2, 10), (["sonnet"], 3, 0.3, 15),
        (["haiku-5"], 0.1, 0.01, 0.5), (["haiku"], 1, 0.1, 5),
    ];

    public static double Weigh(string model, JsonElement? u)
    {
        var p = All.FirstOrDefault(x => x.Models.Any(m => model.Contains(m, StringComparison.Ordinal)), ([], 4, 0.2, 20));
        double fresh = u.Number("input_tokens"), cached = u.Number("cache_read_input_tokens"), write = u.Number("cache_creation_input_tokens");
        var longer = Math.Min(write, u.Object("cache_creation").Number("ephemeral_1h_input_tokens"));
        double k = u.Text("speed") == "fast" ? 2 : 1;
        if (model.Contains("haiku-5", StringComparison.Ordinal) && fresh + cached + write > 100_000) k *= 5;
        var input = fresh * p.Input + (write - longer) * p.Input * 1.25 + longer * p.Input * 2;
        return k * (input + cached * p.Cached + u.Number("output_tokens") * p.Output) / 1e6;
    }
}
