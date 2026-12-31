using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Blobkin.Core;

namespace Blobkin;

/// <summary>Pip, alive: breathing, blinking and reacting. Draws only a few pictures a second, except while something quick happens.</summary>
sealed class PipView : Control
{
    static readonly Stopwatch clock = Stopwatch.StartNew();
    static double Seconds => clock.Elapsed.TotalSeconds;

    readonly DispatcherTimer timer = new(DispatcherPriority.Render);
    Move? move;
    double began;
    (Pose Pose, Point Around)? held;

    /// <summary>Free space above, so a hat is not cut off in a jump.</summary>
    public double Headroom { get; init; }

    public PipView()
    {
        timer.Tick += (_, _) => { if (move is { } m && Seconds - began > m.Seconds) { move = null; Pace(); } InvalidateVisual(); };
    }

    public Blob Look { get; private set; } = new();
    public bool Moving { get; private set; }
    double start;
    public void Show(Blob look, bool moving)
    {
        if (look == Look && moving == Moving) return;
        // A meal starts with the first bite.
        if (look.Mouth == Mouth.Munch && Look.Mouth != Mouth.Munch) start = Seconds; else if (look.Mouth != Mouth.Munch) start = 0;
        Look = look; Moving = moving;
        Pace();
        InvalidateVisual();
    }

    /// <summary>Also a Pip that stands still can react. Whoever asks looks whether it may move at all.</summary>
    public void Play(Move m) { move = m; began = Seconds; Pace(); }

    /// <summary>Holds the body in one pose, turned around a point. Null lets it stand normally.</summary>
    public void Hold(Pose? pose, Point around = default) { held = pose is { } p ? (p, around) : null; InvalidateVisual(); }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e) { base.OnAttachedToVisualTree(e); Pace(); }
    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e) { base.OnDetachedFromVisualTree(e); timer.Stop(); }

    void Pace()
    {
        if (!Moving && move is null || !this.IsAttachedToVisualTree()) { timer.Stop(); move = null; return; }
        timer.Interval = TimeSpan.FromMilliseconds(move is not null ? 16 : Look.Dizzy || Look.Mouth == Mouth.Munch || Look.Training is not null || Look.Resting is not null ? 33 : Look.Mood switch { Mood.Cheer => 50, Mood.Wave => 70, _ => 100 });
        timer.Start();
    }

    public override void Render(DrawingContext g)
    {
        // Something to touch, also where nothing is drawn.
        g.FillRectangle(Brushes.Transparent, new Rect(Bounds.Size));
        var feet = new Point(Bounds.Width / 2, Bounds.Height - 9);
        var (pose, around) = held ?? (move?.At(Seconds - began) ?? new Pose(), feet);
        using var turned = g.PushTransform(Matrix.CreateTranslation(-around.X, -around.Y) * Matrix.CreateScale(pose.Wide, pose.Tall)
            * Matrix.CreateRotation(pose.Turn * Math.PI / 180) * Matrix.CreateTranslation(around.X + pose.X, around.Y + pose.Y));
        (Moving ? Look with { Time = Seconds - start } : Look).Draw(g, new Rect(0, Headroom, Bounds.Width, Bounds.Height - Headroom));
    }
}

/// <summary>Where Pip is in its window, so that only Pip itself takes clicks.</summary>
sealed class Outline
{
    readonly int width, height;
    readonly bool[] on;
    /// <summary>How far down the head, or the hat, starts.</summary>
    public int Top { get; }

    public Outline(Blob look, double headroom, int width, int height)
    {
        this.width = width; this.height = height;
        on = new bool[width * height];
        // Every way it moves in one outline.
        var round = look.Dizzy ? Blob.Spin : look.Mouth == Mouth.Munch ? Blob.Meal : look.Training?.Seconds() ?? look.Resting?.Seconds();
        foreach (var t in round is { } r ? [.. Enumerable.Range(0, 8).Select(i => (double?)(i * r / 8))] : new double?[] { null, 0.4, 1.2 })
        {
            using var picture = new RenderTargetBitmap(new PixelSize(width, height));
            using (var g = picture.CreateDrawingContext()) (look with { Time = t }).Draw(g, new Rect(0, headroom, width, height - headroom));
            using var copy = new WriteableBitmap(picture.PixelSize, picture.Dpi, PixelFormats.Bgra8888, AlphaFormat.Premul);
            using var pixels = copy.Lock();
            picture.CopyPixels(pixels);
            for (var y = 0; y < height; y++)
                for (var x = 0; x < width; x++)
                    // The shadow is too pale to count.
                    on[y * width + x] |= System.Runtime.InteropServices.Marshal.ReadByte(pixels.Address, y * pixels.RowBytes + x * 4 + 3) > 128;
        }
        var first = Array.IndexOf(on, true);
        Top = first < 0 ? 0 : first / width;
    }

    /// <summary>On Pip, or so close that it was meant.</summary>
    public bool Touches(Point p)
    {
        foreach (var (dx, dy) in new[] { (0, 0), (4, 0), (-4, 0), (0, 4), (0, -4), (3, 3), (-3, 3), (3, -3), (-3, -3) })
        {
            int x = (int)Math.Floor(p.X) + dx, y = (int)Math.Floor(p.Y) + dy;
            if (x >= 0 && y >= 0 && x < width && y < height && on[y * width + x]) return true;
        }
        return false;
    }
}
