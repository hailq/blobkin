namespace Blobkin.Core;

/// <summary>What Pip says in its bubble.</summary>
public sealed record Say(string Text, string? Title = null, string? Button = null, string? Also = null, Session? Session = null);

/// <summary>Decides what Pip shows and says, from the latest snapshot and what the person chose.</summary>
public sealed class Desk(Settings settings, double started)
{
    /// <summary><c>told</c> was part of "Welcome back" already.</summary>
    readonly HashSet<string> dismissed = [], announced = [], told = [];

    public Snapshot? Snapshot { get; set; }
    public Gym Gym { get; } = new(settings);
    public FreeTime Free { get; } = new();
    public Focus Focus { get; } = new(settings);
    public Album Album { get; } = new(settings);

    /// <summary>One state of one session. A new question in the same session is something new.</summary>
    public static string Key(Session s) => $"{s.Id}@{(long)s.Since}";

    /// <summary>Everything except the muted projects. For Pip, those do not exist.</summary>
    public IEnumerable<Session> Heard => Snapshot?.Sessions.Where(s => !settings.Muted.Contains(s.Project)) ?? [];

    /// <summary>Sessions worth a line: waiting, working, or finished within the last hour and not put away.</summary>
    public List<Session> Visible(double now) =>
        [.. Heard.Where(s => s.State != State.Idle && (s.State != State.Finished || now - s.Since < Time.Hour) && !dismissed.Contains(Key(s)))];

    static bool Asks(Session s) => s.State == State.Needs && !s.LimitReached;
    public int Waiting(double now) => Visible(now).Count(Asks);
    public Session? Question(double now) => Visible(now).Find(Asks);

    public Mood Mood(double now)
    {
        if (Snapshot is not { } s) return Core.Mood.Nap;
        var mood = Moods.Of(s with { Sessions = Visible(now) }, now);
        // Questions always win. Everything else waits until the focus timer is done.
        if (mood == Core.Mood.Wave) return mood;
        if (Focus.Timer is not null || Gym.Trying) return Core.Mood.Focus;
        return Free.Trying ? Core.Mood.Happy : Focus.Finished is not null ? Core.Mood.Cheer : mood;
    }

    /// <summary>What Pip trains right now. While someone focuses with the timer it stays at the desk, too.</summary>
    public Workout? Workout(double now) => Mood(now) == Core.Mood.Focus && Focus.Timer is null ? Gym.Workout : null;
    /// <summary>A long piece of work was finished: time to show some muscle.</summary>
    public bool Victory(double now) => Mood(now) == Core.Mood.Cheer && Focus.Finished is null && Visible(now).Exists(s => Muscle.Counts(s) && now - s.Since < Leisure.Flex);
    /// <summary>What Pip does with its free time right now.</summary>
    public Pastime? Pastime(double now) => Mood(now) is Core.Mood.Happy or Core.Mood.Cheer && Focus.Timer is null && Focus.Finished is null && !Victory(now) ? Free.Pastime : null;

    /// <summary>Looks at everything that follows from the latest snapshot.</summary>
    /// <param name="clock">The time on the wall. Made-up data stands still, but Pip does not.</param>
    public void Look(double now, double clock, int hour, Weather? weather = null, SpecialDay? day = null)
    {
        if (Snapshot is not { } s) return;
        Gym.Look(Visible(now), Heard, now, clock);
        Free.Look(Mood(now), [.. Heard], now, clock, hour);
        Album.Look(new(s with { Sessions = [.. Heard] }, settings.Days(clock), settings.Born)
        {
            Wet = weather?.Wet == true, Hat = settings.Hat != Hat.None, Holiday = day?.Holiday == true, Focused = Focus.Finished?.Minutes, Muscle = Gym.Muscle,
            Training = Gym.Trying ? null : Workout(now), // trying one out does not count
        }, clock);
    }

    public void Dismiss(Session s) => dismissed.Add(Key(s));
    public void Told(IEnumerable<Session> sessions) => told.UnionWith(sessions.Select(Key));
    /// <summary>"Only a few Claude cookies left.", but only when it is true.</summary>
    public string? LowWords(double now) => Snapshot?.Hungriest(now) is null ? null : HungryWords(now);
    public void Mute(string project, bool on)
    {
        var others = settings.Muted.Where(p => p != project);
        settings.Muted = [.. on ? others.Append(project) : others];
    }

    /// <summary>"Only a few Claude cookies left."</summary>
    public string HungryWords(double now) => Snapshot?.Hungriest(now) switch
    {
        null => "Only a few cookies left.",
        (var p, < 1) => $"{p} is out of cookies.",
        var (p, _) => $"Only a few {p} cookies left.",
    };

    /// <summary>What Pip says by itself, without being clicked.</summary>
    /// <param name="canShow">Whether the app of a session can be brought forward.</param>
    /// <param name="hiding">Pip is behind the edge, where it says less.</param>
    public Say? Words(double now, Func<Session, bool> canShow, bool hiding = false)
    {
        if (Question(now) is { } q) return new(q.Detail, q.Name, canShow(q) ? "Show me" : "Got it", Session: q);
        if (Focus.Timer is not null || hiding) return null;
        if (Focus.Finished is { } t) return new(Focus.Done(t), Focus.DoneTitle, "Got it");
        // Quiet mode keeps only the questions.
        if (settings.Quiet || Mood(now) is Core.Mood.Wave or Core.Mood.Nap) return null;
        if (Visible(now).Find(s => s.State == State.Finished && now - s.Since < Moods.Celebration && !told.Contains(Key(s))) is not { } d) return null;
        return Finished(d, canShow);
    }
    public static Say Finished(Session d, Func<Session, bool> canShow)
    {
        var there = canShow(d);
        return new(d.DoneWords, d.Name, there ? "Show me" : "Got it", there ? "Got it" : null, d);
    }

    /// <summary>Which questions deserve a notification now, which ones were answered since, and in how many
    /// milliseconds to look again. Questions answered within a few seconds are not worth a tap on the shoulder.</summary>
    public (List<Session> New, List<string> Answered, double? Again) Announce(double now)
    {
        var waiting = Heard.Where(s => Asks(s) && !dismissed.Contains(Key(s))).ToList();
        var keys = waiting.Select(Key).ToHashSet();
        var answered = announced.Where(k => !keys.Contains(k)).ToList();
        announced.IntersectWith(keys);
        var fresh = new List<Session>();
        double? again = null;
        if (settings.Notify)
            foreach (var q in waiting.Where(q => q.Since > started && !announced.Contains(Key(q))))
            {
                if (now - q.Since is < 3000 and var age) { again = Math.Min(again ?? 3100, 3100 - Math.Max(0, age)); continue; }
                announced.Add(Key(q));
                fresh.Add(q);
            }
        return (fresh, answered, again);
    }

    /// <summary>What to do when a provider is here but its limits are not. Null when it is not on this computer.</summary>
    public (string Title, string Text)? Hint(Provider p, Places places, bool offer = false, bool noLimits = false)
    {
        var active = Snapshot?.Active.Contains(p) == true;
        if (p == Provider.Claude ? settings.HidClaudeHint : settings.HidCodexHint) return null;
        if (!active && !Directory.Exists(Path.GetDirectoryName(p == Provider.Claude ? places.Claude : places.Codex))) return null;
        return p == Provider.Claude
            ? ("I can’t see Claude’s cookies yet", offer ? "My helper would show me. You can switch it on in Settings."
                : noLimits ? "Claude Code has room for one status line, and I can’t share yours. Questions and finished work still reach me."
                : "Open a new terminal window, start claude and say hi. The desktop app doesn’t tell me, so I need this now and then.")
            : ("I can’t see Codex’s cookies yet", active ? "They should come with its next answer." : "Give Codex a task on this PC, and they’ll show up. There’s nothing to set up.");
    }
}
