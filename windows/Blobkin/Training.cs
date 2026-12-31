using Avalonia;
using Avalonia.Media;
using Blobkin.Core;
using static System.Math;

namespace Blobkin;

/// <summary>Draws an arm from the shoulder to the hand.</summary>
delegate void Arm(Pencil p, double x1, double y1, double x2, double y2);

/// <summary>The machines, and how the body moves on them. Keep in step with Training.swift. Everything is in the same 200 by 200 space as Pip.</summary>
static class Training
{
    const uint Ink = 0x3a1c38;

    /// <summary>One round of the animation. It ends the way it began.</summary>
    public static double Seconds(this Workout w) => w switch { Workout.Run => 0.7, Workout.Lift => 2.6, _ => 1.2 };
    /// <summary>0 to 1 in the round. A still picture shows a good moment.</summary>
    public static double Phase(this Workout w, double? time) => time is { } t ? t / w.Seconds() % 1 : w == Workout.Lift ? 0.5 : 0.12;
    public static double Soft(double x) { x = Clamp(x, 0, 1); return x * x * (3 - 2 * x); }

    /// <summary>How far up the weights are: a dip to gather strength, a quick push, a shaky moment at the top, slowly down again.</summary>
    static double Up(double p) => p switch
    {
        < 0.12 => -0.09 * Soft(p / 0.12),
        < 0.34 => -0.09 + 1.13 * Soft((p - 0.12) / 0.22),
        < 0.42 => 1.04 - 0.04 * Soft((p - 0.34) / 0.08),
        < 0.62 => 1,
        < 0.94 => 1 - Soft((p - 0.62) / 0.32),
        _ => 0,
    };
    /// <summary>The hardest part of a lift, with the eyes shut.</summary>
    public static bool Strains(double p) => p is >= 0.1 and < 0.36;
    /// <summary>The trembling at the top.</summary>
    static double Shake(double p) => p is >= 0.40 and < 0.64 ? 1.3 * Sin(p * 60 * PI) * Sin((p - 0.40) / 0.24 * PI) : 0;
    /// <summary>Where a running foot is: flat and backwards with the belt, then up behind and forward through the air.</summary>
    static (double X, double Y, double Tip) Foot(double p)
    {
        p %= 1;
        if (p < 0.5) return (25 - 100 * p, 0, 0);
        var u = (p - 0.5) * 2;
        return (-25 + 50 * Soft(u), -21 * Sin(Pow(u, 0.75) * PI), 48 * (1 - Soft(u * 1.25)) * Min(1, u * 6) - 14 * Max(0, u - 0.7) / 0.3);
    }

    /// <summary>Puts the body in its place on the machine.</summary>
    public static Pencil Place(this Workout it, Pencil a, double p)
    {
        double w = p * 2 * PI, hop = Cos(p * 4 * PI);
        return (it switch
        {
            // Lowest when a foot carries the weight, highest between two steps, soft like jelly.
            Workout.Run => a.Move(90, 150 - 6 * hop).Turn(8 + 2.5 * Sin(w)).Scale(0.72 * (1 - 0.035 * hop), 0.72 * (1 + 0.045 * hop)),
            Workout.Lift => a.Move(100 + Shake(p), 180).Scale(0.8 * (1.06 - 0.07 * Up(p)), 0.8 * (0.90 + 0.12 * Up(p))),
            // Rocks from pedal to pedal.
            _ => a.Move(94 + 2.5 * Sin(w), 119 - 2 * Cos(w * 2)).Turn(7 + 5 * Sin(w)).Scale(0.66, 0.66 * (1 + 0.02 * Cos(w * 2))),
        }).Move(-100, -178);
    }

    /// <summary>Behind Pip. <paramref name="g"/> stands still, <paramref name="a"/> moves with the body.</summary>
    public static void Behind(this Workout it, Pencil g, Pencil a, double p, Coat coat, Build build, Arm arm)
    {
        var turn = p * 2 * PI;
        switch (it)
        {
            case Workout.Run:
                g.Line("M178 172L186 98", 0x5f57bd, 9);
                var top = g.Move(184, 92).Turn(-18);
                top.Box(-17, -9, 34, 18, 6, 0x7f78dd); top.Box(-11, -4, 15, 8, 2.5, 0xc9fff0);
                g.Box(10, 174, 180, 13, 6.5, Ink);
                // The belt is exactly as fast as the foot on it.
                for (var i = 0; i < 12; i++)
                {
                    var x = 20 + (i * 25 - 100 * p + 200) % 150;
                    if (x < 172) g.Line($"M{x} 180.5H{Min(178, x + 9)}", 0x7a5f92, 3.5);
                }
                foreach (var (k, c) in new[] { (0.5, coat.Shade()), (0, coat.Body()) })
                {
                    var f = Foot(p + k);
                    double hx = k == 0 ? 82 : 100, hy = 144 - 6 * Cos(p * 4 * PI), x = 92 + f.X, y = 167 + f.Y;
                    // The knee points forward, more so when the foot is up.
                    g.Line($"M{hx} {hy}Q{(hx + x) / 2 + 9 - f.Y * 0.5} {(hy + y) / 2 - 1} {x} {y}", c, 12);
                    g.Move(x, y).Turn(f.Tip).Oval(5.5, 0, 13.5, 7, c);
                }
                // Arms go against the legs.
                var s = Cos(turn);
                arm(a, 38, 122, 16 + 8 * s, 116 + 26 * s); arm(a, 162, 122, 184 - 8 * s, 116 - 26 * s);
                break;
            case Workout.Lift:
            {
                double y = 26 - 56 * Up(p), tilt = Shake(p) * 1.4, disc = 21 + 4 * (int)build;
                // The bar bends a little under the weight, more when it is pushed.
                var bend = Strains(p) ? 9 * Sin((p - 0.1) / 0.26 * PI) : 1.5;
                a.Line($"M-14 {y + bend - tilt}Q100 {y - bend} 214 {y + bend + tilt}", 0xb9a9c9, 8);
                foreach (var side in new[] { -1, 1 })
                    foreach (var (x, h, c) in new[] { (108, disc * 0.68, 0x9d3a57u), (95, disc, 0xef6f8fu) }) a.Box(100 + side * x - 7, y + bend + side * tilt - h, 14, 2 * h, 5, c);
                foreach (var (x1, x2, c) in new[] { (38, 30, coat.Body()), (162, 170, coat.Shade()) })
                {
                    // The elbows go out when the weight comes down.
                    var o = (1 - Up(p)) * (x1 < 100 ? -24 : 24);
                    a.Line($"M{x1} 116Q{x1 + o} {(116 + y) / 2} {x2} {y}", c, 17 + 3.5 * (int)build);
                }
                break;
            }
            default:
                // Wind in the back, and the road going by.
                foreach (var (i, y) in new[] { 52, 80, 108 }.Index()) { var k = (p * 2 + i * 0.37) % 1; g.Fade(Sin(k * PI) * 0.9).Line($"M{44 - 44 * k} {y}h{-8 - 10 * Sin(k * PI)}", 0xffffff, 4); }
                for (var i = 0; i < 5; i++)
                {
                    var x = -4 + (i * 44 - 220 * p + 440) % 220;
                    g.Fade(Clamp(Min(x + 4, 208 - x) / 24, 0, 1) * 0.45).Line($"M{x} 187.5h15", 0x7a5f92, 3.5);
                }
                foreach (var x in new[] { 42, 158 })
                {
                    var wheel = g.Move(x, 154).Turn(p * 420);
                    wheel.Dot(0, 0, 27, 0xffffff, 0.35);
                    for (var k = 0; k < 3; k++) wheel.Turn(k * 60).Line("M0 -25V25", 0xb9a9c9, 2.2);
                    wheel.Ring(0, 0, 27, Ink, 6);
                }
                Pedal(g, turn + PI, 108, coat.Shade());
                g.Line("M42 154L74 118H144L98 154M74 118L98 154M144 118L158 154M147 126L138 98H150", 0xef6f8f, 6.5);
                g.Line("M70 116H86", Ink, 8);
                // Holds on to the handlebar, whatever the body does.
                var hand = OnBody(p, 146, 100);
                arm(a, 160, 126, hand.X, hand.Y);
                break;
        }
    }

    /// <summary>A place on the bike, seen from the rocking body. Undoes what Place does.</summary>
    static Point OnBody(double p, double qx, double qy)
    {
        double w = p * 2 * PI, r = -(7 + 5 * Sin(w)) * PI / 180, x = qx - 94 - 2.5 * Sin(w), y = qy - 119 + 2 * Cos(w * 2);
        return new((x * Cos(r) - y * Sin(r)) / 0.66 + 100, (x * Sin(r) + y * Cos(r)) / (0.66 * (1 + 0.02 * Cos(w * 2))) + 178);
    }

    static void Pedal(Pencil g, double w, double hip, uint c)
    {
        double x = 98 + 13 * Cos(w), y = 154 + 13 * Sin(w);
        g.Line($"M98 154L{x} {y}", Ink, 4.5);
        g.Line($"M{hip} 114Q{hip + 22 - (y - 154) * 0.5} {(112 + y) / 2 - 2} {x} {y - 3}", c, 11);
        g.Oval(x + 3.5, y - 1, 11.5, 6, c);
    }

    /// <summary>In front of Pip.</summary>
    public static void Before(this Workout it, Pencil g, Pencil a, double p, Coat coat)
    {
        if (it == Workout.Bike) { Pedal(g, p * 2 * PI, 84, coat.Body()); return; }
        // Drops of sweat, flying off to both sides.
        for (var i = 0; i < 3; i++)
        {
            var k = (p * (it == Workout.Lift ? 2 : 1) + i / 3.0) % 1;
            var left = i != 1;
            a.Fade(1 - k).Move(left ? 40 - 30 * k : 160 + 26 * k, 74 + i * 7 - 26 * k + 34 * k * k).Turn(left ? 50 : -50).Fill("M0 -9Q9 4 0 7Q-9 4 0 -9Z", 0x6fb6f2);
        }
    }

    /// <summary>The headband, for a head without a hat. It is cut off where the body ends.</summary>
    public static void Band(Pencil a, Geometry body)
    {
        using var cut = a.Clip(body);
        a.Fill("M20 74Q100 52 180 74V88Q100 66 20 88Z", 0xef6f8f);
        a.Fill("M20 79Q100 57 180 79V83Q100 61 20 83Z", 0xffffff, 0.85);
    }

    // MARK: How each build changes the drawing. The head stays the same, so every hat fits.

    public static double ArmWidth(this Build b) => b switch { Build.Soft => 17, Build.Toned => 20, Build.Strong => 24, _ => 29 };
    /// <summary>How far the shoulders move out.</summary>
    public static double Wide(this Build b) => b switch { Build.Soft => 0, Build.Toned => 1, Build.Strong => 5, _ => 8 };
    public static double Biceps(this Build b) => b switch { Build.Strong => 15, Build.Mighty => 19, _ => 0 };
    /// <summary>Chest and shoulders behind the round body. Runs the same way around as the body, so both make one shape.</summary>
    public static string Chest(this Build b) => b switch
    {
        Build.Toned => "M44 92H156Q176 96 175 120Q172 148 150 162H50Q28 148 25 120Q24 96 44 92Z",
        Build.Strong => "M46 86H154Q184 90 183 116Q178 146 150 164H50Q22 146 17 116Q16 90 46 86Z",
        Build.Mighty => "M44 80H156Q194 84 192 114Q184 148 150 168H50Q16 148 8 114Q6 84 44 80Z",
        _ => "",
    };
    public static void Lines(this Build b, Pencil c, uint color)
    {
        if (b < Build.Strong) return;
        c.Line(b == Build.Mighty ? "M72 149Q87 160 100 150Q113 160 128 149M100 151V172M86 166h28" : "M72 149Q87 160 100 150Q113 160 128 149", color, 4);
    }
    public static string Brag(int n) => (n % 3) switch { 0 => "Check these out!", 1 => "Strong, right?", _ => "All hard work!" };
}
