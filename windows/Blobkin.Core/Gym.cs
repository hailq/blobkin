using System.Text;
using System.Text.Json;

namespace Blobkin.Core;

/// <summary>What Pip does while a session works.</summary>
public enum Workout { Run, Lift, Bike }

/// <summary>Picks the workout that fits what the busiest session is doing, and stays with it for a while.</summary>
public sealed class Coach
{
    /// <summary>Sessions change what they do every few seconds. Nobody changes machines that often.</summary>
    public const double Stay = 30_000, Turns = 300_000;
    Workout? now;
    double? since;

    /// <summary>Null means the desk: the laptop and the glasses.</summary>
    public Workout? Pick(IEnumerable<Session> sessions, double t)
    {
        var s = sessions.Where(x => x.State == State.Working).OrderByDescending(x => x.Last).ThenByDescending(x => x.Id, StringComparer.Ordinal).FirstOrDefault();
        if (s is null) { now = null; since = null; return null; }
        if (t - since is >= 0 and < Stay) return now;
        var next = Fitting(s, t);
        if (next != now || since is null) (now, since) = (next, t);
        return now;
    }

    static Workout? Fitting(Session s, double t) => s.Detail switch
    {
        "Running commands" => Workout.Run,
        "Editing files" => Workout.Lift,
        "Searching" or "Searching the web" => Workout.Bike,
        "Thinking" or "Reading files" or "Reading the web" => null,
        // Codex does not say more than "Working", so everyone gets a turn.
        _ => (Workout)((s.Id.EnumerateRunes().Sum(r => (long)r.Value) + (long)(t / Turns)) % 3),
    };
}

/// <summary>How strong Pip looks.</summary>
public enum Build { Soft, Toned, Strong, Mighty }

public static class Builds
{
    /// <summary>Workouts it takes.</summary>
    public static int Needs(this Build b) => b switch { Build.Toned => 3, Build.Strong => 10, Build.Mighty => 25, _ => 0 };
    public static Build After(int workouts) => Enum.GetValues<Build>().Last(b => b.Needs() <= workouts);
}

/// <summary>Counts long pieces of work, never tokens. Every whole day without a workout costs one.</summary>
public sealed class Muscle
{
    /// <summary>This long is a workout, and so many count in a day.</summary>
    public const double Long = 10 * Time.Minute;
    public const int Daily = 3;

    public int Workouts { get; private set; }
    double day;
    int count;
    /// <summary>The last day off that is already paid for.</summary>
    double rested;
    /// <summary>A build was lost, and Pip has not said so yet.</summary>
    bool faded;
    /// <summary>When each session last finished, so nothing counts twice.</summary>
    Dictionary<string, double> seen = [];
    /// <summary>The build Pip has already shown off.</summary>
    public Build Shown { get; private set; }

    public Muscle(int workouts = 0) { Workouts = workouts; Shown = Builds.After(workouts); }

    public Build Build => Builds.After(Workouts);
    public int Today(double now) => day == Time.StartOfDay(now) ? count : 0;
    /// <summary>How many more until the next build. Null for the last one.</summary>
    public int? Missing => Build == Build.Mighty ? null : (Build + 1).Needs() - Workouts;

    /// <param name="met">Work from before Pip came does not count.</param>
    public void Train(IEnumerable<Session> sessions, double met, double now)
    {
        var today = Time.StartOfDay(now);
        foreach (var s in sessions.Where(s => Counts(s) && s.Since > met).OrderBy(s => s.Since))
        {
            // The logs and the helper can differ by a moment about the same end.
            if (seen.TryGetValue(s.Id, out var last) && s.Since - last < Long - Time.Minute) continue;
            seen[s.Id] = s.Since;
            // It belongs to the day it ended on, also when Blobkin only hears of it the next morning.
            var ended = Math.Max(day, Math.Min(today, Time.StartOfDay(s.Since)));
            Rest(ended);
            if (day != ended) (day, count) = (ended, 0);
            if (count < Daily) { count++; Workouts++; }
        }
        Rest(today);
        if (seen.Values.Any(t => now - t > 2 * Time.Day)) seen = seen.Where(x => now - x.Value <= 2 * Time.Day).ToDictionary();
    }

    /// <summary>Takes one workout for every whole day between the last one and today.</summary>
    void Rest(double today)
    {
        var last = Math.Max(day, rested);
        if (last <= 0) return;
        // Rounded, because a day can have 23 or 25 hours.
        var off = (int)Smalltalk.Round((today - last) / Time.Day) - 1;
        if (off <= 0) return;
        Workouts = Math.Max(0, Workouts - off);
        if (Build < Shown) faded = true;
        rested = Time.StartOfDay(today, 1);
        if (Build < Shown) Shown = Build; // so it is news again when it comes back
    }

    public static bool Counts(Session s) => s.State == State.Finished && (s.Took ?? 0) >= Long;

    /// <summary>The new build, until Pip has shown it.</summary>
    public Build? News => Build > Shown ? Build : null;
    /// <summary>The smaller build Pip is back to, until it has said so.</summary>
    public Build? Loss => faded && News is null ? Build : null;
    public void Show() { Shown = Build; faded = false; }

    /// <summary>The build that is left tomorrow when nothing long happens today. Null when no build is at stake.</summary>
    public Build? Risk(double now) => Workouts > 0 && day < Time.StartOfDay(now) && Builds.After(Workouts - 1) is var after && after < Build ? after : null;

    public string Save() => Json.Write(w =>
    {
        w.WriteNumber("workouts", Workouts); w.WriteNumber("day", day); w.WriteNumber("count", count); w.WriteNumber("rested", rested); w.WriteBoolean("faded", faded);
        w.WriteNumber("shown", (int)Shown);
        w.WriteStartObject("seen"); foreach (var (id, t) in seen) w.WriteNumber(id, t); w.WriteEndObject();
    });
    public static Muscle Load(string? text)
    {
        using var parsed = text is null ? null : Json.Parse(Encoding.UTF8.GetBytes(text));
        JsonElement? d = parsed?.RootElement;
        var m = new Muscle { Workouts = (int)Math.Clamp(d.Number("workouts"), 0, 1e6), day = d.Number("day"), count = (int)Math.Clamp(d.Number("count"), 0, Daily), rested = d.Number("rested"), faded = d.IsTrue("faded"),
            Shown = (Build)(int)Math.Clamp(d.Number("shown"), 0, 3) };
        if (d.Object("seen") is { } seen) foreach (var p in seen.EnumerateObject()) if (p.Value.ValueKind == JsonValueKind.Number) m.seen[p.Name] = p.Value.GetDouble();
        return m;
    }
}
