using Avalonia.Media;
using Blobkin.Core;

namespace Blobkin;

/// <summary>Colors and shapes. Keep in step with Blob.swift and Outfits.swift.</summary>
static class Looks
{
    public static uint Body(this Coat c) => c switch { Coat.Pink => 0xff9db5, Coat.Lilac => 0xb9a8f5, Coat.Butter => 0xffd166, Coat.Sky => 0x8cc8f5, _ => 0x6fd3ae };
    public static uint Shade(this Coat c) => c switch { Coat.Pink => 0xe4708f, Coat.Lilac => 0x8f7bdb, Coat.Butter => 0xe6a93a, Coat.Sky => 0x5b9fd6, _ => 0x46ad89 };
    public static uint Light(this Coat c) => c switch { Coat.Pink => 0xffc9d6, Coat.Lilac => 0xd9cfff, Coat.Butter => 0xffe7a6, Coat.Sky => 0xc0e3ff, _ => 0xa6ecd0 };

    public static string Outline(this Friend f) => f switch
    {
        Friend.Cat => "M100 46C146 46 170 80 170 120C170 162 144 178 100 178C56 178 30 162 30 120C30 80 54 46 100 46Z",
        Friend.Robot => "M62 44H138Q168 44 168 74V146Q168 178 136 178H64Q32 178 32 146V74Q32 44 62 44Z",
        _ => "M100 34C146 34 172 74 172 118C172 160 146 178 100 178C54 178 28 160 28 118C28 74 54 34 100 34Z",
    };

    public static string Title(this Hat h) => h switch { Hat.None => "No hat", Hat.Party => "Party hat", _ => h.ToString() };

    static (string Path, uint Color)[] Pieces(this Hat h) => h switch
    {
        Hat.Santa => [("M50 56Q62 6 108 2Q150 0 172 44Q150 34 138 36Q148 46 150 56Z", 0xe2405a), ("M108 2Q150 0 172 44Q150 34 138 36Q134 14 108 2Z", 0xb92c45)],
        Hat.Topper => [("M64 52V-6Q100 -16 136 -6V52Z", 0x3b3560), ("M116 -10Q128 -9 136 -6V52H116Z", 0x2a2547), ("M64 28Q100 36 136 28V44Q100 52 64 44Z", 0xffc53d)],
        Hat.Blossom => [("M52 54Q56 6 100 6Q144 6 148 54Z", 0xd8323f), ("M112 7Q144 12 148 54H124Q128 26 112 7Z", 0xb0222f)],
        Hat.Witch => [("M60 50Q88 20 86 -16Q104 -12 118 6Q132 24 140 50Z", 0x3d2f55), ("M62 47Q100 56 138 46L133 32Q100 42 70 34Z", 0xff8a3d)],
        Hat.Beanie => [("M48 60Q52 14 100 14Q148 14 152 60Z", 0xef6f8f), ("M118 17Q148 26 152 60H128Q130 34 118 17Z", 0xc94e70)],
        Hat.Party => [("M66 52L104 -8L136 50Q100 64 66 52Z", 0x7f78dd), ("M104 -8L136 50Q126 55 116 56Z", 0x5f57bd)],
        Hat.Crown => [("M58 52L54 12L80 32L100 4L120 32L146 12L142 52Q100 64 58 52Z", 0xffc53d)],
        Hat.Wizard => [("M60 50Q86 20 92 -14Q118 4 140 50Z", 0x4b5fc4)],
        _ => [],
    };

    public static void Draw(this Hat h, Pencil g)
    {
        foreach (var (path, color) in h.Pieces()) g.Fill(path, color);
        switch (h)
        {
            case Hat.Santa: g.Box(40, 48, 120, 20, 10, 0xfff7f0); g.Dot(172, 46, 11, 0xfff7f0); break;
            case Hat.Topper: g.Oval(100, 53, 60, 9, 0x3b3560); break;
            case Hat.Blossom:
                g.Box(44, 48, 112, 15, 7, 0xffc53d);
                foreach (var (cx, cy, k) in new[] { (134, 38, 1), (116, 24, 0.7) })
                {
                    foreach (var (x, y) in new[] { (0, -10), (9.5, -3), (6, 8), (-6, 8), (-9.5, -3) }) g.Dot(cx + x * k, cy + y * k, 7.5 * k, 0xffc2d1);
                    g.Dot(cx, cy, 5 * k, 0xffd166);
                }
                break;
            case Hat.Hearts:
                foreach (var (x, tilt) in new[] { (66, -12), (134, 12) })
                {
                    g.Line($"M{x} 54Q{x} 34 {x + tilt * 0.8} 18", 0xc94e70, 4);
                    g.Move(x + tilt * 0.8, 8).Turn(tilt).Fill(Heart, 0xf0506e);
                }
                g.Line("M46 64Q100 30 154 64", 0xc94e70, 7);
                break;
            case Hat.Witch: g.Oval(100, 52, 70, 12, 0x3d2f55); g.Frame(90, 31, 20, 16, 3, 0xffd166, 4); break;
            case Hat.Flower:
                foreach (var (x, y) in new[] { (0, -12), (11, -4), (7, 9), (-7, 9), (-11, -4) }) g.Dot(142 + x, 50 + y, 9, 0xffffff);
                g.Dot(142, 50, 8, 0xffb52e);
                break;
            case Hat.Beanie: g.Box(40, 52, 120, 19, 9, 0xfff3ec); g.Dot(100, 13, 12, 0xfff3ec); break;
            case Hat.Party: g.Dot(92, 38, 6, 0xffd166); g.Dot(108, 20, 5, 0xff9db5); g.Dot(104, -8, 9, 0xffd166); break;
            case Hat.Crown:
                g.Line(Pencil.Shape(h.Pieces()[0].Path), 0xe39a12, 4, cap: PenLineCap.Flat);
                g.Dot(100, 42, 6, 0xef6f8f);
                break;
            case Hat.Wizard:
                g.Oval(100, 52, 68, 13, 0x3a4aa6);
                g.Fill("M100 18l4 9 9 1-7 6 2 9-8-5-8 5 2-9-7-6 9-1Z", 0xffd166);
                break;
        }
    }
    public const string Heart = "M0 16Q-20 2 -18 -8Q-15 -19 -6 -16Q-1 -14 0 -8Q1 -14 6 -16Q15 -19 18 -8Q20 2 0 16Z", Star = "M0 -11L3.2 -3.6L11 -3L5 2.2L7 10L0 5.8L-7 10L-5 2.2L-11 -3L-3.2 -3.6Z";
}

/// <summary>Things Pip puts on because of the weather.</summary>
static class Gear
{
    /// <param name="busy">No hand free for the umbrella.</param>
    public static void Draw(Clothes c, Friend friend, bool happy, Pencil g, bool eating, bool busy)
    {
        if (c.Scarf)
        {
            g.Fill("M126 160L132 190H152L144 156Z", 0xc94e70);
            g.Fill("M36 142Q100 172 164 142L166 158Q100 188 34 158Z", 0xef6f8f);
        }
        if (c.Umbrella && !busy)
        {
            g.Line("M182 160V26", 0x7a4a68, 6);
            g.Fill("M84 30Q96 -26 160 -20Q224 -14 214 44Q198 30 182 40Q160 22 138 32Q112 18 84 30Z", 0xef6f8f);
            g.Fill("M160 -20Q218 -14 214 44Q198 30 182 40Q186 0 160 -20Z", 0xc94e70);
        }
        if (c.Shades && happy)
        {
            // Dark glasses would vanish on the robot's dark face.
            if (friend == Friend.Robot) { g.Line(Pencil.Shape("M50 100H150"), 0xffd166, 5, cap: PenLineCap.Flat); foreach (var x in new[] { 55, 105 }) g.Frame(x, 88, 40, 27, 12, 0xffd166, 5); }
            foreach (var x in new[] { 55, 105 }) g.Box(x, 88, 40, 27, 12, 0x3a1c38);
            g.Fill("M92 94H108V100H92Z", 0x3a1c38);
            g.Line("M63 95L73 92M113 95L123 92", 0xffffff, 4);
        }
        if (c.Mask && !eating)
        {
            g.Line("M31 108Q46 110 62 116M169 108Q154 110 138 116M36 146Q48 146 64 138M164 146Q152 146 136 138", 0xdcecf7, 4);
            g.Fill("M60 114Q100 104 140 114V132Q136 146 100 150Q64 146 60 132Z", 0xf4fafe);
            g.Fill("M124 110Q134 112 140 114V132Q138 142 116 148Q128 132 124 110Z", 0xcfe3f1);
            g.Line("M72 124Q100 118 128 124M72 134Q100 130 128 134", 0xb9d3e6, 2.5);
        }
    }
}
