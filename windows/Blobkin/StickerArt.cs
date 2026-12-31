using System.Text;
using Avalonia;
using Avalonia.Media;
using Blobkin.Core;
using static System.Math;

namespace Blobkin;

/// <summary>Draws a sticker in a square of 100 by 100. Pip looks on it the way it looks today. Keep in step with Album.swift.</summary>
static class StickerArt
{
    /// <summary>In the order of the stickers.</summary>
    static readonly uint[] back =
    [
        0xffc9d6, 0xbfe6f7, 0xffe39a, 0xcfc2ff, 0xffd3b0, 0x9fd8f0, 0xffe9a8, 0xffb9c9,
        0xffc53d, 0xa9e6cb, 0xfff0d6, 0xa9d8f7, 0xf7b08a, 0xc8edd9, 0xe2d8ff, 0x3d8fc9,
        0xbfe6f7, 0xffe39a, 0xe2d8ff, 0xb9ecd6, 0xff9db5, 0xffd3b0, 0x9a8bf0, 0xffc53d,
        0xffd98a, 0xff9db5, 0x9a8bf0, 0x3fae8a, 0x8fa9c9, 0xd6f0b8, 0x7ccdf2, 0xf7c4e4,
    ];

    /// <summary>Circle, flower, soft square or star, <paramref name="r"/> from the middle.</summary>
    static Geometry Outline(Sticker s, double r)
    {
        var kind = new[] { 0, 1, 2, 0, 3, 0, 1, 2 }[(int)s % 8];
        if (kind == 0) return Scene.Disc(new(50, 50), r);
        if (kind == 2) return new RectangleGeometry(new(53 - r, 53 - r, 2 * r - 6, 2 * r - 6), r * 0.42, r * 0.42);
        if (outlines.TryGetValue((kind, r), out var known)) return known;
        var p = new StringBuilder();
        for (var i = 0; i < 180; i++)
        {
            // A wavy edge: many soft waves for the flower, five big ones for the star.
            var (waves, deep) = kind == 1 ? (10, 0.045) : (5, 0.075);
            double w = i / 180.0 * 2 * PI, x = Sin(w), y = -Cos(w), d = r * (1 - deep + deep * Cos(waves * w));
            p.Append(Way.Of($"L{50 + d * x} {50 + d * y}"));
        }
        p[0] = 'M';
        return outlines[(kind, r)] = StreamGeometry.Parse(p.Append('Z').ToString());
    }
    static readonly Dictionary<(int, double), Geometry> outlines = [];

    /// <summary>One sticker with its white border, or its empty place, a little crooked.</summary>
    public static void Draw(DrawingContext context, Rect r, Sticker s, bool got, Friend friend, Coat coat)
    {
        var n = (int)s;
        var g = new Pencil(context).Move(r.Center.X, r.Center.Y).Scale(Min(r.Width, r.Height) / 108).Turn(new[] { -5, 4, -3, 6 }[(n + n / 4) % 4]).Move(-50, -50);
        if (!got)
        {
            var line = Look.Line.Color.ToUInt32() & 0xffffff;
            g.Fill(Outline(s, 47), line, 0.18);
            g.With(c => c.DrawGeometry(null, new Pen(Look.Line, 2.2, new DashStyle([5 / 2.2, 5.5 / 2.2], 0), PenLineCap.Round), Outline(s, 47)));
            Write(g, "?", 50, 38, line, FontWeight.Bold);
            return;
        }
        g.Move(0, 2.5).Fill(Outline(s, 50), 0x43203f, 0.22);
        g.Fill(Outline(s, 50), 0xffffff);
        g.Fill(Outline(s, 45), back[n]);
        using (g.Clip(Outline(s, 45))) Paint(g, s, friend, coat);
    }

    static void Write(Pencil g, string text, double y, double size, uint color, FontWeight weight = FontWeight.Black)
    {
        var words = new FormattedText(text, System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(FontFamily.Default, weight: weight), size, Look.Paint(color));
        g.With(c => c.DrawText(words, new(50 - words.Width / 2, y - words.Height / 2)));
    }

    static void Paint(Pencil g, Sticker sticker, Friend friend, Coat coat)
    {
        const uint ink = 0x43203f, white = 0xffffff;
        // Pip, size wide, with its middle at x, y.
        void Pip(double x, double y, double size, Mood mood = Mood.Happy, Func<Blob, Blob>? change = null)
        {
            var b = new Blob { Friend = friend, Mood = mood, Coat = coat, Aloft = true };
            (change is null ? b : change(b)).Draw(g, new Rect(x - size / 2, y - size / 2, size, size));
        }
        void Heart(double x, double y, double k, uint c) => g.Move(x, y).Scale(k).Fill(Looks.Heart, c);
        void Star(double x, double y, double k, uint c = white) => g.Move(x, y).Scale(k).Fill(Looks.Star, c);
        void Biscuit(double x, double y, double size, double part) => g.With(c => Cookie.Draw(c, new Rect(x, y, size, size), part));
        void Pointer(double x, double y, double k)
        {
            const string arrow = "M0 0L0 27L6.5 21L11 31L16.5 28.5L12 19L21 18.5Z";
            var p = g.Move(x, y).Scale(k);
            p.Line(Pencil.Shape(arrow), white, 5, cap: PenLineCap.Flat); p.Fill(arrow, ink);
        }

        switch (sticker)
        {
            case Sticker.Boop:
                Pip(46, 52, 78);
                g.Line("M72 25l5-7M80 32l8-4M64 21l1-8", white, 3.5);
                Pointer(61, 56, 1);
                break;
            case Sticker.Cookie: Biscuit(19, 19, 62, 0.85); g.Dot(82, 60, 2.6, 0xd98f4e); g.Dot(78, 71, 2, 0xd98f4e); break;
            case Sticker.Full:
                foreach (var (x, y) in new[] { (28, 76), (72, 76), (50, 81) }) Biscuit(x - 13, y - 13, 26, 1);
                Pip(50, 42, 72, Mood.Cheer);
                break;
            case Sticker.Dizzy: Pip(50, 53, 88, change: b => b with { Dizzy = true }); break;
            case Sticker.Shoo: Pip(60, 55, 70, Mood.Wave); g.Line("M14 32H31M10 44H27M14 68H29", white, 4); Pointer(17, 47, 0.9); break;
            case Sticker.Peek: Pip(66, 50, 92, change: b => b with { Lean = -60 }); g.Box(77, 0, 30, 100, 0, 0x4b5f8f); g.Box(77, 0, 5, 100, 0, 0x7f93c4); break;
            case Sticker.Friends:
                foreach (var (f, c, x, y) in new[] { (Friend.Cat, Coat.Butter, 30, 42), (Friend.Robot, Coat.Sky, 70, 42), (Friend.Blob, Coat.Pink, 50, 65) }) Pip(x, y, 50, change: b => b with { Friend = f, Coat = c });
                break;
            case Sticker.Hat:
                Hat.Party.Draw(g.Move(-31, 33).Scale(0.8));
                foreach (var (x, y, c) in new[] { (22, 29, white), (79, 27, 0xffd166u), (19, 60, 0xffd166u), (83, 58, white) }) Star(x, y, 0.5, c);
                break;
            case Sticker.Done:
                foreach (var (x, y, c) in new[] { (18, 34, 0xef6f8fu), (30, 17, white), (71, 16, 0x7f78ddu), (84, 33, 0xef6f8fu), (13, 55, 0x7f78ddu), (87, 57, white) }) g.Box(x - 3, y - 2, 6, 4.5, 1.5, c);
                Pip(50, 55, 80, Mood.Cheer);
                break;
            case Sticker.Answer:
                g.Fill("M27 22H67Q78 22 78 33V52Q78 63 67 63H43L29 76V63H27Q16 63 16 52V33Q16 22 27 22Z", white);
                g.Line("M33 45l10 10l18-20", 0x3fae8a, 7);
                Heart(77, 69, 0.75, 0xef6f8f);
                break;
            case Sticker.Both:
                var one = g.Move(36, 43).Turn(-8);
                one.Box(-20, -20, 40, 40, 12, 0xef6f8f); one.Fill("M0 -14Q2 -2 14 0Q2 2 0 14Q-2 2 -14 0Q-2 -2 0 -14Z", white);
                var two = g.Move(64, 59).Turn(8);
                two.Box(-23, -23, 46, 46, 14, 0xfff0d6); two.Box(-20, -20, 40, 40, 12, 0x7f78dd);
                two.Line("M-6 -7l-7 7l7 7M6 -7l7 7l-7 7M2.5 -10l-5 20", white, 3.6);
                break;
            case Sticker.Trio:
                Pip(50, 64, 66, Mood.Cheer);
                g.Line("M20 42Q50 -2 80 42", white, 2.5, 0.7);
                foreach (var (x, y, c) in new[] { (22, 36, 0xef6f8fu), (50, 18, 0xffd166u), (78, 36, 0x7f78ddu) }) { g.Dot(x, y, 8, c); g.Dot(x - 2.5, y - 2.5, 2.2, white, 0.8); }
                break;
            case Sticker.Long:
                g.Fill("M0 100V80Q18 62 30 66L50 32Q55 26 60 33L82 66Q94 66 100 78V100Z", 0x8f5a86);
                g.Fill("M60 33Q55 27 52 30Q66 60 58 100H100V78Q94 66 82 66Z", 0x6f4169);
                g.Fill("M50 32Q55 26 60 33L69 47Q63 53 58 47Q52 54 42 46Z", white);
                g.Line("M55 31V15", ink, 3); g.Fill("M56 14H72L67 19.5L72 25H56Z", 0xef6f8f);
                break;
            case Sticker.Door:
                g.Fill("M50 86Q22 56 22 41Q22 14 50 14Q78 14 78 41Q78 56 50 86Z", 0xef6f8f);
                g.Fill("M62 17Q78 24 78 41Q78 56 50 86Q72 50 62 17Z", 0xc94e70);
                g.Dot(50, 41, 18, white); Heart(50, 43, 0.6, 0xef6f8f);
                break;
            case Sticker.Focus: Pip(50, 53, 86, Mood.Focus); break;
            case Sticker.Deep:
                g.Fill("M0 0H100V20Q92 27 83 20Z", 0xbfe6f7);
                Pip(48, 58, 68, Mood.Focus);
                foreach (var (x, y, r) in new[] { (79, 62, 4), (84, 49, 5.5), (77, 37, 3.5), (18, 44, 4), (22, 33, 2.6) }) g.Ring(x, y, r, white, 2, 0.85);
                g.Line("M14 100Q8 88 15 80Z", 0x2f6f5c, 5);
                break;
            case Sticker.Sweat:
                var d = g.Move(50, 55).Turn(-24);
                void Bar(double x, double h, double w, uint c) => d.Box(x - w / 2, -h / 2, w, h, 4, c);
                Bar(0, 9, 62, white);
                foreach (var s in new[] { -1, 1 }) { Bar(s * 21, 42, 11, 0xef6f8f); Bar(s * 32, 28, 9, 0xc94e70); }
                foreach (var (x, y, k) in new[] { (24, 27, 1), (40, 19, 0.7), (74, 80, 0.8) }) g.Move(x, y).Scale(k).Fill("M0 -11Q10 4 0 8Q-10 4 0 -11Z", 0x3d9fd6);
                break;
            case Sticker.Run: Pip(50, 48, 86, Mood.Focus, b => b with { Workout = Workout.Run }); break;
            case Sticker.Lift: Pip(50, 53, 84, Mood.Focus, b => b with { Workout = Workout.Lift }); break;
            case Sticker.Bike: Pip(50, 48, 86, Mood.Focus, b => b with { Workout = Workout.Bike }); break;
            case Sticker.Three:
                g.Line("M36 42Q32 18 50 18Q68 18 64 42", ink, 9);
                g.Dot(50, 58, 27, ink); g.Dot(41, 47, 6, 0x7a4a68); Write(g, "3", 59, 34, 0xffd166);
                break;
            case Sticker.Toned: Pip(50, 52, 84, change: b => b with { Build = Build.Toned, Flex = true }); break;
            case Sticker.Strong: Star(24, 26, 0.5); Star(76, 22, 0.6); Pip(50, 55, 84, change: b => b with { Build = Build.Strong, Flex = true }); break;
            case Sticker.Mighty:
                for (var i = 0; i < 12; i++) g.Move(50, 50).Turn(i * 30).Fill("M0 0L-7 -70H7Z", 0xffe39a);
                Pip(50, 55, 86, change: b => b with { Build = Build.Mighty, Flex = true, Hat = Hat.Crown });
                break;
            case Sticker.Hello: Pip(48, 54, 84, Mood.Wave); break;
            case Sticker.Week:
                g.Box(23, 25, 54, 52, 9, white); g.Box(23, 25, 54, 17, 9, 0xc62f63); g.Box(23, 35, 54, 8, 0, 0xc62f63);
                g.Line("M36 20V30M64 20V30", ink, 4.5); Write(g, "7", 59.5, 32, ink);
                break;
            case Sticker.Month:
                g.Dot(50, 49, 31, 0xfff1c9); g.Dot(36, 37, 4, 0xead9a4); g.Dot(66, 64, 5, 0xead9a4); g.Dot(62, 32, 2.8, 0xead9a4);
                Write(g, "30", 50, 32, 0x51408a); Star(17, 31, 0.5); Star(83, 70, 0.6); Star(80, 22, 0.35);
                break;
            case Sticker.Hundred:
                g.Fill("M31 56L23 90L36 83L45 92L50 62Z", 0xef6f8f); g.Fill("M69 56L77 90L64 83L55 92L50 62Z", 0xc94e70);
                g.Dot(50, 43, 29, 0xffc53d); g.Dot(50, 43, 23, 0xffe39a); Write(g, "100", 43, 21, 0x8a4b12);
                break;
            case Sticker.Rain:
                g.Line("M16 22l-4 9M33 12l-4 9M84 50l-4 9M12 56l-4 9M91 27l-4 9", white, 3, 0.8);
                Pip(50, 56, 84, change: b => b with { Wears = new(false, true, false, false) });
                break;
            case Sticker.Holiday:
                g.Box(24, 45, 52, 36, 6, 0xef6f8f); g.Box(19, 35, 62, 15, 5, 0xc94e70); g.Box(44, 35, 12, 46, 0, 0xffd166);
                g.Line("M50 34Q32 32 34 22Q38 12 50 34Q62 12 66 22Q68 32 50 34Z", 0xffb52e, 5);
                Star(22, 26, 0.5); Star(78, 25, 0.5);
                break;
            case Sticker.DayOff:
                g.Dot(30, 31, 10, 0xffd166); g.Dot(30, 31, 14, 0xffd166, 0.35);
                g.Fill("M0 48Q6 44 12 48Q18 52 25 48Q31 44 37 48Q43 52 50 48Q56 44 62 48Q68 52 75 48Q81 44 87 48Q93 52 100 48V100H0Z", 0x3d9fd6); g.Fill("M0 76Q40 62 100 72V100H0Z", 0xffe0a3);
                Pip(50, 56, 70, Mood.Nap);
                break;
            case Sticker.Year:
                g.Box(22, 52, 56, 30, 7, 0xd98f4e); g.Box(22, 63, 56, 5, 0, 0xfff3ec);
                g.Fill("M22 58Q22 46 32 46H68Q78 46 78 58Q73 66 68 58Q62 68 56 58Q50 66 44 58Q38 68 32 58Q27 66 22 58Z", 0xfff3ec);
                g.Box(47, 28, 6, 19, 2, 0x7f78dd); g.Fill("M50 10Q59 20 50 26Q41 20 50 10Z", 0xffb52e); g.Fill("M50 16Q54 21 50 25Q46 21 50 16Z", 0xfff3c4);
                g.Line("M14 84H86", white, 5);
                break;
        }
    }
}
