namespace Blobkin.Core;

public enum Provider { Claude, Codex }
public enum State { Needs, Working, Finished, Idle }
/// <summary>Where the session runs, so Blobkin can bring that app forward.</summary>
public enum Place { ClaudeApp, CodexApp, Terminal }

public sealed record Session(string Id, Provider Provider, string Project, State State, string Detail, double Since, double Last)
{
    /// <summary>The name the app gives the session, if it has one.</summary>
    public string? Title { get; init; }
    public string Name => Title ?? Project;
    public Place? Place { get; init; }
    /// <summary>Stopped because a limit is used up. Waiting helps, the user cannot.</summary>
    public bool LimitReached { get; init; }
    /// <summary>How long the work took, for a finished session. Null when the start was not seen.</summary>
    public double? Took { get; init; }
    /// <summary>"is finished! It took 12 min."</summary>
    public string DoneWords => Took is >= Time.Minute and var t ? $"is finished! It took {Smalltalk.Ago(0, t)}." : "is finished!";
}

public sealed record Limit(Provider Provider, string Label, double Used, double ResetsAt, double Window, double At)
{
    public bool UsedSince { get; init; }
    public bool Estimated { get; init; }
    /// <summary>What is left right now. A window that has reset is full again.</summary>
    public double Left(double now) => now >= ResetsAt ? 100 : Math.Max(0, 100 - Used);
}

/// <summary>One answer from a model.</summary>
sealed record Use(double T, Provider Provider, string Project, double Output, double Cost);

public sealed record DayTokens(double Start, double Claude, double Codex)
{
    public double Total => Claude + Codex;
}

public sealed record ProjectTokens(string Name, double Output);

/// <param name="Week">Seven days, the last one is today. Counts what the models wrote (output tokens).</param>
/// <param name="Active">Providers used in the last 24 hours. Only these influence the mood.</param>
public sealed record Snapshot(double At, IReadOnlyList<Session> Sessions, IReadOnlyList<Limit> Limits, IReadOnlyList<DayTokens> Week,
    IReadOnlyList<ProjectTokens> Projects, IReadOnlyList<Provider> Active)
{
    /// <summary>What the cookie jar shows: the short window, which moves as you work. Once any limit is used up,
    /// that one, because nothing else counts until it refills.</summary>
    public Limit? Jar(Provider p, double now)
    {
        var mine = Limits.Where(l => l.Provider == p).ToList();
        return mine.Where(l => l.Left(now) < 1).MaxBy(l => l.ResetsAt) ?? mine.MinBy(l => l.Window);
    }
    /// <summary>Who has the fewest cookies left, when it is only a few. Goes by the jar on screen, so a week that runs
    /// low does not make a full jar look empty: the week has its own warning.</summary>
    public (Provider Provider, double Left)? Hungriest(double now)
    {
        var low = Active.Select(p => (Provider: p, Jar: Jar(p, now))).Where(x => x.Jar?.Left(now) < 20).ToList();
        if (low.Count == 0) return null;
        var (provider, jar) = low.MinBy(x => x.Jar!.Left(now));
        return (provider, jar!.Left(now));
    }
    /// <summary>The limit that runs out first for a provider.</summary>
    public Limit? Tightest(Provider p, double now) => Limits.Where(l => l.Provider == p).MinBy(l => l.Left(now));
}

public enum Mood { Happy, Focus, Wave, Cheer, Hungry, Nap }

public static class Moods
{
    /// <summary>How long Blobkin celebrates a finished session. Shorter while others still work, so Pip goes back to training.</summary>
    public const double Celebration = 10 * Time.Minute, QuickCheer = 20_000;

    public static Mood Of(Snapshot s, double now)
    {
        var working = s.Sessions.Any(x => x.State == State.Working);
        var cheer = working ? QuickCheer : Celebration;
        var left = s.Active.Select(p => s.Tightest(p, now)).OfType<Limit>().Select(l => l.Left(now)).ToList();
        return s.Sessions.Any(x => x.State == State.Needs && !x.LimitReached) ? Mood.Wave
            : left.Count > 0 && left.All(x => x < 1) ? Mood.Nap
            : s.Sessions.Any(x => x.State == State.Finished && now - x.Since < cheer) ? Mood.Cheer
            : s.Hungriest(now) is not null ? Mood.Hungry
            : working ? Mood.Focus
            : Mood.Happy;
    }
}
