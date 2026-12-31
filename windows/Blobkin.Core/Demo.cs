using static Blobkin.Core.Time;

namespace Blobkin.Core;

/// <summary>Made-up data for pictures, tests and for trying each mood: Blobkin --demo wave</summary>
public static class Demo
{
    public static Snapshot Of(Mood mood, double now)
    {
        Session S(string name, State state, string detail, double minutes, Provider p = Provider.Claude) =>
            new(name, p, name, state, detail, now - minutes * Minute, now) { Place = p == Provider.Claude ? Place.ClaudeApp : Place.CodexApp };
        var work = S("docs-site", State.Working, "Editing files", 6);
        Session[] sessions = mood switch
        {
            Mood.Focus or Mood.Hungry => [work, S("billing-api", State.Working, "Working", 21, Provider.Codex)],
            Mood.Wave => [S("storefront", State.Needs, "Wants to run a command", 3), work],
            Mood.Cheer => [work, S("mobile-app", State.Finished, "Finished", 0.2, Provider.Codex) with { Took = 12 * Minute }],
            _ => [],
        };
        var used = mood switch { Mood.Happy => 8, Mood.Hungry => 86, Mood.Nap => 100, _ => 42 };
        (double, double)[] week = [(210, 90), (340, 120), (180, 260), (60, 20), (30, 0), (420, 150), (290, 110)];
        return new(now, sessions,
            [
                new(Provider.Claude, "5 hours", used, now + 140 * Minute, 5 * Hour, now) { Estimated = true },
                new(Provider.Claude, "Week", 31, now + 3 * Day, 7 * Day, now),
                new(Provider.Codex, "5 hours", mood == Mood.Nap ? 100 : 35, now + 205 * Minute, 5 * Hour, now),
            ],
            [.. week.Select((d, i) => new DayTokens(StartOfDay(now, 6 - i), d.Item1 * 1000, d.Item2 * 1000))],
            [new("billing-api", 620_000), new("docs-site", 540_000), new("mobile-app", 430_000)], [Provider.Claude, Provider.Codex]);
    }
}
