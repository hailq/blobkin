using System.Text;
using Avalonia;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Blobkin.Core;
using static System.Math;

namespace Blobkin;

/// <summary>A cookie comes near, or is being eaten.</summary>
enum Mouth { Open, Munch }

/// <summary>Draws Pip, from the same shapes as Blob.swift.</summary>
sealed record Blob
{
    const uint Ink = 0x3a1c38, Rosy = 0xff7a9c;
    public static readonly Rect Box = new(-10, -28, 230, 220);
    /// <summary>One round of the stars around a dizzy head, and how long a cookie takes to eat, in seconds.</summary>
    public const double Spin = 1.2, Meal = 2.1;

    public Friend Friend { get; init; }
    public Mood Mood { get; init; }
    public Coat Coat { get; init; }
    public Hat Hat { get; init; }
    /// <summary>What Pip wears because of the weather.</summary>
    public Clothes? Wears { get; init; }
    /// <summary>Moves the animation, in seconds. Null gives a still picture.</summary>
    public double? Time { get; init; }
    /// <summary>A little jump, from 0 to 1.</summary>
    public double Hop { get; init; }
    /// <summary>Tray size: bolder features, no small details.</summary>
    public bool Tiny { get; init; }
    /// <summary>Eyes shut or open. Null lets the time decide.</summary>
    public bool? Blink { get; init; }
    /// <summary>Too many clicks: spirals for eyes and stars around the head.</summary>
    public bool Dizzy { get; init; }
    public Mouth? Mouth { get; init; }
    /// <summary>Leaning in from the edge of the screen, in degrees.</summary>
    public double Lean { get; init; }
    /// <summary>In the air there is no shadow under the feet.</summary>
    public bool Aloft { get; init; }
    public Build Build { get; init; }
    public Workout? Workout { get; init; }
    /// <summary>Shows its muscles.</summary>
    public bool Flex { get; init; }
    /// <summary>Reading, dancing and so on. <see cref="Resting"/> is what really shows: only a calm Pip has time for it.</summary>
    public Pastime? Pastime { get; init; }
    public Pastime? Resting => Tiny || Dizzy || Mouth is not null || Lean != 0 || Aloft || Flex || Hop > 0 || Mood is not (Mood.Happy or Mood.Cheer) ? null : Pastime;
    public Workout? Training => Tiny || Dizzy || Mouth is not null || Lean != 0 || Mood != Mood.Focus ? null : Workout;

    /// <summary>The part of the drawing that fills the tray icon.</summary>
    Rect TinyBox => Friend switch { Friend.Cat => new(2, 18, 200, 164), Friend.Robot => new(4, 10, 192, 172), _ => new(4, 28, 192, 154) };

    /// <summary>Back and forth between 0 and 1. Always 0 in a still picture.</summary>
    double Wave(double seconds) => Time is { } t ? (1 - Cos(t * 2 * PI / seconds)) / 2 : 0;

    public void Draw(DrawingContext context, Rect place) => Draw(new Pencil(context), place);
    public void Draw(Pencil g, Rect place)
    {
        var workout = Training;
        var build = Tiny ? Build.Soft : Build;
        var rest = Resting;
        var mood = rest is null ? Mood : Mood.Happy;
        var phase = workout?.Phase(Time) ?? rest?.Phase(Time) ?? 0;
        var box = Tiny ? TinyBox : Box;
        var k = Min(place.Width / box.Width, place.Height / box.Height);
        g = g.Move(place.Center.X - box.Center.X * k, place.Center.Y - box.Center.Y * k).Scale(k);

        if (Lean != 0) g = g.Around(100, 106, turn: Lean);
        if (!Tiny && Lean == 0 && !Aloft) g.Oval(100, 181, 66, 7, 0x43203f, 0.18);
        if (mood == Mood.Nap && !Tiny) Snore(g);

        var a = g; // the whole body, moving
        void Squash(double x, double y) => a = a.Around(100, 178, x, y);
        var round = Dizzy ? (Time ?? 0) / Spin * 2 * PI : 0;
        if (Dizzy) a = a.Around(100, 178, turn: (Wears?.Umbrella == true ? 2 : 6) * Sin(round));
        else if (workout is { } w) a = w.Place(a, phase);
        else if (rest is { } r) a = r.Place(a, phase);
        else if (Hop > 0) a = a.Move(0, -40 * Sin(Hop * PI));
        else if (mood == Mood.Nap) Squash(1 + 0.04 * Wave(3.4), 1 - 0.05 * Wave(3.4));
        else if (mood == Mood.Cheer) { var h = Abs(Sin((Time ?? 0) * PI / 0.9)); a = a.Move(0, -26 * h); Squash(1 - 0.04 * h, 1 + 0.05 * h); }
        else a = a.Move(0, -6 * Wave(2.4));
        if (mood == Mood.Nap) Squash(1.1, 0.71);

        Body(g, a, mood, build, workout, rest, phase, round);

        if (Dizzy && !Tiny)
            for (var i = 0; i < 4; i++)
            {
                var at = round + i * PI / 2;
                g.Move(100 + 74 * Cos(at), 52 + 13 * Sin(at)).Scale(1 + 0.3 * Sin(at)).Fill(Looks.Star, i % 2 == 0 ? 0xffd166 : 0xfff3c4u);
            }
    }

    void Snore(Pencil g)
    {
        foreach (var (i, d) in new[] { "M158 40h16l-16 18h16", "M182 12h13l-13 15h13" }.Index())
        {
            var z = g;
            if (Time is { } t) { var p = (t + i * 1.3) / 2.6 % 1; z = g.Fade(Sin(p * PI)).Move(10 * p - 5, 10 - 22 * p); }
            z.Line(d, 0xffffff, 6);
        }
    }

    void Body(Pencil g, Pencil a, Mood mood, Build build, Workout? workout, Pastime? rest, double phase, double round)
    {
        var robot = Friend == Friend.Robot;
        double bold = Tiny ? 1.7 : 1;
        uint body = Coat.Body(), shade = Coat.Shade();

        void Arm(Pencil c, double from, double y1, double to, double y2)
        {
            // Broad shoulders carry the arms further out.
            double o = build.Wide() * (from < 100 ? -1 : 1), x1 = from + o, x2 = to + o * 0.6;
            var color = x1 < 100 ? body : shade;
            c.Line($"M{x1} {y1}Q{(x1 + x2) / 2 + (x2 > 100 ? 8 : -8)} {(y1 + y2) / 2 + 8} {x2} {y2}", color, build.ArmWidth());
            if (build.Biceps() is > 0 and var r) c.Oval(x1 + (x2 - x1) * 0.35, y1 + (y2 - y1) * 0.35, r, r * 0.9, color);
        }
        /// Bent up, with a ball of muscle.
        void Flexed()
        {
            var big = Max(12, build.Biceps() * 1.15);
            foreach (var side in new[] { -1, 1 })
            {
                var c = side < 0 ? body : shade;
                double X(double x) => 100 + side * x;
                a.Line($"M{X(62 + build.Wide())} 122L{X(90 + build.Wide() * 0.4)} 112L{X(84)} 74", c, build.ArmWidth());
                a.Oval(X(78 + build.Wide() * 0.6), 104, big, big * 0.85, c);
            }
        }
        var flex = Flex && !Tiny && !Dizzy && Mouth is null && Lean == 0 && workout is null && mood is (Mood.Happy or Mood.Hungry or Mood.Cheer);
        if (workout is { } w) w.Behind(g, a, phase, Coat, build, Arm);
        else if (flex) Flexed();
        else if (rest is { } r) r.Behind(g, a, phase, Arm);
        else if (mood is Mood.Happy or Mood.Hungry && Mouth != Blobkin.Mouth.Munch) { Arm(a, 38, 130, 18, 152); Arm(a, 162, 130, 182, 152); }

        if (Friend == Friend.Cat)
        {
            var tail = mood == Mood.Nap ? a : a.Around(160, 160, turn: 10 * Wave(mood == Mood.Cheer ? 0.9 : 2.4) - 4);
            tail.Line("M152 162Q200 160 188 116", shade, 16);
            foreach (var (ear, color) in new[] { ("M40 84L42 26L84 54Z", body), ("M160 84L158 26L116 54Z", shade) }) { a.Fill(ear, color); a.Line(ear, color, 10); }
            if (!Tiny) a.Fill("M50 66L51 42L68 54Z", 0xffb3c4);
        }
        if (robot && Hat is (Hat.None or Hat.Flower or Hat.Hearts)) { a.Line("M100 46V24", shade, 7 * bold); a.Dot(100, 20, 10, Rosy); }

        var shape = Pencil.Shape(mood == Mood.Nap ? Friend.Outline() : Friend.Outline() + build.Chest());
        if (flex)
        {
            // A soft edge, or the arm would melt into the body.
            var up = StreamGeometry.Parse(Way.Of($"M{38 - build.Wide()} 122L{10 - build.Wide() * 0.4} 112L16 74")).GetWidenedGeometry(Pencil.Tip(build.ArmWidth()));
            using (a.Clip(up)) a.Line(shape, shade, 9, cap: PenLineCap.Flat, join: PenLineJoin.Miter);
        }
        a.Fill(shape, body);
        using (a.Clip(shape))
        {
            a.Fill("M126 20Q170 110 112 190H200V20Z", shade, 0.5);
            if ((mood != Mood.Focus || workout is not null) && mood != Mood.Nap) build.Lines(a, shade);
            a.Move(68, 58).Turn(-28).Oval(0, 0, 20, 9, Coat.Light());
        }
        if (mood == Mood.Wave) { Arm(a, 38, 130, 18, 150); Arm(a.Around(160, 122, turn: 24 * Wave(0.8)), 160, 122, 188, 72); }
        if (mood == Mood.Cheer && !flex) { Arm(a, 40, 118, 14, 68); Arm(a, 160, 118, 186, 68); }

        if (robot) a.Box(46, 72, 108, 74, 24, Ink);
        if (Friend == Friend.Cat && !Tiny) a.Line("M40 112l-22-5M40 124l-22 3M160 112l22-5M160 124l22 3", Ink, 3);
        if (!Tiny && !robot) foreach (var x in new[] { 56, 144 }) a.Oval(x, 122, 10, 7, Rosy, 0.55);
        Face(a, mood, workout, rest, phase, round, robot, bold, Arm);
        workout?.Before(g, a, phase, Coat);
        rest?.Before(g, a, phase, Coat, Arm);
        if (Tiny) return;
        if (Hat == Hat.None && (workout is not null || flex || rest == Core.Pastime.Rest)) Blobkin.Training.Band(a, shape);
        if (Hat == Hat.None && rest == Core.Pastime.Doze) FreeTime.Nightcap(a);
        Hat.Draw(a);
        // No sunglasses over the spirals.
        if (Wears is { } c) Gear.Draw(c, Friend, mood == Mood.Happy && !Dizzy && Mouth is null && rest != Core.Pastime.Doze, a, Mouth is not null || rest == Core.Pastime.Rest, workout is not null || flex || rest is not null);
    }

    void Face(Pencil a, Mood mood, Workout? workout, Pastime? rest, double phase, double round, bool robot, double bold, Arm arm)
    {
        uint face = robot ? 0xc9fff0 : Ink, frame = robot ? 0xffd166 : Ink;
        var eyes = Blink ?? (Time is { } now && now % 4.6 < 0.14) ? a.Around(0, 104, 1, 0.1) : a;
        void Open(double y, double r)
        {
            if (Tiny) r *= 1.35;
            foreach (var x in new[] { 76, 124 }) { eyes.Dot(x, y, r, face); if (!Tiny) eyes.Dot(x - 3, y - 3, 3, robot ? Ink : 0xffffff); }
        }
        void Arcs(int s) { foreach (var x in new[] { 66, 114 }) a.Line($"M{x} 104q10 {s} 20 0", face, 6 * bold); }

        if (Dizzy)
        {
            foreach (var x in new[] { 76, 124 })
            {
                var spiral = new StringBuilder();
                for (var i = 0; i <= 40; i++)
                {
                    double r = i / 40.0 * 13, w = i / 40.0 * 4.4 * PI + round * (x < 100 ? 1 : -1);
                    spiral.Append(Way.Of($"L{x + r * Cos(w)} {102 + r * Sin(w)}"));
                }
                spiral[0] = 'M';
                a.Line(StreamGeometry.Parse(spiral.ToString()), face, 3.6, join: PenLineJoin.Miter);
            }
            a.Line("M84 128q5-8 10 0q5 8 10 0q5-8 11 0", face, 5.5);
        }
        else if (Mouth == Blobkin.Mouth.Open) { Open(98, 11); a.Oval(100, 126, 15, 14, face); a.Oval(100, 134, 9, 5, Rosy); }
        else if (Mouth == Blobkin.Mouth.Munch)
        {
            // Eight chews, a bite gone after every second one, and crumbs all the way.
            double t = Min(1, (Time ?? 0.7) / Meal), chew = Abs(Sin(t * 8 * PI)), left = 1 - Floor(t * 4) / 4;
            Arcs(-15); a.Oval(100, 121, 8 + 3 * chew, 3 + 5 * (1 - chew), face);
            foreach (var x in new[] { 58, 142 }) a.Oval(x, 122, 12 + 2 * chew, 9 + 2 * chew, robot ? face : Rosy, robot ? 0.25 : 0.55);
            if (left > 0.1) a.With(g => Cookie.Draw(g, new Rect(80, 122, 42, 42), left));
            if (!Tiny && Time is not null && t < 0.95)
                for (var i = 0; i < 6; i++)
                {
                    var p = (t * 4 + i * 0.37) % 1;
                    a.Dot(100 + (i % 2 == 0 ? -1 : 1) * (12 + 26 * p + i * 2), 130 - 16 * p + 60 * p * p, 2.6, 0xd98f4e, 1 - p * 0.6);
                }
            if (left > 0.1) { a.Line("M38 128Q50 146 78 148", Coat.Shade(), 21); arm(a, 38, 128, 78, 148); arm(a, 162, 128, 124, 148); }
        }
        else if (workout == Core.Workout.Lift)
        {
            a.Line("M66 92l18 6M134 92l-18 6", face, 5);
            if (Blobkin.Training.Strains(phase)) a.Line("M68 102l14 5l-14 5M132 102l-14 5l14 5", face, 5); else Open(107, 7);
            a.Line("M88 127q4-6 8 0q4 6 8 0q4-6 8 0", face, 5);
        }
        else if (workout is not null) { Open(102, 9); a.Fill("M88 116h24q-2 14-12 14q-10 0-12-14Z", face); }
        else if (rest is { } it)
        {
            var l = it.Look(phase);
            eyes = eyes.Move(l.X, l.Y);
            switch (it)
            {
                case Core.Pastime.Dance: Arcs(-15); a.Fill("M86 116h28q-3 17-14 17q-11 0-14-17Z", face); break;
                case Core.Pastime.Doze: Arcs(10); a.Line("M95 124q5 4 10 0", face, 5.5); break;
                case Core.Pastime.Rest when it.Drinks(phase): Arcs(-10); break;
                case Core.Pastime.Rest: Open(102, 9); a.Fill("M90 118h20q-2 11-10 11q-8 0-10-11Z", face); break;
                case Core.Pastime.Read: Open(103, 7.5); a.Line("M93 121q7 6 14 0", face, 5); break;
                default: Open(102, 9); a.Line("M89 119q11 11 22 0", face, 5.5); break;
            }
        }
        else switch (mood)
        {
            case Mood.Happy: Open(102, 9); a.Line("M88 119q12 12 24 0", face, 5.5 * bold); break;
            case Mood.Focus:
                Open(106, Tiny ? 5 : 7);
                foreach (var x in new[] { 76, 124 }) a.Ring(x, 104, 18, frame, 5 * bold);
                a.Line("M94 101q6-4 12 0", frame, 5 * bold);
                if (!Tiny) a.Line("M95 130h10", face, 5.5);
                a.Fill("M54 134H146L152 180H48Z", 0xfff3ec);
                a.Fill("M118 134H146L152 180H124Z", 0xecd3cf);
                a.Dot(100, 157, 6, 0xff9db5); a.Oval(50, 168, 13, 10, Coat.Body()); a.Oval(150, 168, 13, 10, Coat.Shade());
                break;
            case Mood.Wave: Open(98, 10); a.Oval(100, 124, 9, 10, face); break;
            case Mood.Cheer: Arcs(-15); a.Fill("M84 114h32q-3 20-16 20q-13 0-16-20Z", face); break;
            case Mood.Hungry:
                Open(102, 9); a.Line("M86 124q5-7 10 0q5 7 10 0q5-7 8-2", face, 5.5 * bold);
                a.Fill("M150 58q14 18 0 22q-14-4 0-22Z", 0x6fb6f2);
                break;
            case Mood.Nap: Arcs(10); a.Line("M95 124q5 5 10 0", face, 5.5 * bold); break;
        }
    }

    public RenderTargetBitmap Picture(int width, int height)
    {
        var picture = new RenderTargetBitmap(new PixelSize(width, height));
        using var g = picture.CreateDrawingContext();
        Draw(g, new Rect(0, 0, width, height));
        return picture;
    }
}
