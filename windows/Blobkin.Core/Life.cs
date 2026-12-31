namespace Blobkin.Core;

/// <summary>Remembers how strong Pip is and what it trains right now.</summary>
public sealed class Gym(Settings settings)
{
    readonly Coach coach = new();
    (Workout What, double Until)? tried;

    /// <summary>Previews open every build and have a menu to try the workouts, so nobody has to train for days to see them.</summary>
    public static bool Preview { get; set; }

    public Muscle Muscle { get; private set; } = Muscle.Load(settings.Muscle);
    public Workout? Workout { get; private set; }
    public bool Trying => tried is not null;

    public Build Build => settings.Build is { } b && (Preview || b < Muscle.Build) ? b : Muscle.Build;
    public bool Locked(Build b) => b > Muscle.Build && !Preview;
    /// <summary>The strongest one keeps growing.</summary>
    public void Choose(Build b) { if (!Locked(b)) settings.Build = b == Muscle.Build ? null : b; }

    /// <param name="visible">What Pip does follows the sessions on show, and what it gains all that are not muted.</param>
    public void Look(IEnumerable<Session> visible, IEnumerable<Session> heard, double now, double clock)
    {
        if (tried?.Until <= clock) tried = null;
        var next = coach.Pick(visible, clock);
        Workout = tried is { } t ? t.What : next;
        Muscle.Train(heard, settings.Born, now);
        settings.Muscle = Muscle.Save();
    }
    public void Shown() { Muscle.Show(); settings.Muscle = Muscle.Save(); }
    public void Try(Workout w, double clock) => tried = (w, clock + Time.Minute);
    public void Stop() => tried = null;
    /// <summary>Tests start with some training.</summary>
    internal void Pretend(Muscle m) => Muscle = m;

    /// <summary>The next build and how far it is, for Outfits.</summary>
    public string Words(double now)
    {
        const string start = "I train while your AI works. Every session of 10 minutes or more is a workout";
        if (Muscle.Today(now) >= Muscle.Daily) return start + ". Three today, that’s enough for me!";
        if (Muscle.Risk(now) is { } less && Build == Muscle.Build) return $"{start}. One today, or I’m only {less.ToString().ToLowerInvariant()} tomorrow.";
        return Muscle.Missing is { } left ? $"{start}: {left} more until I’m {(Muscle.Build + 1).ToString().ToLowerInvariant()}. A day off costs one." : start + ". A day off costs one.";
    }
}

/// <summary>Remembers what Pip does while nothing works.</summary>
public sealed class FreeTime
{
    readonly Leisure leisure = new();
    (Pastime What, double Until)? tried;

    public Pastime? Pastime { get; private set; }
    public bool Trying => tried is not null;

    public void Look(Mood mood, IReadOnlyCollection<Session> heard, double now, double clock, int hour)
    {
        if (tried?.Until <= clock) tried = null;
        var next = leisure.Pick(mood == Mood.Happy, clock, hour);
        if (mood is Mood.Happy or Mood.Cheer && Leisure.Rests(heard, now, mood == Mood.Cheer)) next = Core.Pastime.Rest;
        Pastime = tried is { } t ? t.What : next;
    }
    public void Try(Pastime p, double clock) => tried = (p, clock + Time.Minute);
    public void Stop() => tried = null;
}

/// <summary>The focus timer: Pip puts on its glasses, lets only questions through, and cheers at the end.</summary>
public sealed class Focus(Settings settings)
{
    public const double Cheer = Time.Minute;
    double ended;

    /// <summary>Running now. Null when nobody is focusing.</summary>
    public FocusTimer? Timer => settings.Timer;
    /// <summary>Just finished, until the cheer is over or put away.</summary>
    public FocusTimer? Finished { get; private set; }

    public int? Left(double clock) => Timer?.Left(clock);
    public string LeftWords(double clock) => Left(clock) is { } n ? $"{n} min left" : "";

    public void Start(int minutes, double clock) { Finished = null; settings.Timer = FocusTimer.From(minutes, clock); }
    public void Stop() => settings.Timer = null;
    public void PutAway() => Finished = null;

    /// <summary>Looks at the clock. True once, when the time is up.</summary>
    /// <returns>And in how many milliseconds to look again, or null when nothing runs.</returns>
    public (bool Done, double? Again) Check(double clock)
    {
        if (Finished is not null && clock - ended >= Cheer) Finished = null;
        var done = false;
        if (Timer is { } t && t.At(clock) is not FocusTimer.Phase.Running and var phase)
        {
            // First the cheer, because everyone looks again as soon as the timer is gone.
            if (phase == FocusTimer.Phase.Finished) (Finished, ended, done) = (t, clock, true);
            settings.Timer = null;
        }
        return (done, Timer is { } u ? u.NextChange(clock) : Finished is null ? null : Math.Max(0, Cheer - (clock - ended)));
    }

    public const string DoneTitle = "Time’s up!";
    public static string Done(FocusTimer t) => $"{t.Minutes} minutes of focus done. Stretch a little!";
}

/// <summary>Collects the stickers.</summary>
public sealed class Album(Settings settings)
{
    readonly Questions questions = new();

    public Collection Stickers { get; } = Collection.Load(settings.Album);
    /// <summary>Made-up data stays without stickers, unless someone asks for some.</summary>
    public bool Still { get; set; }
    /// <summary>Something new is in it.</summary>
    public event Action? Changed;

    public (string Title, string Text)? News => Still ? null : Stickers.News;

    /// <summary>Something just happened.</summary>
    public void Add(Sticker s, double clock) => Add([s], clock);
    void Add(IEnumerable<Sticker> s, double clock)
    {
        if (Still || !Stickers.Add(s, clock)) return;
        settings.Album = Stickers.Save();
        Changed?.Invoke();
    }

    /// <summary>Looks around for the rest: work, days, weather, clothes.</summary>
    public void Look(Stickers.Look s, double clock)
    {
        if (Still) return;
        if (!settings.FriendsMet.Contains(settings.Friend)) settings.FriendsMet = [.. settings.FriendsMet, settings.Friend];
        var all = Core.Stickers.Seen(s with { Friends = settings.FriendsMet.Count });
        if (questions.Answered(s.Snapshot.Sessions)) all.Add(Sticker.Answer);
        Add(all, clock);
    }
    public void Told() { Stickers.Tell(); settings.Album = Stickers.Save(); }
    public void Opened() { Stickers.Look(); settings.Album = Stickers.Save(); Changed?.Invoke(); }
}
