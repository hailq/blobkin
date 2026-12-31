using System.Globalization;

namespace Blobkin.Core;

public enum Special { Birthday, HundredDays, NewYearsEve, NewYear, LunarNewYear, Valentine, Halloween, Christmas }

/// <summary>A day on which Pip dresses up.</summary>
public readonly record struct SpecialDay(Special Kind, int Years = 0)
{
    static readonly ChineseLunisolarCalendar moon = new();

    /// <param name="born">Pip's first day here. Pip's own days come before the holidays.</param>
    public static SpecialDay? On(double at, double? born, TimeZoneInfo? zone = null)
    {
        DateTime Day(double t) => TimeZoneInfo.ConvertTime(DateTimeOffset.UnixEpoch.AddMilliseconds(t), zone ?? TimeZoneInfo.Local).Date;
        var today = Day(at);
        if (born is { } b)
        {
            var first = Day(b);
            var years = today.Year - first.Year;
            // Adding years turns 29 February into the 28th when it has to.
            if (years > 0 && first.AddYears(years) == today) return new(Special.Birthday, years);
            if ((today - first).Days == 99) return new(Special.HundredDays);
        }
        if (today > moon.MinSupportedDateTime && today < moon.MaxSupportedDateTime && moon.GetMonth(today) == 1 && moon.GetDayOfMonth(today) <= 3) return new(Special.LunarNewYear);
        return (today.Month, today.Day) switch
        {
            (12, 31) => new(Special.NewYearsEve),
            (1, 1) => new(Special.NewYear),
            (2, 14) => new(Special.Valentine),
            (10, 31) => new(Special.Halloween),
            (12, >= 24 and <= 26) => new(Special.Christmas),
            _ => null,
        };
    }

    public bool Holiday => Kind is not (Special.Birthday or Special.HundredDays);
    /// <summary>A special day's costume covers the chosen hat until the day is over.</summary>
    public Hat Hat => Kind switch
    {
        Special.Birthday or Special.HundredDays => Hat.Party,
        Special.NewYearsEve or Special.NewYear => Hat.Topper,
        Special.LunarNewYear => Hat.Blossom,
        Special.Valentine => Hat.Hearts,
        Special.Halloween => Hat.Witch,
        _ => Hat.Santa,
    };
    public string Title => Kind switch
    {
        Special.Birthday => "It’s my birthday!",
        Special.HundredDays => "100 days together!",
        Special.NewYearsEve => "Happy New Year’s Eve!",
        Special.NewYear => "Happy New Year!",
        Special.LunarNewYear => "Happy Lunar New Year!",
        Special.Valentine => "Happy Valentine’s Day!",
        Special.Halloween => "Boo! Happy Halloween!",
        _ => "Merry Christmas!",
    };
    public string Text => Kind switch
    {
        Special.Birthday => Years == 1 ? "One year with you already. Thank you!" : $"{Years} years with you. Thank you!",
        Special.HundredDays => "Time flies with you.",
        Special.NewYearsEve => "One more sleep!",
        Special.NewYear => "Let’s make something good.",
        Special.LunarNewYear => "Luck and full cookie jars!",
        Special.Valentine => "You’re my favorite human.",
        Special.Halloween => "Trick or cookie?",
        _ => "Do you like my hat?",
    };
}

/// <summary>Counts quick clicks. Too many in a row make Pip dizzy.</summary>
public sealed class Spin
{
    public const int Limit = 8;
    public const double Gap = 1000;
    int clicks;
    double last = double.NegativeInfinity;
    public bool Click(double now)
    {
        clicks = now - last <= Gap ? clicks + 1 : 1;
        last = now;
        if (clicks < Limit) return false;
        clicks = 0;
        return true;
    }
}

/// <summary>Cookies given by hand. They are only for fun and have nothing to do with anyone's limits.</summary>
public sealed class Tummy
{
    /// <summary>So many in a row, and the first one is forgotten after a while.</summary>
    public const int Room = 3;
    public const double Rest = 600_000;
    readonly List<double> eaten = [];
    int total;
    /// <summary>How many cookies it was so far, or null when Pip is full.</summary>
    public int? Offer(double now)
    {
        eaten.RemoveAll(t => now - t >= Rest || t > now);
        if (eaten.Count >= Room) return null;
        eaten.Add(now);
        return ++total;
    }
}

/// <summary>A stretch of focus with a fixed end, so it stays right when the computer sleeps or Blobkin starts again.</summary>
public sealed record FocusTimer(int Minutes, double End)
{
    public enum Phase { Running, Finished, Missed }
    public static readonly int[] Choices = [15, 25, 50];
    /// <summary>A cheer that comes later than this makes no sense any more.</summary>
    public const double Grace = 600_000;

    public static FocusTimer From(int minutes, double now) => new(minutes, now + minutes * Time.Minute);
    public Phase At(double now) => now < End ? Phase.Running : now - End < Grace ? Phase.Finished : Phase.Missed;
    /// <summary>Whole minutes left, counting the one that has begun.</summary>
    public int Left(double now) => Math.Max(0, (int)Math.Ceiling((End - now) / Time.Minute));
    /// <summary>Milliseconds until <see cref="Left"/> changes or the time is up.</summary>
    public double NextChange(double now) => End - now is var s && s <= 0 ? 0 : s % Time.Minute is > 0 and var rest ? rest : Time.Minute;
}

/// <summary>Notices when someone leaves the computer for a while and comes back.</summary>
public sealed class Absence
{
    public const double Long = 300_000, Back = 60_000;
    public double? Since { get; private set; }
    /// <summary>Gone for sure, because the computer sleeps or is locked.</summary>
    public void Leave(double now) => Since ??= now;
    /// <param name="idle">Milliseconds without a key or the mouse.</param>
    /// <returns>The time of leaving, once, on the return from a long absence.</returns>
    public double? Look(double idle, double now)
    {
        if (idle >= Long) { Since ??= now - idle; return null; }
        if (Since is not { } s || idle >= Back) return null;
        Since = null;
        return now - s >= Long ? s : null;
    }
    /// <summary>One sentence for everything that happened. Null for a single thing, which gets its own bubble anyway.</summary>
    public static string? Words(int finished, int asking)
    {
        if (finished + asking <= 1) return null;
        var done = finished == 0 ? null : finished == 1 ? "1 is finished" : $"{finished} are finished";
        var ask = asking == 0 ? null : asking == 1 ? "1 has a question" : $"{asking} have questions";
        return string.Join(", ", new[] { done, ask }.OfType<string>()) + ".";
    }
}
