namespace Blobkin.Core;

/// <summary>A piece of the screen. Y grows downwards, as on Windows.</summary>
public readonly record struct Area(double X, double Y, double Width, double Height)
{
    public double Right => X + Width;
    public double Bottom => Y + Height;
    public double Middle => X + Width / 2;
}

/// <summary>Where windows go, so that they are completely visible and do not cover Pip.</summary>
public static class Spots
{
    static double Between(double x, double low, double high) => Math.Max(low, Math.Min(x, high));

    /// <summary>The nearest spot that is completely visible, for example after a monitor was unplugged.</summary>
    public static (double X, double Y) Nearest(Area pip, IEnumerable<Area> screens) => screens
        .Select(s => (X: Between(pip.X, s.X, s.Right - pip.Width), Y: Between(pip.Y, s.Y, s.Bottom - pip.Height)))
        .DefaultIfEmpty((X: pip.X, Y: pip.Y)).MinBy(p => Math.Pow(p.X - pip.X, 2) + Math.Pow(p.Y - pip.Y, 2));

    /// <summary>Next to Pip on the roomier side, its feet level with Pip's.</summary>
    public static (double X, double Y) Beside(Area pip, double width, double height, Area screen, double gap)
    {
        var left = pip.X - screen.X > screen.Right - pip.Right;
        return (Between(left ? pip.X - width - gap : pip.Right + gap, screen.X + gap, screen.Right - width - gap),
            Between(pip.Bottom - height, screen.Y + gap, screen.Bottom - height - gap));
    }

    /// <summary>In the corner of the tray: at the bottom right, or at the top right when the taskbar is up there.</summary>
    public static (double X, double Y) Tray(double width, double height, Area screen, Area free, double gap) =>
        (free.Right - width - gap, free.Y > screen.Y + 1 ? free.Y + gap : free.Bottom - height - gap);

    /// <summary>Above Pip's head, or below when there is no room. <paramref name="head"/>: how far down in its window the head starts.</summary>
    public static (double X, double Y) Above(Area pip, double head, double width, double height, Area screen, double gap)
    {
        var y = pip.Y + head - height;
        return (Between(pip.Middle - width / 2, screen.X + gap, screen.Right - width - gap), y >= screen.Y ? y : pip.Bottom - gap);
    }
}

/// <summary>Pip in the hand: it swings after the hand and hangs still when the hand does.</summary>
public sealed class Swing
{
    double speed;
    public double Angle { get; private set; }
    /// <param name="dx">How far the hand went sideways in the last <paramref name="dt"/> seconds.</param>
    public void Step(double dx, double dt)
    {
        var pull = Math.Clamp(dx / Math.Max(dt, 0.001) * 0.022, -24, 24);
        speed += ((pull - Angle) * 170 - speed * 13) * dt;
        Angle = Math.Clamp(Angle + speed * dt, -30, 30);
    }
}
