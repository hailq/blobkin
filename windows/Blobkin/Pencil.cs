using System.Collections.Concurrent;
using System.Globalization;
using System.Runtime.CompilerServices;
using System.Text;
using Avalonia;
using Avalonia.Media;
using Avalonia.Media.Immutable;

namespace Blobkin;

/// <summary>Draws the shapes of the Mac app. Like the Mac's pen, a moved, turned or faded copy does not change the original.</summary>
readonly struct Pencil(DrawingContext g, Matrix place, double opacity)
{
    public Pencil(DrawingContext g) : this(g, Matrix.Identity, 1) { }

    // The drawings use the same few hundred shapes again and again.
    static readonly ConcurrentDictionary<string, Geometry> shapes = new();
    /// <summary>A shape that never changes. Overlapping parts count as one, as on the Mac.</summary>
    public static Geometry Shape(string path) => shapes.GetOrAdd(path, Parse);
    static Geometry Parse(string path) => StreamGeometry.Parse("F1 " + path);
    ImmutableSolidColorBrush Ink(uint color, double strength) => new(Color.FromUInt32(0xff000000 | color), opacity * strength);
    DrawingContext.PushedState Here() => g.PushTransform(place);

    public Pencil Move(double x, double y) => new(g, Matrix.CreateTranslation(x, y) * place, opacity);
    public Pencil Scale(double x, double y) => new(g, Matrix.CreateScale(x, y) * place, opacity);
    public Pencil Scale(double k) => Scale(k, k);
    /// <summary>In degrees, clockwise.</summary>
    public Pencil Turn(double degrees) => new(g, Matrix.CreateRotation(degrees * Math.PI / 180) * place, opacity);
    /// <summary>Turns, and then stretches, around a point.</summary>
    public Pencil Around(double x, double y, double wide = 1, double tall = 1, double turn = 0) => Move(x, y).Turn(turn).Scale(wide, tall).Move(-x, -y);
    public Pencil Fade(double o) => new(g, place, opacity * o);

    /// <summary>Cuts off everything outside of a shape, for every pencil, until the result is disposed.</summary>
    public IDisposable Clip(Geometry shape)
    {
        var a = g.PushTransform(place);
        var b = g.PushGeometryClip(shape);
        var c = g.PushTransform(place.Invert());
        return new Three(a, b, c);
    }
    sealed class Three(IDisposable a, IDisposable b, IDisposable c) : IDisposable { public void Dispose() { c.Dispose(); b.Dispose(); a.Dispose(); } }

    public void Fill(Geometry shape, uint color, double strength = 1) { using (Here()) g.DrawGeometry(Ink(color, strength), null, shape); }
    public void Fill(string path, uint color, double strength = 1) => Fill(Shape(path), color, strength);
    public void Fill(Way path, uint color, double strength = 1) => Fill(Parse(path.Text), color, strength);

    public static ImmutablePen Tip(double width, PenLineCap cap = PenLineCap.Round, PenLineJoin join = PenLineJoin.Round, IImmutableBrush? ink = null) => new(ink ?? Brushes.Black.ToImmutable(), width, lineCap: cap, lineJoin: join);
    public void Line(Geometry shape, uint color, double width, double strength = 1, PenLineCap cap = PenLineCap.Round, PenLineJoin join = PenLineJoin.Round)
    {
        using (Here()) g.DrawGeometry(null, Tip(width, cap, join, Ink(color, strength)), shape);
    }
    public void Line(string path, uint color, double width, double strength = 1) => Line(Shape(path), color, width, strength);
    public void Line(Way path, uint color, double width, double strength = 1) => Line(Parse(path.Text), color, width, strength);

    public void Oval(double x, double y, double rx, double ry, uint color, double strength = 1) { using (Here()) g.DrawEllipse(Ink(color, strength), null, new Point(x, y), rx, ry); }
    public void Dot(double x, double y, double r, uint color, double strength = 1) => Oval(x, y, r, r, color, strength);
    public void Ring(double x, double y, double r, uint color, double width, double strength = 1) { using (Here()) g.DrawEllipse(null, new ImmutablePen(Ink(color, strength), width), new Point(x, y), r, r); }
    public void Box(double x, double y, double width, double height, double corner, uint color, double strength = 1)
    {
        // Never rounder than half of the box, as on the Mac.
        corner = Math.Min(corner, Math.Min(width, height) / 2);
        using (Here()) g.DrawRectangle(Ink(color, strength), null, new Rect(x, y, width, height), corner, corner);
    }
    public void Frame(double x, double y, double width, double height, double corner, uint color, double line) { using (Here()) g.DrawRectangle(null, new ImmutablePen(Ink(color, 1), line), new Rect(x, y, width, height), corner, corner); }
    /// <summary>Anything else, in the same place.</summary>
    public void With(Action<DrawingContext> draw) { using (Here()) using (opacity < 1 ? g.PushOpacity(opacity) : default(IDisposable?)) draw(g); }
}

/// <summary>A path with numbers that change, like $"M{x} {y}H40". It is not kept.</summary>
[InterpolatedStringHandler]
readonly struct Way(int letters, int numbers)
{
    readonly StringBuilder all = new(letters + numbers * 7);
    public void AppendLiteral(string s) => all.Append(s);
    public void AppendFormatted(double n) => all.Append(Math.Round(n, 3).ToString("0.###", CultureInfo.InvariantCulture));
    public string Text => all.ToString();
    public static string Of(Way w) => w.Text;
}
