using Blobkin.Core;

namespace Blobkin;

/// <summary>One moment of a movement. <c>Turn</c> is in degrees, to the right.</summary>
readonly record struct Pose(double X = 0, double Y = 0, double Turn = 0, double Wide = 1, double Tall = 1)
{
    public Pose() : this(0) { }
    static double Soft(double a, double b, double c, double d, double k) =>
        b + 0.5 * k * (c - a + k * (2 * a - 5 * b + 4 * c - d + k * (3 * (b - c) + d - a)));
    /// <summary>A smooth way from b to c, coming from a and going on to d.</summary>
    public static Pose Between(Pose a, Pose b, Pose c, Pose d, double k) =>
        new(Soft(a.X, b.X, c.X, d.X, k), Soft(a.Y, b.Y, c.Y, d.Y, k), Soft(a.Turn, b.Turn, c.Turn, d.Turn, k), Soft(a.Wide, b.Wide, c.Wide, d.Wide, k), Soft(a.Tall, b.Tall, c.Tall, d.Tall, k));
}

/// <summary>A short reaction, on top of what Pip does anyway.</summary>
sealed record Move(double Seconds, Pose[] Poses, bool Stiff = false)
{
    public Pose At(double t)
    {
        var p = Math.Clamp(t / Seconds, 0, 1) * (Poses.Length - 1);
        var i = Math.Min((int)p, Poses.Length - 2);
        Pose P(int j) => Poses[Math.Clamp(j, 0, Poses.Length - 1)];
        return Stiff ? P((int)Math.Min(t / Seconds * Poses.Length, Poses.Length - 1)) : Pose.Between(P(i - 1), P(i), P(i + 1), P(i + 2), p - i);
    }
    /// <summary>Lands on another machine.</summary>
    public static readonly Move Swap = new(0.45, [new(Wide: 0.7, Tall: 0.6), new(Y: -12, Wide: 0.96, Tall: 1.08), new(Wide: 1.06, Tall: 0.93), new()]);
    /// <summary>Two proud pumps.</summary>
    public static readonly Move Pump = new(1.1, [new(), new(Wide: 1.06, Tall: 0.95), new(Wide: 0.99, Tall: 1.03), new(Wide: 1.07, Tall: 0.95), new(Tall: 1.02), new()]);
    /// <summary>No, thank you.</summary>
    public static readonly Move Shake = new(0.8, [new(), new(Turn: -4), new(Turn: 4), new(Turn: -3), new()]);
    /// <summary>Turns over in its sleep.</summary>
    public static readonly Move Stir = new(0.9, [new(), new(Wide: 1.03, Tall: 0.94), new(Turn: 2), new(Turn: -2), new()]);
}

/// <summary>How Pip reacts to a click, by friend and by where the click landed. Keep in step with Touch.swift.</summary>
static class Touch
{
    public enum Spot { Hat, Head, Face, Tummy }

    /// <param name="y">Measured in the drawing, from the top.</param>
    public static Spot At(double y, bool hat) => y < 58 && hat ? Spot.Hat : y < 82 ? Spot.Head : y < 132 ? Spot.Face : Spot.Tummy;

    public static string Giggle(string name, int n) => new[] { "Boop!", "Hee hee!", $"I’m {(name.Length == 0 ? "Pip" : name)}!", "Again, again!" }[n % 4];

    public static string Word(Friend f, Spot s, string name, int n, SpecialDay? day = null)
    {
        if (s == Spot.Hat && day is { } d) return d.Title;
        string[] words = (s, f) switch
        {
            (Spot.Hat, _) => ["Good day to you!", "Careful, my hat!", "Do you like it?"],
            (Spot.Head, Friend.Blob) => ["Mmm, pats!", "That’s nice.", "More, please!"],
            (Spot.Head, Friend.Cat) => ["Purrr…", "Prrrt!", "Behind the ears, please."],
            (Spot.Head, _) => ["Pat received.", "Mood: 110%", "Thank you, human."],
            (Spot.Tummy, Friend.Blob) => ["Hee hee!", "That tickles!", "Wobble wobble!"],
            (Spot.Tummy, Friend.Cat) => ["Mrrrp!", "Paws off!", "Okay, one more."],
            (Spot.Tummy, _) => ["Beep boop!", "Tickle detected.", "Ha. Ha. Ha."],
            (_, Friend.Cat) => ["Boop!", "Mew!", Giggle(name, 2), "Again, again!"],
            (_, Friend.Robot) => ["Boop!", "Bzzt!", Giggle(name, 2), "Again, again!"],
            _ => [Giggle(name, 0), Giggle(name, 1), Giggle(name, 2), Giggle(name, 3)],
        };
        return words[n % words.Length];
    }

    public static Move Reaction(Friend f, Spot s) => (s, f) switch
    {
        (Spot.Hat, _) => new(0.9, [new(), new(Turn: -9, Tall: 0.96), new(Turn: -9, Tall: 0.96), new(Turn: -2), new()]), // a polite bow
        (Spot.Head, Friend.Blob) => new(0.9, [new(), new(Wide: 1.06, Tall: 0.88), new(Wide: 0.99, Tall: 1.02), new(Wide: 1.05, Tall: 0.9), new(Tall: 1.01), new()]), // pressed down softly, twice
        (Spot.Head, Friend.Cat) => new(1.1, [.. Enumerable.Range(0, 23).Select(i => i is 0 or 22 ? new Pose() : new(X: i % 2 == 0 ? 1.3 : -1.3, Wide: 1.02, Tall: 0.96))]), // purring
        (Spot.Head, _) => new(0.8, [new(), new(Y: 3), new(), new(Y: 3), new()], true),
        (Spot.Tummy, Friend.Blob) => new(1, [new(), new(Wide: 1.08, Tall: 0.92), new(Wide: 0.92, Tall: 1.07), new(Wide: 1.05, Tall: 0.95), new(Wide: 0.97, Tall: 1.03), new(Wide: 1.02, Tall: 0.98), new()]), // jelly
        (Spot.Tummy, Friend.Cat) => new(0.6, [new(), new(X: -4, Y: -14, Turn: -6), new(X: -5, Y: -4, Turn: -3), new(X: -2), new()]), // jumps back a little
        (Spot.Tummy, _) => new(0.8, [new(), new(Turn: 5), new(Turn: -5), new(Turn: 5), new(Turn: -5), new()], true), // shaken in steps
        _ => new(0.5, [new(), new(Y: -18), new(Y: -26), new(Y: -18), new()]),
    };
}
