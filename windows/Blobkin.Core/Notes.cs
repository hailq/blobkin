using System.Text;
using System.Text.Json;

namespace Blobkin.Core;

/// <summary>The small files Blobkin's helper writes. Names and states only: prompts, commands, output and paths are dropped here.</summary>
public sealed class Notes(string folder)
{
    public string Events { get; } = Places.Events(folder);
    public string Limits { get; } = Places.Status(folder);

    /// <summary>Deletes notes nobody needs any more, also when Blobkin itself is long gone.</summary>
    static void Tidy(string folder, double days, double now)
    {
        foreach (var f in new DirectoryInfo(folder).GetFiles())
            try { if (now - new DateTimeOffset(f.LastWriteTimeUtc).ToUnixTimeMilliseconds() > days * Time.Day) f.Delete(); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    static byte[] Write(Action<Utf8JsonWriter> write)
    {
        using var all = new MemoryStream();
        using (var w = new Utf8JsonWriter(all)) { w.WriteStartObject(); write(w); w.WriteEndObject(); }
        return all.ToArray();
    }

    public void Event(ReadOnlyMemory<byte> input, string? projectFolder, double now)
    {
        using var parsed = Json.Parse(input);
        JsonElement? i = parsed?.RootElement;
        if (i.Text("hook_event_name") is not { } name || i.Text("session_id") is not { } session) return;
        var line = Write(w =>
        {
            w.WriteNumber("t", Math.Floor(now)); w.WriteString("e", name); w.WriteString("s", session);
            w.WriteString("p", Names.Project(projectFolder is { Length: > 0 } ? projectFolder : i.Text("cwd")));
            if (i.Text("tool_name") is { } tool) w.WriteString("tool", tool);
            if (i.Text("notification_type") is { } type) w.WriteString("nt", type);
            if (name == "StopFailure" && i.Text("error") is { } error) w.WriteString("err", error);
        });
        var day = DateTimeOffset.FromUnixTimeMilliseconds((long)now).ToLocalTime();
        var file = Path.Combine(Events, $"{day:yyyy-MM-dd}.jsonl");
        if (!File.Exists(file)) { Directory.CreateDirectory(Events); Tidy(Events, 3, now); }
        // One writer at a time, so sessions writing at the same moment do not mix. Blobkin can still read.
        // On a Mac, where this is only tried out, .NET keeps others out only with "None".
        var share = OperatingSystem.IsWindows() ? FileShare.Read : FileShare.None;
        Patiently(() =>
        {
            using var f = new FileStream(file, FileMode.Append, FileAccess.Write, share, 1);
            f.Write([.. line, (byte)'\n']);
        });
    }

    /// <summary>Windows refuses while someone else has the file open. That is over in a moment.</summary>
    internal static void Patiently(Action act)
    {
        for (var i = 0; ; i++)
            try { act(); return; }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException && i < 60) { Thread.Sleep(5 + Random.Shared.Next(20)); }
    }

    /// <summary>Saves the plan limits, if there are any, and returns a short line to show.</summary>
    public string Status(ReadOnlyMemory<byte> input, double now)
    {
        using var parsed = Json.Parse(input);
        JsonElement? i = parsed?.RootElement;
        if (i is null) return "";
        var limits = i.Object("rate_limits");
        if (limits is { } l && i.Text("session_id") is { Length: > 0 } session)
        {
            var file = Path.Combine(Limits, string.Concat(session.Select(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_' ? c : '_')) + ".json");
            using var old = Files.Contents(file) is { } data ? Json.Parse(data) : null;
            JsonElement? before = old?.RootElement;
            if (before is null) { Directory.CreateDirectory(Limits); Tidy(Limits, 22, now); }
            // The line also redraws without a new reply. Only a new reply makes the reading fresh.
            var api = i.Object("cost").Number("total_api_duration_ms");
            var t = before is not null && before.Number("api") == api && before.Number("t") is > 0 and var same ? same : Math.Floor(now);
            var note = Write(w => { w.WriteNumber("t", t); w.WriteNumber("api", api); w.WritePropertyName("rate_limits"); l.WriteTo(w); });
            var fresh = $"{file}.{Environment.ProcessId}";
            try { File.WriteAllBytes(fresh, note); Patiently(() => File.Move(fresh, file, true)); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { File.Delete(fresh); }
        }
        static string? Percent(string name, JsonElement? d) => d is { } o && o.TryGetProperty("used_percentage", out var n) && n.ValueKind == JsonValueKind.Number
            ? $"{name} {Math.Round(n.GetDouble(), MidpointRounding.AwayFromZero)}%" : null;
        // Plain letters only: PowerShell would garble a "·".
        return string.Join(" | ", new[] { i.Object("model").Text("display_name"), Percent("context", i.Object("context_window")), Percent("5h", limits.Object("five_hour")), Percent("week", limits.Object("seven_day")) }.Where(s => s is not null));
    }

    /// <summary>The same JSON in plain letters, for example "ü" as "\u00fc". On its way through PowerShell everything else could break.</summary>
    public static byte[] Plain(ReadOnlySpan<byte> json)
    {
        var all = new StringBuilder(json.Length);
        foreach (var c in Encoding.UTF8.GetString(json)) if (c < 128) all.Append(c); else all.Append($"\\u{(int)c:x4}");
        return Encoding.ASCII.GetBytes(all.ToString());
    }
}
