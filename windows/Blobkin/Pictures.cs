using Avalonia;
using Avalonia.Media;
using Blobkin.Core;

namespace Blobkin;

/// <summary>The hills behind Pip. Without weather it is a warm evening; with it, clouds, mist, heat, cold, wind and dirty air
/// each change the picture. Keep in step with Scene in Blob.swift.</summary>
static class Scene
{
    static uint[] Warm(bool night) => night ? [0x3b2a6b, 0x8a5a9c, 0x5d4486, 0x46336f] : [0xffb9a8, 0xffe7c2, 0xf79db0, 0xec7f9d];

    /// <summary>Sky top and bottom, far hill, near hill.</summary>
    static uint[] Palette(Weather w, Scenery v, bool night)
    {
        static double[] Rgb(uint h) => [(h >> 16 & 255) / 255.0, (h >> 8 & 255) / 255.0, (h & 255) / 255.0];
        var c = (night ? new uint[] { 0x2f2a66, 0x7a5a9c, 0x5d4486, 0x46336f } : [0x6fc1f0, 0xfff0cf, 0xf79db0, 0xec7f9d]).Select(Rgb).ToArray();
        void Toward(uint[] target, double amount, int first = 0)
        {
            for (var i = first; i < 4; i++)
            {
                double[] t = Rgb(target[i]), dark = Rgb(0x1c1a36);
                for (var k = 0; k < 3; k++) c[i][k] += ((night ? t[k] * 0.34 + dark[k] * 0.5 : t[k]) - c[i][k]) * Math.Min(1, amount);
            }
        }
        Toward([0xff9a62, 0xffe39c, 0xf0a45c, 0xdd8548], v.Heat * (night ? 0.3 : 0.85));
        Toward([0xa9d3f0, 0xf3f5fc, 0xe4e9f8, 0xc6d3ee], v.Cold * 0.9);
        Toward([0x8e97a5, 0xcdd1d7, 0xa5a4b1, 0x87869a], v.Gray * (v.Cold > 0.5 ? 0.6 : 0.95));
        if (w.Wet) Toward([0x5f6d88, 0xa3adbf, 0x7f8299, 0x66687f], 0.35 + 0.5 * w.Strength);
        if (w.Kind == WeatherKind.Storm) Toward([0x3d4259, 0x757a90, 0x5d5c72, 0x494860], 0.8);
        if (w.Kind == WeatherKind.Snow) Toward([0, 0, 0xeef1f9, 0xdde3f1], 0.75, 2);
        Toward([0xc9cdd1, 0xdcdfe1, 0xc3c6cb, 0xb0b3ba], v.Mist * 0.7);
        Toward([0xc2a066, 0xdfc690, 0xb39a78, 0x977f64], v.Smog * 0.75);
        return [.. c.Select(x => Hex(x[0], x[1], x[2]))];
    }
    static uint Hex(double r, double g, double b)
    {
        static uint Byte(double x) => (uint)Math.Round(Math.Clamp(x, 0, 1) * 255);
        return Byte(r) << 16 | Byte(g) << 8 | Byte(b);
    }

    /// <summary>Whether something moves in this weather.</summary>
    public static bool Moves(Weather? w) => w is not null && (w.Wet || w.Kind is WeatherKind.Snow or WeatherKind.Cloud or WeatherKind.Fog || Scenery.Of(w) is { Gray: > 0 } or { Mist: > 0.1 } or { Wind: > 0.2 });

    public static void Draw(DrawingContext context, Size s, bool night, Weather? w = null, double? time = null)
    {
        var g = new Pencil(context);
        var v = w is null ? default : Scenery.Of(w);
        var t = time ?? 0;
        double unit = s.Height / 152, wind = v.Wind;
        var c = w is null ? Warm(night) : Palette(w, v, night);
        static Color C(uint c) => Color.FromUInt32(0xff000000 | c);
        context.FillRectangle(new LinearGradientBrush { StartPoint = RelativePoint.TopLeft, EndPoint = new(0, 1, RelativeUnit.Relative), GradientStops = { new(C(c[0]), 0), new(C(c[1]), 1) } }, new Rect(s));

        // Sun or moon, gone behind closed clouds.
        var clear = Math.Max(0, 1 - v.Gray / 0.7) * (1 - 0.75 * v.Mist);
        if (clear > 0)
        {
            var sky = g.Fade(clear);
            uint light = night ? 0xfff1c9 : v.Smog > 0.4 ? 0xff9a5c : 0xffd166u;
            double r = s.Height * (0.13 + 0.05 * (night ? 0 : v.Heat)), x = s.Width * 0.1 + s.Height * 0.052, y = s.Height * 0.24;
            if (night)
            {
                for (var i = 0; i < 14; i++) sky.Dot(i * 61 % 100 / 100.0 * s.Width + 1.25, (8 + i * 37 % 70) / 100.0 * s.Height * 0.8 + 1.25, 1.25, light);
                sky.Fill(new CombinedGeometry(GeometryCombineMode.Exclude, Disc(new(x, y), r), Disc(new(x + r * 0.45, y - r * 0.25), r * 0.9)), light);
            }
            else
            {
                if (v.Heat > 0) foreach (var k in new[] { 1.9, 1.45 }) sky.Dot(x, y, r * k, light, 0.3 * v.Heat);
                sky.Dot(x, y, r, light);
            }
        }

        // Clouds: a few white ones, or a closed gray ceiling. The wind pushes them.
        if (w is not null && (v.Gray > 0 || w.Kind == WeatherKind.Cloud))
        {
            var dim = 1 - v.Gray * (w.Kind == WeatherKind.Storm ? 0.5 : 0.2);
            var shade = night ? Hex(0x8d / 255.0 * dim, 0x8a / 255.0 * dim, 0xa8 / 255.0 * dim) : Hex(dim, dim, dim);
            void Cloud(double x, double y, double k, double strength, bool hanging = false)
            {
                double wide = 134 * k * unit, all = s.Width + wide, at = (x * s.Width + t * (2 + 26 * wind)) % all - wide * 0.15;
                foreach (var shift in new[] { 0, -all })
                    g.Move(at + shift, y * s.Height).Scale(k * unit, (hanging ? -k : k) * unit).Fill("M0 40Q-4 12 26 14Q38 -14 70 0Q98 -12 108 16Q136 14 134 40Z", shade, strength);
            }
            if (v.Gray > 0.5) for (var i = 0; i < 7; i++) Cloud(i * 0.19, i % 2 == 0 ? 0.2 : 0.13, 1.05, 0.5 * (v.Gray - 0.3) / 0.7, true);
            foreach (var (x, y, k) in new[] { (0.02, 0.08, 0.42), (0.40, 0.03, 0.32), (0.74, 0.09, 0.46) }) Cloud(x, y, k, night ? 0.5 : 0.9);
        }

        if (w?.Kind == WeatherKind.Storm)
        {
            // A bolt with a soft glow every eight seconds. In a still picture the bolt stays.
            double p = t % 8, glow = time is null ? 1 : p < 0.7 ? 1 - p / 0.7 : 0;
            if (glow > 0)
            {
                if (time is not null) g.Box(0, 0, s.Width, s.Height, 0, 0xffffff, 0.22 * glow);
                g.Move(s.Width * 0.42, s.Height * 0.12).Scale(unit).Fill("M14 0L-2 26H8L2 48L24 18H13L22 0Z", 0xffe27a, glow);
            }
        }

        void Hill(double y0, double over, double y1, uint color) =>
            g.Fill($"M0 {y0 * s.Height}Q{s.Width * 0.4} {over * s.Height} {s.Width} {y1 * s.Height}V{s.Height}H0Z", color);
        Hill(0.72, 0.42, 0.76, c[2]);
        Hill(0.86, 0.72, 0.8, c[3]);
        if (w is null) return;

        // Banks of mist drifting over the hills.
        if (v.Mist > 0.1)
            for (var i = 0; i < 5; i++)
            {
                double wide = s.Width * 0.7, all = s.Width + wide, x = (i * 0.37 * all + t * (4 + 20 * wind) * (i % 2 == 0 ? 1 : 0.6)) % all - wide;
                g.Box(x, s.Height * (0.36 + 0.12 * i), wide, s.Height * 0.1, s.Height * 0.05, 0xffffff, (night ? 0.12 : 0.42) * v.Mist);
            }

        // Rain and snow, slanted by the wind.
        if (w.Wet || w.Kind == WeatherKind.Snow)
        {
            double slant = wind * (w.Wet ? 0.8 : 1.3), tall = s.Height + 24;
            var many = (int)((12 + (w.Wet ? 45 : 70) * w.Strength) * (1 + slant * tall / s.Width));
            for (var i = 0; i < many; i++)
            {
                var seconds = w.Wet ? 0.95 - 0.25 * w.Strength + i % 4 * 0.12 : 6 + i % 5 - 3 * wind;
                double fall = (t / seconds + i * 0.37) % 1 * tall, x = i * 61 % 100 / 100.0 * (s.Width + slant * tall) - slant * tall + slant * fall + 4, y = fall - 14;
                if (w.Wet) context.DrawLine(new Avalonia.Media.Immutable.ImmutablePen(Look.Paint(night ? 0x8fb4ea : 0xcfe4ffu, 0.8), 1.2 + w.Strength, lineCap: PenLineCap.Round), new(x, y), new(x + slant * 10, y + 10));
                else g.Dot(x + 2.5, y + 2.5, 2.5, 0xffffff);
            }
        }

        // Gusts, and leaves when it really blows.
        if (wind <= 0.2) return;
        var way = s.Width + 120;
        for (var i = 0; i < 4; i++)
            g.Move((i * 0.31 * way + t * (70 + 120 * wind)) % way - 90, s.Height * (0.2 + 0.17 * i)).Line(i % 2 == 0 ? "M0 8H52Q66 8 64 -1Q61 -8 54 -3" : "M0 0H44", 0xffffff, 2.2, 0.35 + 0.4 * wind);
        if (wind > 0.4 && w.Kind != WeatherKind.Snow)
            for (var i = 0; i < 5; i++)
            {
                var far = i * 0.23 * way + t * (60 + 110 * wind) * (1 + 0.15 * (i % 3));
                g.Move(far % way - 40, s.Height * (0.3 + 0.13 * i) + 9 * Math.Sin(far / 34)).Turn(far * 1.6).Fill("M-6 0Q0 -7 6 0Q0 7 -6 0Z", (i % 3) switch { 0 => 0xd98f4e, 1 => 0xc94e70, _ => 0xe6a93au });
            }
    }
    internal static EllipseGeometry Disc(Point p, double r) => new(new Rect(p.X - r, p.Y - r, r * 2, r * 2));
}

static class Cookie
{
    static readonly Dictionary<int, Geometry> bitten = [];
    static readonly Geometry shade = StreamGeometry.Parse("M17 3Q24 8 22 15Q18 23 8 22.300Q18 14 17 3Z");

    /// <summary>What the bites leave over.</summary>
    static Geometry Rest(int bites)
    {
        if (bitten.TryGetValue(bites, out var g)) return g;
        g = new RectangleGeometry(new Rect(-2, -2, 28, 28));
        foreach (var (x, y, r) in new[] { (21, 5, 5), (22, 12, 4), (19, 20, 6), (15, 12, 6), (13, 3, 6) }.Take(bites))
            g = new CombinedGeometry(GeometryCombineMode.Exclude, g, Scene.Disc(new(x, y), r));
        return bitten[bites] = g;
    }

    /// <param name="part">1 or more is a whole cookie, between 0 and 1 a bitten one, 0 or less an empty spot.</param>
    public static void Draw(DrawingContext g, Rect r, double part)
    {
        using var placed = g.PushTransform(Matrix.CreateScale(r.Width / 24, r.Height / 24) * Matrix.CreateTranslation(r.X, r.Y));
        if (part < 0.1) { g.DrawEllipse(null, new Pen(Look.Line, 1.6, new DashStyle([3 / 1.6, 3 / 1.6], 0)), new Point(12, 12), 9.5, 9.5); return; }
        using var bites = part < 1 ? g.PushGeometryClip(Rest(part > 0.7 ? 2 : part > 0.4 ? 3 : 5)) : default;
        g.DrawEllipse(Look.Paint(0xd98f4e), null, new Point(12, 12), 11, 11);
        g.DrawGeometry(Look.Paint(0xb96f33), null, shade);
        foreach (var (x, y, d) in new[] { (8, 8, 2), (13, 13, 2.1), (7, 15, 1.6), (15.5, 7.5, 1.5) }) g.DrawEllipse(Look.Paint(0x5b2f24), null, new Point(x, y), d, d);
    }
}
