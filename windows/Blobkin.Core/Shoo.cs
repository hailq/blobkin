namespace Blobkin.Core;

/// <summary>Recognizes a pointer shaken left and right over Pip.</summary>
public sealed class Shake
{
    public const int Turns = 4;
    public const double Within = 1200, Stride = 14;
    double? last;
    double far;
    int way;
    bool touched;
    readonly List<double> times = [];

    /// <param name="on">The pointer is over Pip, or crossed it since the last call.</param>
    /// <returns>True when it was a shake.</returns>
    public bool Move(double x, bool on, double now)
    {
        if (last is null) { last = far = x; touched = on; return false; }
        last = x;
        touched |= on;
        if (way == 0) { if (Math.Abs(x - far) >= Stride) { way = x > far ? 1 : -1; far = x; } return false; }
        if ((x - far) * way >= 0) { far = x; return false; }
        if (Math.Abs(x - far) < Stride) return false;
        // Turned around. The way there counts only if it went over Pip.
        way = -way; far = x;
        if (touched) times.Add(now); else times.Clear();
        touched = on;
        times.RemoveAll(t => now - t > Within);
        if (times.Count < Turns) return false;
        Forget();
        return true;
    }
    public void Forget() { last = null; far = 0; way = 0; touched = false; times.Clear(); }
}

/// <summary>What is worth a bubble while Pip hides: each finished session once, and low cookies once.</summary>
public sealed class Tidings
{
    public readonly record struct News(string? Finished, string? Low = null);
    HashSet<string>? heard;
    string? low;
    /// <summary>Everything here is known already, for example because Pip stood there and said it.</summary>
    public void Know(IEnumerable<string> finished, string? low) { Know(finished); this.low = low; }
    public void Know(IEnumerable<string> finished) => (heard ??= []).UnionWith(finished);
    /// <summary>The next news, or null. What was finished before the first call is old news.</summary>
    public News? Next(IReadOnlyCollection<string> finished, string? low)
    {
        heard ??= [.. finished];
        if (finished.FirstOrDefault(f => !heard.Contains(f)) is { } fresh) { heard.Add(fresh); return new(fresh); }
        var old = this.low;
        this.low = low;
        return low is null || low == old ? null : new(null, low);
    }
}

public enum Edge { Left, Right }

public static class Shoo
{
    static double Shared(double a1, double a2, double b1, double b2) => Math.Max(0, Math.Min(a2, b2) - Math.Max(a1, b1));

    /// <summary>The corner of the free screen where Pip covers least of the window in use. When several are as good, the one
    /// farthest from the pointer. Never the corner it is in already.</summary>
    /// <param name="dots">Pixels in one unit, on screens with bigger writing.</param>
    public static (double X, double Y) Corner(Area pip, Area free, Area? window, (double X, double Y) pointer, double dots = 1)
    {
        double m = 8 * dots, left = free.X + m, right = free.Right - pip.Width - m, low = free.Bottom - pip.Height - m, high = free.Y + m;
        (double X, double Y)[] all = [(left, low), (right, low), (left, high), (right, high)];
        var fresh = all.Where(o => Shared(o.X, o.X + pip.Width, pip.X, pip.Right) * Shared(o.Y, o.Y + pip.Height, pip.Y, pip.Bottom) == 0).ToArray();
        double Covered((double X, double Y) o) => window is not { } w ? 0 :
            Smalltalk.Round(Shared(o.X, o.X + pip.Width, w.X, w.Right) * Shared(o.Y, o.Y + pip.Height, w.Y, w.Bottom) / 100 / dots / dots);
        double Away((double X, double Y) o) => Math.Sqrt(Math.Pow(o.X + pip.Width / 2 - pointer.X, 2) + Math.Pow(o.Y + pip.Height / 2 - pointer.Y, 2));
        return (fresh.Length == 0 ? all : fresh).OrderBy(Covered).ThenByDescending(Away).First();
    }

    /// <summary>The nearer side of the screen where Pip can hide: no taskbar and no second screen there.</summary>
    public static Edge? Side(Area pip, Area screen, Area free, IReadOnlyCollection<Area> others)
    {
        var near = pip.Middle < free.Middle ? Edge.Left : Edge.Right;
        var other = near == Edge.Left ? Edge.Right : Edge.Left;
        return Open(near, screen, free, others) ? near : Open(other, screen, free, others) ? other : null;
    }
    static bool Open(Edge e, Area screen, Area free, IReadOnlyCollection<Area> others)
    {
        var x = e == Edge.Left ? screen.X : screen.Right;
        return Math.Abs((e == Edge.Left ? free.X : free.Right) - x) < 1
            && !others.Any(o => o.Y < screen.Bottom && o.Bottom > screen.Y && Math.Abs((e == Edge.Left ? o.Right : o.X) - x) < 2);
    }
    /// <summary>The edge Pip is pushed against, with the middle of its body at <paramref name="x"/>. Null when it is not, or cannot hide there.</summary>
    public static Edge? Pushed(double x, Area screen, Area free, IReadOnlyCollection<Area> others, double dots = 1)
    {
        Edge? e = x < screen.X + 32 * dots ? Edge.Left : x > screen.Right - 32 * dots ? Edge.Right : null;
        return e is { } side && Open(side, screen, free, others) ? e : null;
    }
}

/// <summary>How Pip stands at one moment: the top left corner of its window, and how its body is stretched and turned.</summary>
public readonly record struct Stance(double X, double Y, double Turn = 0, double Wide = 1, double Tall = 1);

/// <summary>Pip hopping from one place to another: a crouch, a few hops that lean into the way, and a soft landing. In units, not pixels.</summary>
public sealed class Walk
{
    const double Crouch = 0.14, Landing = 0.3;
    readonly (double X, double Y) from, to;
    readonly int hops;
    readonly double height, way;

    public Walk((double X, double Y) from, (double X, double Y) to)
    {
        (this.from, this.to) = (from, to);
        var far = Math.Sqrt(Math.Pow(to.X - from.X, 2) + Math.Pow(to.Y - from.Y, 2));
        hops = Math.Clamp((int)Math.Ceiling(far / 190), 1, 6);
        var each = far / hops;
        way = hops * (0.24 + Math.Min(0.12, each / 2500));
        height = Math.Min(62, 14 + each * 0.24);
    }
    public double Seconds => Crouch + way + Landing;

    public Stance At(double t)
    {
        if (t < Crouch)
        {
            var k = Math.Sin(Math.Max(0, t) / Crouch * Math.PI / 2);
            return new(from.X, from.Y, 0, 1 + 0.08 * k, 1 - 0.13 * k);
        }
        if (t >= Crouch + way)
        {
            // Lands softly and swings out.
            double k = Math.Min(1, (t - Crouch - way) / Landing), s = Math.Cos(k * 3 * Math.PI) * Math.Pow(1 - k, 2);
            return new(to.X, to.Y, 0, 1 + 0.08 * s, 1 - 0.13 * s);
        }
        double p = (t - Crouch) / way, u = p * hops % 1;
        // Slower at both ends, but always on the move.
        double e = 0.45 * p + 0.55 * p * p * (3 - 2 * p), air = 4 * u * (1 - u), ground = Math.Pow(Math.Abs(2 * u - 1), 3.5);
        var side = Math.Clamp((to.X - from.X) / 120, -1, 1);
        return new(from.X + (to.X - from.X) * e, from.Y + (to.Y - from.Y) * e - height * air, 9 * side * air, 1 + 0.08 * ground - 0.04 * air, 1 - 0.13 * ground + 0.06 * air);
    }

    /// <summary>Goes a little too far and comes back, like something soft. 0 at the start, 1 at the end.</summary>
    public static double Springy(double k)
    {
        double c = 1.3, x = Math.Clamp(k, 0, 1) - 1;
        return 1 + (c + 1) * x * x * x + c * x * x;
    }
}
