using System.Text.Json;

namespace Blobkin.Core;

sealed class CodexLogs(string folder)
{
    sealed class Log
    {
        public required string Id;
        public string Project = "Unknown";
        public (double All, double Output)? Total;
        public double Last, Since;
        public State State = State.Idle;
        public Place? Place;
        public double? Took;
    }

    readonly List<Use> uses = [];
    readonly Dictionary<string, Log> files = [];
    readonly HashSet<(double, double, double)> seen = [];
    readonly Tail tail = new();
    List<Limit> limits = [];
    double limitsAt;

    public IReadOnlyList<Use> Uses => uses;

    public void Scan(DateTime since)
    {
        foreach (var (path, size) in Files.Logs(folder, since)) tail.Read(path, size, line => Line(line, path));
    }

    void Line(ReadOnlyMemory<byte> raw, string file)
    {
        if (!(raw.Has("\"type\":\"token_count\""u8) || raw.Has("\"type\":\"task_started\""u8) || raw.Has("\"type\":\"task_complete\""u8)
              || raw.Has("\"type\":\"turn_aborted\""u8) || raw.Has("\"type\":\"turn_context\""u8) || raw.Has("\"type\":\"session_meta\""u8))) return;
        using var parsed = Json.Parse(raw);
        JsonElement? d = parsed?.RootElement;
        if (d.Object("payload") is not { } payload || Time.Millis(d.Text("timestamp")) is not { } t) return;
        JsonElement? p = payload;
        if (!files.TryGetValue(file, out var f)) files[file] = f = new Log { Id = file, Last = t, Since = t };
        f.Last = Math.Max(f.Last, t);
        switch (d.Text("type"), p.Text("type"))
        {
            case ("session_meta", _):
                if (f.Id != file) return;
                f.Id = p.Text("id") ?? file;
                f.Project = Names.Project(p.Text("cwd"));
                f.Place = p.Text("originator")?.Contains("Desktop", StringComparison.Ordinal) == true ? Place.CodexApp : Place.Terminal;
                break;
            case ("turn_context", _): break;
            case (_, "task_started"): f.State = State.Working; f.Since = t; break;
            case (_, "task_complete"): f.Took = f.State == State.Working ? t - f.Since : null; f.State = State.Finished; f.Since = t; break;
            case (_, "turn_aborted"): f.State = State.Idle; f.Since = t; break;
            case (_, "token_count"): Count(p, t, f); break;
        }
    }

    void Count(JsonElement? p, double t, Log f)
    {
        var windows = new[] { "primary", "secondary" }.Select(k => p.Object("rate_limits").Object(k)).Where(w => w.Number("resets_at") > 0).ToList();
        if (windows.Count > 0 && t >= limitsAt)
        {
            limitsAt = t;
            limits = windows.ConvertAll(w =>
            {
                var minutes = w.Number("window_minutes");
                var label = Math.Abs(minutes - 10080) < 60 ? "Week" : minutes < 1440 ? $"{Smalltalk.Round(minutes / 60)} hours" : $"{Smalltalk.Round(minutes / 1440)} days";
                return new Limit(Provider.Codex, label, w.Number("used_percent"), w.Number("resets_at") * 1000, minutes * Time.Minute, t);
            });
        }
        var info = p.Object("info");
        if (info.Object("total_token_usage") is not { } usage) return;
        JsonElement? total = usage;
        var before = f.Total;
        var (all, output) = (total.Number("total_tokens"), total.Number("output_tokens"));
        f.Total = (all, output);
        // Repeated, or copied from a forked session.
        if (!seen.Add((total.Number("input_tokens"), total.Number("cached_input_tokens"), output))) return;
        // Totals are cumulative, so use the difference. After a restart, use the last reply.
        var wrote = before is { } b && all >= b.All ? output - b.Output : info.Object("last_token_usage").Number("output_tokens");
        uses.Add(new Use(t, Provider.Codex, f.Project, wrote, 0));
    }

    public IEnumerable<Limit> CurrentLimits() => limits.Select(l => l with { UsedSince = uses.Any(u => u.T > l.At + 5000) });

    public IEnumerable<Session> Sessions(double now) =>
        from f in files.Values
        where f.State != State.Idle && now - f.Last < (f.State == State.Working ? 0.5 : 8) * Time.Hour
        let done = f.State == State.Finished
        select new Session(f.Id, Provider.Codex, f.Project, f.State, done ? "Finished" : "Working", f.Since, f.Last) { Place = f.Place, Took = done ? f.Took : null };
}
