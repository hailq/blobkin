using System.Text;
using System.Text.Json;

namespace Blobkin.Core;

/// <summary>Prints what Blobkin sees, for checking it against the Mac app.</summary>
public static class Dump
{
    static string Lower<T>(T x) where T : struct, Enum => JsonNamingPolicy.CamelCase.ConvertName(x.ToString());

    public static string Json(Snapshot s, double now)
    {
        using var stream = new MemoryStream();
        using (var w = new Utf8JsonWriter(stream))
        {
            w.WriteStartObject();
            w.WriteNumber("at", s.At);
            w.WriteString("mood", Lower(Moods.Of(s, now)));
            w.WriteStartArray("sessions");
            foreach (var x in s.Sessions)
            {
                w.WriteStartObject();
                if (x.Title is not null) w.WriteString("title", x.Title);
                w.WriteString("id", x.Id); w.WriteString("provider", Lower(x.Provider)); w.WriteString("project", x.Project);
                w.WriteString("state", Lower(x.State)); w.WriteString("detail", x.Detail); w.WriteNumber("since", x.Since); w.WriteNumber("last", x.Last);
                if (x.Place is { } place) w.WriteString("place", Lower(place));
                w.WriteBoolean("limitReached", x.LimitReached);
                if (x.Took is { } took) w.WriteNumber("took", took);
                w.WriteEndObject();
            }
            w.WriteEndArray();
            w.WriteStartArray("limits");
            foreach (var l in s.Limits)
            {
                w.WriteStartObject();
                w.WriteString("provider", Lower(l.Provider)); w.WriteString("label", l.Label); w.WriteNumber("used", l.Used); w.WriteNumber("resetsAt", l.ResetsAt);
                w.WriteNumber("window", l.Window); w.WriteNumber("at", l.At); w.WriteBoolean("usedSince", l.UsedSince); w.WriteBoolean("estimated", l.Estimated);
                w.WriteEndObject();
            }
            w.WriteEndArray();
            w.WriteStartArray("week");
            foreach (var d in s.Week) { w.WriteStartObject(); w.WriteNumber("start", d.Start); w.WriteNumber("claude", d.Claude); w.WriteNumber("codex", d.Codex); w.WriteEndObject(); }
            w.WriteEndArray();
            w.WriteStartArray("projects");
            foreach (var p in s.Projects) { w.WriteStartObject(); w.WriteString("name", p.Name); w.WriteNumber("output", p.Output); w.WriteEndObject(); }
            w.WriteEndArray();
            w.WriteStartArray("active");
            foreach (var p in s.Active) w.WriteStringValue(Lower(p));
            w.WriteEndArray();
            w.WriteStartArray("facts");
            foreach (var f in Smalltalk.Facts(s, now, t => $"{(long)t}")) w.WriteStringValue(f.Title is null ? f.Text : $"{f.Title}: {f.Text}");
            w.WriteEndArray();
            w.WriteEndObject();
        }
        return Encoding.UTF8.GetString(stream.ToArray());
    }
}
