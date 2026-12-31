using System.Globalization;

namespace Blobkin.Core;

public enum Offer { Show, Open }

/// <summary>Something Pip can tell when it is clicked.</summary>
public sealed record Fact(string? Title, string Text, Offer? Offer = null, Session? Session = null);

public static class Smalltalk
{
    internal static long Round(double x) => (long)Math.Round(x, MidpointRounding.AwayFromZero);

    public static string Ago(double since, double now)
    {
        var m = (long)(Math.Max(0, now - since) / Time.Minute);
        return m < 1 ? "just now" : m < 60 ? $"{m} min" : $"{m / 60} h {m % 60} min";
    }

    public static string Compact(double n)
    {
        if (n < 1000) return $"{(long)n}";
        if (n < 999_500) return $"{Round(n / 1000)}K";
        var x = n / 1e6;
        // Exactly in the middle goes to the even digit, as on the Mac: 1.25 is "1.2".
        if (x * 4 == Math.Floor(x * 4)) x = Math.Round(x, 1, MidpointRounding.ToEven);
        return x.ToString("F1", CultureInfo.InvariantCulture) + "M";
    }

    /// <summary>Everything worth telling, the most useful first. <c>s.Sessions</c> holds only the sessions still on show.
    /// An empty list means there is nothing to say but a giggle. <paramref name="focus"/> is the minutes left on the focus timer,
    /// <paramref name="clock"/> writes a refill time.</summary>
    public static List<Fact> Facts(Snapshot s, double now, Func<double, string> clock, Weather? weather = null, bool fahrenheit = false, int? focus = null)
    {
        var busy = s.Sessions.Where(x => x.State == State.Working).OrderBy(x => x.Since).ToList();
        var facts = s.Sessions.Where(x => x.State == State.Needs && !x.LimitReached).Select(x => new Fact(x.Name, x.Detail, Offer.Show, x)).ToList();
        if (focus is { } f) facts.Add(new("Focusing", $"{f} min left"));
        facts.AddRange(s.Sessions.Where(x => x.State == State.Finished).Select(x => new Fact(x.Name, x.DoneWords, Offer.Show, x)));

        var jars = s.Active.Select(p => s.Jar(p, now)).OfType<Limit>().OrderBy(l => l.Left(now)).ToList();
        facts.AddRange(jars.Where(l => l.Left(now) < 20).Select(l => Cookies(l, now, clock)));
        if (busy.Count > 0)
        {
            var b = busy[0];
            var time = Ago(b.Since, now);
            facts.Add(busy.Count == 1 ? new(b.Name, $"{b.Detail}, {time}", Offer.Open)
                : new($"{busy.Count} are busy", $"{b.Name}: {b.Detail[..1].ToLowerInvariant()}{b.Detail[1..]}, {time}", Offer.Open));
        }
        // On a calm day the weather comes first.
        var calm = facts.Count == 0;
        var sky = weather is { } w ? new Fact(null, w.Words(fahrenheit) + (w.Wet || w.Kind == WeatherKind.Snow || w.Rain is not >= 40 ? "" : $". Rain today: {w.Rain}%")) : null;
        if (calm && sky is not null) facts.Add(sky);
        facts.AddRange(jars.Where(l => l.Left(now) >= 20).Select(l => Cookies(l, now, clock)));
        var tokens = s.Week.Sum(d => d.Total);
        if (tokens > 0) facts.Add(new("This week", $"{Compact(tokens)} tokens written, {Compact(s.Week[^1].Total)} today", Offer.Open));
        if (!calm && sky is not null) facts.Add(sky);
        return facts;
    }

    static Fact Cookies(Limit l, double now, Func<double, string> clock)
    {
        double left = l.Left(now), n = Round(left / 10);
        var more = now < l.ResetsAt ? $", more at {clock(l.ResetsAt)}" : "";
        var text = left < 1 ? "Out of cookies" + more : left > 95 ? "The cookie jar is full" : n < 1 ? "Only crumbs left" + more : $"{n} {(n == 1 ? "cookie" : "cookies")} left{more}";
        return new(l.Provider.ToString(), text, Offer.Open);
    }
}
