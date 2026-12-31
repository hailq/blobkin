using Avalonia;
using Blobkin.Core;
using static System.Math;

namespace Blobkin;

/// <summary>The things Pip plays with in its free time, and how the body moves. Keep in step with FreeTime.swift.</summary>
static class FreeTime
{
    /// <summary>One round of the animation. It ends the way it began.</summary>
    public static double Seconds(this Pastime it) => it switch { Pastime.Read => 5, Pastime.Water => 3.2, Pastime.Yoyo => 1.5, Pastime.Dance => 1.1, _ => 4 };
    /// <summary>0 to 1 in the round. A still picture shows a good moment.</summary>
    public static double Phase(this Pastime it, double? time) => time is { } t ? t / it.Seconds() % 1 : it switch { Pastime.Water => 0.5, Pastime.Yoyo or Pastime.Doze => 0.4, Pastime.Dance => 0.2, _ => 0.3 };
    /// <summary>On the page in the window, and for a click.</summary>
    public static string Header(this Pastime it) => it switch { Pastime.Read => "Good book!", Pastime.Water => "Grow, little one!", Pastime.Yoyo => "Up and down!", Pastime.Dance => "Dance break!", Pastime.Doze => "Just resting my eyes", _ => "Phew!" };
    public static string Words(this Pastime it) => it switch { Pastime.Read => "Shh, it’s exciting!", Pastime.Water => "It grew a little!", Pastime.Yoyo => "Look what I can do!", Pastime.Dance => "Dance with me!", Pastime.Doze => "I wasn’t sleeping!", _ => "Phew, that was long!" };

    static double Soft(double x) => Training.Soft(x);
    /// <summary>Up and down again between two moments, 0 to 1.</summary>
    static double Between(double p, double a, double b, double ramp) => Min(Soft((p - a) / ramp), 1 - Soft((p - b + ramp) / ramp));
    /// <summary>How far down the yo-yo is. It falls fast, sleeps for a moment and climbs back.</summary>
    static double Drop(double p) => p < 0.35 ? Pow(p / 0.35, 1.6) : p < 0.55 ? 1 : 1 - Soft((p - 0.55) / 0.45);
    /// <summary>How far the can is tilted.</summary>
    static double Pour(double p) => Between(p, 0.12, 0.88, 0.16);
    static double Sip(double p) => Between(p, 0.08, 0.56, 0.12);
    public static bool Drinks(this Pastime it, double p) => it == Pastime.Rest && Sip(p) > 0.6;

    /// <summary>Where the eyes look.</summary>
    public static Point Look(this Pastime it, double p)
    {
        // Three lines, and back to the start of the next one.
        var l = p * 3 % 1;
        return it switch
        {
            Pastime.Read => new(l < 0.85 ? -4 + 8 * l / 0.85 : 4 - 8 * (l - 0.85) / 0.15, 3),
            Pastime.Water => new(5, 2 + 2 * Pour(p)),
            Pastime.Yoyo => new(5, -2 + 7 * Drop(p)),
            _ => default,
        };
    }

    public static Pencil Place(this Pastime it, Pencil a, double p)
    {
        var w = p * 2 * PI;
        a = a.Move(100, 178);
        switch (it)
        {
            case Pastime.Read: a = a.Scale(1 + 0.012 * Sin(w), 0.96 - 0.012 * Sin(w)); break;
            case Pastime.Water: a = a.Move(-26, 0).Turn(4 * Pour(p)).Scale(0.82); break;
            case Pastime.Yoyo: a = a.Move(-16, 0).Scale(0.88 * (1.02 - 0.03 * Drop(p)), 0.88 * (0.97 + 0.04 * Drop(p))); break;
            case Pastime.Dance:
                // One step to each side, down on every beat.
                var beat = Abs(Cos(w));
                a = a.Move(14 + 9 * Sin(w), -7 * (1 - beat)).Turn(8 * Sin(w)).Scale(0.8 * (1 + 0.06 * beat), 0.8 * (1.03 - 0.09 * beat));
                break;
            case Pastime.Doze:
                // The head sinks slowly and comes up with a start.
                var n = p < 0.82 ? Soft(p / 0.82) : 1 - Soft((p - 0.82) / 0.1);
                a = a.Turn(8 * n).Scale(1.03 + 0.03 * n, 0.93 - 0.06 * n);
                break;
            default:
                var b = Sin(w * 3) * (1 - Sip(p));
                a = a.Turn(-5 * Sip(p)).Scale(0.96 * (1 + 0.02 * b), 0.96 * (1 - 0.025 * b));
                break;
        }
        return a.Move(-100, -178);
    }

    /// <summary>Behind Pip. <paramref name="g"/> stands still, <paramref name="a"/> moves with the body.</summary>
    public static void Behind(this Pastime it, Pencil g, Pencil a, double p, Arm arm)
    {
        var w = p * 2 * PI;
        switch (it)
        {
            case Pastime.Doze: arm(a, 38, 134, 22, 158); arm(a, 162, 134, 178, 158); break;
            case Pastime.Water:
                arm(a, 38, 130, 18, 152);
                // The plant nods when the water comes.
                var s = g.Around(186, 156, turn: 3 * Sin(w * 2) * Pour(p));
                s.Line("M186 158Q184 142 187 128", 0x46ad89, 5);
                s.Fill("M186 148Q168 146 166 132Q182 132 186 148Z", 0x6fd3ae); s.Fill("M186 143Q202 142 205 128Q189 128 186 143Z", 0x46ad89);
                for (var i = 0; i < 5; i++) { var r = i * 72 * PI / 180; s.Dot(187 + 8 * Cos(r), 120 + 8 * Sin(r), 6.5, 0xff9db5); }
                s.Dot(187, 120, 5.5, 0xffd166);
                g.Fill("M168 156H205L200 185H173Z", 0xe08a5a); g.Box(164, 151, 45, 10, 4, 0xc96f45);
                break;
            case Pastime.Yoyo: arm(a, 38, 130, 18, 152); break;
            case Pastime.Dance:
                // The box jumps a little with the beat.
                var k = 1 + 0.05 * Abs(Cos(w));
                var b = g.Around(30, 184, 2 - k, k);
                b.Line("M8 146V136Q8 131 13 131H47Q52 131 52 136V146", 0x5f57bd, 5);
                b.Box(-6, 144, 72, 40, 8, 0x7f78dd); b.Box(20, 149, 20, 8, 3, 0xc9fff0);
                foreach (var x in new[] { 10, 50 }) { b.Dot(x, 168, 11, 0x3a1c38); b.Dot(x, 168, 5 + 1.5 * Abs(Cos(w)), 0xffd166); }
                // The arms go up in turns.
                var up = Sin(w);
                arm(a, 40, 120, 14 - 3 * up, 98 + 34 * up); arm(a, 160, 120, 186 - 3 * up, 98 - 34 * up);
                break;
            case Pastime.Rest: arm(a, 38, 130, 20, 154); break;
        }
    }

    /// <summary>In front of Pip.</summary>
    public static void Before(this Pastime it, Pencil g, Pencil a, double p, Coat coat, Arm arm)
    {
        switch (it)
        {
            case Pastime.Read:
                a.Fill("M50 135Q76 125 100 137Q124 125 150 135V150H50Z", 0xfff8ee);
                // One page turns at the end of the round.
                var t = (p - 0.86) / 0.14;
                if (t > 0) { double x = 48 * Cos(t * PI), y = 137 - 20 * Sin(t * PI); a.Fill($"M100 137Q{100 + x * 0.5} {y - 6} {100 + x} {y}V{y + 28}Q{100 + x * 0.5} {y + 24} 100 166Z", 0xf3e3d2); }
                a.Fill("M44 139Q74 129 100 143V184Q74 171 44 180Z", 0xef6f8f); a.Fill("M156 139Q126 129 100 143V184Q126 171 156 180Z", 0xc94e70);
                a.Line("M100 144V182", 0x9d3a57, 3);
                a.Fill("M72 164C60 156 61 146 67 146C70 146 72 149 72 151C72 149 74 146 77 146C83 146 84 156 72 164Z", 0xffd166);
                a.Oval(47, 162, 12, 10, coat.Body()); a.Oval(153, 162, 12, 10, coat.Shade());
                break;
            case Pastime.Water:
            {
                // The can turns around the hand.
                var pour = Pour(p);
                var c = g.Move(150, 92 - 4 * pour).Turn(-8 + 34 * pour);
                c.Line("M14 6L36 -8", 0x5b9fd6, 7); c.Line("M32 -14L41 -3", 0x5b9fd6, 6);
                c.Line("M-14 -10Q-6 -26 10 -12", 0x5b9fd6, 5);
                c.Box(-18, -12, 34, 28, 6, 0x8cc8f5); c.Box(-18, -12, 34, 7, 3.5, 0x5b9fd6);
                if (pour > 0.85)
                    for (var i = 0; i < 5; i++) { var k = (p * 6 + i * 0.2) % 1; g.Fade(1 - k * 0.5).Line($"M{187 + i % 3 * 5 - 4} {102 + 40 * k}v5", 0x3d9fd6, 3.5); }
                // The body is smaller and turned here, so this reaches for the handle.
                arm(a, 160, 122, 186, 86);
                break;
            }
            case Pastime.Yoyo:
            {
                double d = Drop(p), y = 118 + 54 * d;
                arm(a, 162, 126, 210, 106 - 4 * d);
                g.Line($"M184 116V{y}", 0xfff8ee, 2.5);
                var c = g.Move(184, y).Turn(p * 360 * 3);
                c.Dot(0, 0, 13, 0xef6f8f); c.Dot(0, 0, 8, 0xffd166); c.Line("M0 -5V5", 0xc94e70, 3);
                break;
            }
            case Pastime.Dance:
                for (var i = 0; i < 3; i++)
                {
                    var k = (p + i / 3.0) % 1;
                    var n = g.Fade(Sin(k * PI)).Move(22 + i * 12 - 16 * k + 5 * Sin(k * 9), 124 - 70 * k).Turn(12 * Sin(k * 7));
                    n.Line("M4 0V-18L14 -15", 0x5f57bd, 3.5); n.Oval(0.5, -0.5, 5.5, 4.5, 0x5f57bd);
                }
                break;
            case Pastime.Doze:
            {
                // The bubble grows with every breath and pops when the head comes up.
                var k = p < 0.82 ? 0.25 + 0.75 * Abs(Sin(p / 0.82 * 1.5 * PI)) : 0;
                if (k > 0) { var r = 11 * k; var b = a.Fade(0.85); b.Dot(106 + r, 123, r, 0xc3e6fa); b.Dot(106 + r * 0.7, 123 - r * 0.4, r * 0.25, 0xffffff); }
                else foreach (var (x, y) in new[] { (112, 106), (126, 110), (124, 124) }) a.Line($"M{x} {y}l{(x - 118) * 0.4} {(y - 116) * 0.4}", 0xc3e6fa, 3);
                break;
            }
            case Pastime.Rest:
            {
                // The towel around the neck, and the bottle on its way to the mouth and back.
                a.Fill("M44 136Q100 162 156 136L160 150Q100 178 40 150Z", 0xfff8ee);
                a.Fill("M44 142L64 150L60 184L38 178Z", 0xfff8ee); a.Fill("M136 150L156 142L162 178L140 184Z", 0xecdcd0);
                a.Line("M41 170L60 176M141 176L160 170", 0xef6f8f, 4);
                double s = Sip(p), x = 180 - 62 * s, y = 138 - 24 * s;
                arm(a, 162, 130, x + 6, y + 8);
                var b = a.Move(x, y).Turn(-8 - 92 * s);
                b.Box(-9, -14, 18, 34, 6, 0x8cc8f5); b.Box(-9, 0, 18, 7, 0, 0xffffff); b.Box(-5, -22, 10, 9, 2.5, 0x5f57bd);
                if (s < 0.4) for (var i = 0; i < 2; i++) { var k = (p * 2 + i * 0.5) % 1; a.Fade(1 - k).Move(i == 0 ? 44 : 150, 84 + 26 * k).Fill("M0 -8Q8 4 0 6Q-8 4 0 -8Z", 0x6fb6f2); }
                break;
            }
        }
    }

    /// <summary>For a head without a hat.</summary>
    public static void Nightcap(Pencil a)
    {
        a.Fill("M46 66Q60 14 120 20Q166 26 176 76Q160 60 146 62Q150 52 142 48Q152 60 152 70Q100 46 46 66Z", 0x7f78dd);
        a.Line("M48 68Q100 44 152 70", 0xfff8ee, 13); a.Dot(177, 82, 10, 0xfff8ee);
    }
}
