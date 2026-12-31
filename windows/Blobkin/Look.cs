using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Templates;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using Avalonia.Styling;
using Blobkin.Core;

namespace Blobkin;

/// <summary>Blobkin's colors, light and dark, and the small parts every page is made of.</summary>
static class Look
{
    public static bool Dark => Application.Current?.ActualThemeVariant == ThemeVariant.Dark;
    public static IImmutableSolidColorBrush Paint(uint c, double opacity = 1) => new ImmutableSolidColorBrush(Color.FromUInt32(0xff000000 | c), opacity);
    static IImmutableSolidColorBrush Mix(uint light, uint dark) => Paint(Dark ? dark : light);

    public static IImmutableSolidColorBrush Ink => Mix(0x43203f, 0xffeef0);
    public static IImmutableSolidColorBrush Soft => Mix(0x7a4a68, 0xd9b9d3);
    public static IImmutableSolidColorBrush Card => Mix(0xfff8f3, 0x33203f);
    public static IImmutableSolidColorBrush Tile => Mix(0xffe9e0, 0x4b3163);
    public static IImmutableSolidColorBrush Hot => Mix(0xc62f63, 0xff9dbb);
    public static IImmutableSolidColorBrush OnHot => Mix(0xffffff, 0x43203f);
    public static IImmutableSolidColorBrush Line => Mix(0xe3b5aa, 0x7a5f92);
    public static IImmutableSolidColorBrush Butter => Mix(0xffe39a, 0x6b5324);
    public static IImmutableSolidColorBrush Mint => Mix(0xc3f0dd, 0x245748);

    public static IImmutableSolidColorBrush Lilac => Mix(0xe2d8ff, 0x51408a);

    /// <summary>Claude is pink with a sparkle, Codex violet with a code sign. These are Blobkin's own signs, not the companies' logos.</summary>
    public static IImmutableSolidColorBrush Of(Provider p) => Paint(p == Provider.Claude ? 0xef6f8f : 0x7f78ddu);
    public static IImmutableSolidColorBrush TileOf(Provider p) => p == Provider.Claude ? Mix(0xffe1e8, 0x5c2f4f) : Mix(0xe8e5ff, 0x3d3a78);

    public static TextBlock Text(string text, double size = 13, FontWeight weight = FontWeight.Normal, IBrush? color = null, bool wrap = false, int lines = 0) => new()
    {
        Text = text, FontSize = size, FontWeight = weight, Foreground = color ?? Ink, VerticalAlignment = VerticalAlignment.Center,
        TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, MaxLines = lines,
    };

    public static StackPanel Down(double gap, params Control?[] parts) => Stack(Orientation.Vertical, gap, parts);
    public static StackPanel Across(double gap, params Control?[] parts) => Stack(Orientation.Horizontal, gap, parts);
    static StackPanel Stack(Orientation way, double gap, Control?[] parts)
    {
        var s = new StackPanel { Orientation = way, Spacing = gap };
        s.Children.AddRange(parts.OfType<Control>());
        return s;
    }

    /// <summary>One line that gives the part in the middle all the room that is left.</summary>
    public static Grid Row(double gap, Control? left, Control middle, params Control?[] right)
    {
        var g = new Grid { ColumnSpacing = 0 };
        void Add(Control c, GridLength width)
        {
            if (g.Children.Count > 0) c.Margin = new(gap, 0, 0, 0);
            c.SetValue(Grid.ColumnProperty, g.ColumnDefinitions.Count);
            g.ColumnDefinitions.Add(new(width));
            g.Children.Add(c);
        }
        if (left is not null) Add(left, GridLength.Auto);
        Add(middle, new(1, GridUnitType.Star));
        foreach (var c in right) if (c is not null) Add(c, GridLength.Auto);
        return g;
    }

    public static Border Box(Control content, IBrush color, Thickness? padding = null) => new() { Child = content, Background = color, CornerRadius = new(16), Padding = padding ?? new(12) };

    public static Control Badge(Provider p, double size = 22) => new Drawing(size, size, (g, r) =>
    {
        g.DrawRectangle(Of(p), null, r, size * 0.32, size * 0.32);
        using var scaled = g.PushTransform(Matrix.CreateTranslation(-12, -12) * Matrix.CreateScale(size * 0.034, size * 0.034) * Matrix.CreateTranslation(size / 2, size / 2));
        if (p == Provider.Claude) g.DrawGeometry(Brushes.White, null, sparkle);
        else g.DrawGeometry(null, new ImmutablePen(Brushes.White, 2.6, lineCap: PenLineCap.Round, lineJoin: PenLineJoin.Round), code);
    });
    static readonly Geometry sparkle = StreamGeometry.Parse("M12 2Q13.5 10.5 22 12Q13.5 13.5 12 22Q10.5 13.5 2 12Q10.5 10.5 12 2Z"), code = StreamGeometry.Parse("M8.500 6.500L3 12L8.500 17.500M15.500 6.500L21 12L15.500 17.500");

    static readonly Geometry bell = StreamGeometry.Parse("M12 3Q17.500 3 17.500 10Q17.500 15 20 17H4Q6.500 15 6.500 10Q6.500 3 12 3M10 20.500Q12 22 14 20.500M4 3L20 21");
    public static Control Bell(double size = 14) => new Drawing(size, size, (g, r) =>
    {
        using var scaled = g.PushTransform(Matrix.CreateScale(size / 24, size / 24));
        g.DrawGeometry(null, new ImmutablePen(Soft, 2.1, lineCap: PenLineCap.Round, lineJoin: PenLineJoin.Round), bell);
    });

    static readonly Dictionary<string, Geometry> lines = new()
    {
        ["sun"] = StreamGeometry.Parse("M12 7.500A4.500 4.500 0 1 1 12 16.500A4.500 4.500 0 1 1 12 7.500M12 2V4M12 20V22M2 12H4M20 12H22M5 5L6.300 6.300M17.700 17.700L19 19M19 5L17.700 6.300M6.300 17.700L5 19"),
        ["moon"] = StreamGeometry.Parse("M19.500 14.500A8.500 8.500 0 1 1 10 4.500A7 7 0 0 0 19.500 14.500Z"),
        ["cloud"] = StreamGeometry.Parse("M7 18.500A4.200 4.200 0 0 1 6.800 10.100A5.500 5.500 0 0 1 17.300 10.600A4 4 0 0 1 17.500 18.500Z"),
        ["partly"] = StreamGeometry.Parse("M8 19.500A3.600 3.600 0 0 1 7.900 12.300A4.800 4.800 0 0 1 17 12.800A3.400 3.400 0 0 1 17.200 19.500ZM13 3.500V5M18.500 5.500L17.500 6.600M20.500 11H19M8 6L9 7M15.800 9.600A3.600 3.600 0 0 0 9.800 8.800"),
        ["wind"] = StreamGeometry.Parse("M3 9H14A3 3 0 1 0 11 6M3 13H18A3 3 0 1 1 15 16M3 17H9"),
        ["fog"] = StreamGeometry.Parse("M4 7H20M6 11H18M4 15H20M7 19H17"),
        ["umbrella"] = StreamGeometry.Parse("M3 13A9 9 0 0 1 21 13ZM12 13V19A2.300 2.300 0 0 1 7.500 19M12 2.500V4"),
        ["storm"] = StreamGeometry.Parse("M7 14.500A4 4 0 0 1 6.800 6.600A5.500 5.500 0 0 1 17.300 7A3.800 3.800 0 0 1 17.500 14.500M13 11L9.500 16.500H13.500L11 21.500"),
        ["snow"] = StreamGeometry.Parse("M12 2.500V21.500M3.800 7.200L20.200 16.800M20.200 7.200L3.800 16.800M9.500 4L12 6.200L14.500 4M9.500 20L12 17.800L14.500 20"),
        ["check"] = StreamGeometry.Parse("M12 2.500A9.500 9.500 0 1 1 12 21.500A9.500 9.500 0 1 1 12 2.500M7.500 12.300L10.700 15.500L16.500 9"),
    };
    /// <summary>A small sign made of lines.</summary>
    public static Control Sign(string name, double size, IBrush? color = null) => new Drawing(size, size, (g, r) =>
    {
        using var scaled = g.PushTransform(Matrix.CreateScale(size / 24, size / 24));
        g.DrawGeometry(null, new Pen(color ?? Ink, 2.2, lineCap: PenLineCap.Round, lineJoin: PenLineJoin.Round), lines[name]);
    });
    public static string Sign(Weather w) => w.Kind switch
    {
        WeatherKind.Sun => w.Day ? "sun" : "moon", WeatherKind.Fog => "fog", WeatherKind.Rain => "umbrella", WeatherKind.Storm => "storm", WeatherKind.Snow => "snow",
        _ => w.Windy ? "wind" : w.Partly && w.Day ? "partly" : "cloud",
    };

    // MARK: Things to press

    static readonly IControlTemplate plain = new FuncControlTemplate<ContentControl>((b, _) => new ContentPresenter
    {
        [!ContentPresenter.ContentProperty] = b[!ContentControl.ContentProperty],
    });

    /// <summary>Anything that can be pressed, without the looks of a button.</summary>
    public static Button Press(Control content, string name, Action act, string? tip = null)
    {
        var b = new Button { Content = content, Template = plain, Cursor = new Cursor(StandardCursorType.Hand), HorizontalAlignment = HorizontalAlignment.Stretch };
        AutomationProperties.SetName(b, name);
        if (tip is not null) ToolTip.SetTip(b, tip);
        b.PointerEntered += (_, _) => content.Opacity = 0.85;
        b.PointerExited += (_, _) => content.Opacity = 1;
        b.Click += (_, _) => act();
        return b;
    }

    public static Button Pill(string text, Action act, bool hot = false)
    {
        var words = Text(text, 13, FontWeight.SemiBold, hot ? OnHot : Card);
        var b = Press(new Border { Child = words, Background = hot ? Hot : Ink, CornerRadius = new(14), Padding = new(12, 0), Height = 28 }, text, act);
        b.HorizontalAlignment = HorizontalAlignment.Left;
        b.VerticalAlignment = VerticalAlignment.Center;
        return b;
    }

    /// <summary>A switch with its name and one line about what it does.</summary>
    public static Control Switch(string title, string text, bool on, Action<bool> set)
    {
        var t = new ToggleButton { IsChecked = on, Template = plain, Cursor = new Cursor(StandardCursorType.Hand), VerticalAlignment = VerticalAlignment.Center };
        t.Content = new Drawing(36, 20, (g, r) =>
        {
            var yes = t.IsChecked == true;
            g.DrawRectangle(yes ? Paint(0x2b8f6c) : Line, null, r, 10, 10);
            g.DrawEllipse(Brushes.White, null, new Point(yes ? 26 : 10, 10), 8, 8);
        });
        AutomationProperties.SetName(t, title);
        t.IsCheckedChanged += (_, _) => { ((Control)t.Content).InvalidateVisual(); set(t.IsChecked == true); };
        return Row(10, null, Down(1, Text(title, 13, FontWeight.SemiBold), Text(text, 12, color: Soft, wrap: true)), t);
    }
}

/// <summary>A small picture drawn by hand.</summary>
sealed class Drawing : Control
{
    readonly Action<DrawingContext, Rect> draw;
    public Drawing(double width, double height, Action<DrawingContext, Rect> draw) { this.draw = draw; Width = width; Height = height; }
    public override void Render(DrawingContext g) => draw(g, new Rect(Bounds.Size));
}
