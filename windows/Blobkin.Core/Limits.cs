using System.Text.Json;

namespace Blobkin.Core;

readonly record struct Spend(double T, double Cost);
sealed record Reading(double T, Dictionary<string, (double Used, double Resets)> Windows);

static class Limits
{
    static readonly (string Key, string Label, double Window)[] Kinds = [("five_hour", "5 hours", 5 * Time.Hour), ("seven_day", "Week", 7 * Time.Day)];

    /// <summary>The plan limits the helper has written down.</summary>
    public static List<Reading> Readings(string folder)
    {
        var found = new List<Reading>();
        string[] files;
        try { files = Directory.GetFiles(folder, "*.json"); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return found; }
        Array.Sort(files, string.CompareOrdinal);
        foreach (var file in files)
        {
            if (!file.EndsWith(".json", StringComparison.Ordinal) || Files.Contents(file) is not { } data) continue;
            using var parsed = Json.Parse(data);
            JsonElement? d = parsed?.RootElement;
            if (d.Object("rate_limits") is not { } limits) continue;
            var r = new Reading(d.Number("t"), []);
            foreach (var k in Kinds) if (Json.Object(limits, k.Key) is { } w) r.Windows[k.Key] = (Json.Number(w, "used_percentage"), Json.Number(w, "resets_at") * 1000);
            found.Add(r);
        }
        return found;
    }

    /// <summary>An idle session can hold an old reading. Usage only grows inside a window, so the highest one is right.</summary>
    public static List<Limit> Merge(IReadOnlyList<Reading> readings, Func<double, bool> usedAfter)
    {
        var all = new List<Limit>();
        foreach (var (key, label, window) in Kinds)
        {
            Limit? best = null;
            foreach (var r in readings)
            {
                if (!r.Windows.TryGetValue(key, out var w)) continue;
                var c = new Limit(Provider.Claude, label, w.Used, w.Resets, window, r.T);
                if (best is null) { best = c; continue; }
                var later = c.ResetsAt - best.ResetsAt;
                if (later > Time.Minute || (Math.Abs(later) <= Time.Minute && (c.Used > best.Used || (c.Used == best.Used && c.At > best.At)))) best = c;
            }
            if (best is not null) all.Add(best with { UsedSince = usedAfter(best.At + 5000) });
        }
        return all;
    }

    static double Total(IEnumerable<Spend> uses, double from, double to) => uses.Where(u => u.T >= from && u.T <= to).Sum(u => u.Cost);

    /// <summary>Percent of a limit used per dollar of tokens, learned from past readings.</summary>
    static double? Rate(string key, double window, IReadOnlyList<Reading> readings, IReadOnlyList<Spend> uses, double first)
    {
        var best = new List<(double End, double Used, double T)>();
        foreach (var r in readings)
        {
            if (!r.Windows.TryGetValue(key, out var w)) continue;
            var i = best.FindIndex(b => Math.Abs(b.End - w.Resets) <= Time.Minute);
            if (i < 0) best.Add((w.Resets, w.Used, r.T));
            else if (w.Used > best[i].Used || (w.Used == best[i].Used && r.T > best[i].T)) best[i] = (best[i].End, w.Used, r.T);
        }
        var known = best.Select(b => (b.End, b.Used, Cost: Total(uses, b.End - window, b.T + 5000))).Where(b => b.Used >= 3 && b.Cost > 0).ToList();
        // If the logs begin inside a window, some of its use may be missing. Prefer windows they cover.
        var whole = known.Where(b => first <= b.End - window + 10 * Time.Minute).ToList();
        var pick = (whole.Count == 0 ? known : whole).OrderByDescending(b => b.End).Take(3).ToList();
        var cost = pick.Sum(b => b.Cost);
        return cost > 0 ? pick.Sum(b => b.Used) / cost : null;
    }

    /// <summary>Carries old readings forward with the tokens used since. Real readings always win.</summary>
    public static List<Limit> Estimate(IReadOnlyList<Limit> limits, IReadOnlyList<Reading> readings, IReadOnlyList<Spend> uses, double now)
    {
        var first = uses.Count == 0 ? double.PositiveInfinity : uses.Min(u => u.T);
        return limits.Select(l =>
        {
            var key = Kinds.FirstOrDefault(k => k.Label == l.Label).Key;
            if (key is null || Rate(key, l.Window, readings, uses, first) is not { } perDollar) return l;
            // An estimate alone must never claim that the limit is reached.
            double Percent(double start, double from) => Math.Max(start, Math.Min(99, start + perDollar * Total(uses, from, now)));
            var guess = l with { At = now, UsedSince = false, Estimated = true };
            if (now < l.ResetsAt) return l.UsedSince ? guess with { Used = Percent(l.Used, l.At + 5000) } : l;

            var start = l.ResetsAt;
            if (key == "seven_day") { while (start + l.Window <= now) start += l.Window; }
            else
            {
                // A 5-hour window opens with the first message after a reset, rounded down to 10 minutes.
                double? open = null;
                foreach (var t in uses.Select(u => u.T).Where(t => t >= l.ResetsAt && t <= now).Order())
                    if (open is null || t >= open + l.Window) open = Math.Max(l.ResetsAt, Math.Floor(t / (10 * Time.Minute)) * 10 * Time.Minute);
                if (open is null || now >= open + l.Window) return guess with { Used = 0 };
                start = open.Value;
            }
            return guess with { Used = Percent(0, start), ResetsAt = start + l.Window };
        }).ToList();
    }
}
