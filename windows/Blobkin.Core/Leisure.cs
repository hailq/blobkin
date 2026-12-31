namespace Blobkin.Core;

/// <summary>What Pip does when nothing works and nothing waits. The last one comes after a long session: a towel and something to drink.</summary>
public enum Pastime { Read, Water, Yoyo, Dance, Doze, Rest }

/// <summary>Decides what Pip does with its free time. It stands around in between, so every activity stays a small surprise.</summary>
public sealed class Leisure
{
    /// <summary>How long it is calm before it starts, and how long it does something and nothing.</summary>
    public const double Wait = 60_000, Stay = 180_000, Pause = 90_000;
    /// <summary>Pip shows its muscles first, and then catches its breath until so long after the session ended.</summary>
    public const double Flex = Time.Minute, Breath = 4 * Time.Minute;
    double? since;

    public Pastime? Pick(bool calm, double t, int hour)
    {
        if (!calm) { since = null; return null; }
        var start = since ??= t;
        var e = t - start - Wait;
        if (e < 0) return null;
        var round = (int)(e / (Stay + Pause));
        if (e - round * (Stay + Pause) >= Stay) return null;
        // Late in the evening it nods off every other time.
        if (hour is >= 22 or < 6 && round % 2 == 0) return Pastime.Doze;
        // Not always the same one first.
        return (Pastime)(((long)(start / Time.Minute) + round) % 4);
    }

    /// <summary>Whether Pip still catches its breath: a workout ended, nothing else runs, and the flexing is over.</summary>
    public static bool Rests(IReadOnlyCollection<Session> sessions, double now, bool cheering)
    {
        if (sessions.Any(s => s.State == State.Working) || sessions.Where(Muscle.Counts).Max(s => (double?)s.Since) is not { } end) return false;
        // While the finished session still waits to be seen there is no need to hurry.
        return cheering ? now - end is >= Flex and < Moods.Celebration : now - end is >= 0 and < Breath;
    }
}
