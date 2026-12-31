using System.Text;
using System.Text.Json;

namespace Blobkin.Core;

/// <summary>A little memory in the album. They come from moments together, never from tokens or streaks, and none can be lost.</summary>
public enum Sticker
{
    Boop, Cookie, Full, Dizzy, Shoo, Peek, Friends, Hat,
    Done, Answer, Both, Trio, Long, Door, Focus, Deep,
    Sweat, Run, Lift, Bike, Three, Toned, Strong, Mighty,
    Hello, Week, Month, Hundred, Rain, Holiday, DayOff, Year,
}

public static class Stickers
{
    /// <summary>Eight for each part of the album.</summary>
    public static readonly string[] Groups = ["Play", "Work", "Gym", "Days"];
    public static readonly Sticker[] All = Enum.GetValues<Sticker>();

    /// <summary>The name, how to get it, and what Pip remembers about it. In the order of the stickers.</summary>
    static readonly (string Title, string Hint, string Memory)[] words =
    [
        ("Boop!", "Click me. Go on!", "Our first boop. It still tickles."),
        ("Nom nom", "Right-click me on the desktop and give me a cookie.", "The first cookie you gave me."),
        ("So full", "How many cookies fit in me?", "Three cookies in a row. Best day ever."),
        ("Whoa…", "What happens when you click me very, very fast?", "You made everything spin!"),
        ("Oops, sorry", "Shake the pointer over me on the desktop.", "I was in your way, and I hopped."),
        ("Peekaboo", "Drag me to the edge of the screen.", "You can’t see me! Or can you?"),
        ("All three", "Let me be a blob, a cat and a robot.", "Blob, cat or robot, it’s always me."),
        ("Hat on", "Put a hat on me in Outfits.", "My first hat. Don’t I look good?"),
        ("We did it", "Finish a session while I’m around.", "The first work we finished together."),
        ("Good talk", "Answer a question from Claude.", "You had just the right answer."),
        ("Two pals", "Work with Claude and Codex on the same day.", "Claude and Codex, side by side."),
        ("Juggler", "Have three sessions working at once.", "Three at once, and nothing dropped."),
        ("Long haul", "Let one session work for an hour.", "A whole hour of work. Patience pays."),
        ("Right there", "Press “Show me” on a session.", "I showed you the way."),
        ("Glasses on", "Finish a focus timer.", "Nobody disturbed us."),
        ("Deep dive", "Finish a focus timer of 50 minutes.", "50 minutes under water."),
        ("First sweat", "Finish a session of 10 minutes or more.", "My very first workout."),
        ("On the run", "I run while a session runs commands.", "I ran and ran, and stayed right here."),
        ("Heavy metal", "I lift while a session edits files.", "One more rep! And one more."),
        ("Pedal power", "I cycle while a session searches.", "Wind in my face, all the way."),
        ("Full set", "Three workouts in one day.", "Three in one day. I slept so well."),
        ("Toned", "Train me until I’m toned.", "See that? That’s an arm!"),
        ("Strong", "Train me until I’m strong.", "I can open the cookie jar myself."),
        ("Mighty", "Train me until I’m mighty.", "Thank you, coach. We did this together."),
        ("Hello!", "Say hello to me.", "The day we met."),
        ("7 days", "Spend 7 days with me.", "Our first week."),
        ("30 days", "Spend 30 days with me.", "A whole month of us."),
        ("100 days", "Spend 100 days with me.", "Time flies with you."),
        ("Rainy day", "Pick your city in Settings and wait for rain.", "Good thing I had an umbrella."),
        ("Party time", "Look at me when I dress up for a holiday.", "We celebrated together."),
        ("Day off", "Take a day without Claude and Codex.", "A rest day. Worth one workout!"),
        ("One year", "Celebrate my first birthday with me.", "One year with you. Thank you!"),
    ];
    public static string Title(this Sticker s) => words[(int)s].Title;
    public static string Hint(this Sticker s) => words[(int)s].Hint;
    public static string Memory(this Sticker s) => words[(int)s].Memory;
    /// <summary>As the Mac app calls it.</summary>
    internal static string Id(this Sticker s) => JsonNamingPolicy.CamelCase.ConvertName(s.ToString());

    /// <summary>What Pip can tell just by looking around. Everything else, like a boop, happens in the moment.</summary>
    public sealed record Look(Snapshot Snapshot, int Days, double Met)
    {
        public bool Wet { get; init; }
        public bool Hat { get; init; }
        public bool Holiday { get; init; }
        public int Friends { get; init; } = 1;
        public int? Focused { get; init; }
        public Muscle Muscle { get; init; } = new();
        public Workout? Training { get; init; }
    }
    public static HashSet<Sticker> Seen(Look s)
    {
        HashSet<Sticker> found = [Sticker.Hello];
        void Add(Sticker x, bool ok) { if (ok) found.Add(x); }
        var week = s.Snapshot.Week;
        // Work from before we met does not count.
        var done = s.Snapshot.Sessions.Where(x => x.State == State.Finished && x.Since > s.Met).ToList();
        Add(Sticker.Done, done.Count > 0);
        Add(Sticker.Long, done.Exists(x => (x.Took ?? 0) >= Time.Hour));
        Add(Sticker.Trio, s.Snapshot.Sessions.Count(x => x.State == State.Working) >= 3);
        Add(Sticker.Both, week.Count > 0 && week[^1] is { Claude: > 0, Codex: > 0 });
        // Yesterday, seen from today, and only for someone who works with them otherwise.
        Add(Sticker.DayOff, s.Days >= 3 && week.Count == 7 && week[5].Total == 0 && week.Any(d => d.Total > 0));
        Add(Sticker.Week, s.Days >= 7); Add(Sticker.Month, s.Days >= 30); Add(Sticker.Hundred, s.Days >= 100); Add(Sticker.Year, s.Days >= 366);
        Add(Sticker.Rain, s.Wet); Add(Sticker.Hat, s.Hat); Add(Sticker.Holiday, s.Holiday); Add(Sticker.Friends, s.Friends >= 3);
        // What was reached once stays in the album, also when the muscles go.
        Add(Sticker.Sweat, s.Muscle.Workouts > 0); Add(Sticker.Three, s.Muscle.Today(s.Snapshot.At) >= Muscle.Daily);
        Add(Sticker.Toned, s.Muscle.Build >= Build.Toned); Add(Sticker.Strong, s.Muscle.Build >= Build.Strong); Add(Sticker.Mighty, s.Muscle.Build >= Build.Mighty);
        Add(Sticker.Run, s.Training == Workout.Run); Add(Sticker.Lift, s.Training == Workout.Lift); Add(Sticker.Bike, s.Training == Workout.Bike);
        Add(Sticker.Focus, s.Focused is not null); Add(Sticker.Deep, s.Focused >= 50);
        return found;
    }
}

/// <summary>Knows which questions were open, to notice an answer.</summary>
public sealed class Questions
{
    HashSet<string> open = [];
    /// <summary>True when a session that had a question goes on working.</summary>
    public bool Answered(IReadOnlyCollection<Session> sessions)
    {
        var went = sessions.Any(s => open.Contains(s.Id) && (s.State is State.Working or State.Finished));
        open = [.. sessions.Where(s => s.State == State.Needs && !s.LimitReached).Select(s => s.Id)];
        return went;
    }
}

/// <summary>What is in the album, and what Pip still has to tell or show.</summary>
public sealed class Collection
{
    /// <summary>When each sticker came. Names instead of numbers, so an older Blobkin keeps the stickers of a newer one.</summary>
    readonly Dictionary<string, double> got = [];
    readonly HashSet<string> told = [], looked = [];

    public double? Date(Sticker s) => got.TryGetValue(s.Id(), out var t) ? t : null;
    IEnumerable<Sticker> Mine => Stickers.All.Where(s => got.ContainsKey(s.Id()));
    public int Count => Mine.Count();
    /// <summary>Not looked at in the album yet.</summary>
    public List<Sticker> New => [.. Mine.Where(s => !looked.Contains(s.Id()))];
    /// <summary>The last one that came.</summary>
    public Sticker? Latest => Mine.Select(s => (Sticker?)s).Reverse().MaxBy(s => got[s!.Value.Id()]);
    internal bool Knows(string id) => got.ContainsKey(id);

    public bool Add(IEnumerable<Sticker> stickers, double now)
    {
        var more = false;
        foreach (var s in stickers) more |= got.TryAdd(s.Id(), now);
        return more;
    }

    /// <summary>What Pip says about stickers it has not mentioned. One sentence, however many there are.</summary>
    public (string Title, string Text)? News
    {
        get
        {
            var n = Mine.Where(s => !told.Contains(s.Id()) && !looked.Contains(s.Id())).ToList();
            if (n.Count == 0) return null;
            if (told.Count == 0 && looked.Count == 0) return ("I made a sticker album!", n.Count == 1 ? "The first sticker is in it." : $"{n.Count} stickers are in it already.");
            return n.Count == 1 ? ("A new sticker!", $"“{n[0].Title()}” is in our album.") : ($"{n.Count} new stickers!", "They’re in our album.");
        }
    }
    public void Tell() => told.UnionWith(got.Keys);
    public void Look() { looked.UnionWith(got.Keys); Tell(); }

    public string Save() => Json.Write(w =>
    {
        w.WriteStartObject("got"); foreach (var (id, t) in got) w.WriteNumber(id, t); w.WriteEndObject();
        w.WriteStartArray("told"); foreach (var id in told) w.WriteStringValue(id); w.WriteEndArray();
        w.WriteStartArray("looked"); foreach (var id in looked) w.WriteStringValue(id); w.WriteEndArray();
    });
    public static Collection Load(string? text)
    {
        var c = new Collection();
        using var parsed = text is null ? null : Json.Parse(Encoding.UTF8.GetBytes(text));
        JsonElement? d = parsed?.RootElement;
        if (d.Object("got") is { } got) foreach (var p in got.EnumerateObject()) if (p.Value.ValueKind == JsonValueKind.Number) c.got[p.Name] = p.Value.GetDouble();
        c.told.UnionWith(d.Texts("told")); c.looked.UnionWith(d.Texts("looked"));
        return c;
    }
}
