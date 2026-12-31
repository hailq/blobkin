using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.Themes.Fluent;
using Blobkin.Core;

namespace Blobkin;

class App : Application
{
    /// <summary>Tests bring their own.</summary>
    public static Func<Store> NewStore { get; set; } = () => new Store(new Settings());

    public Store Store { get; private set; } = null!;
    public Pet Pet { get; private set; } = null!;
    public Shoulder Shoulder { get; private set; } = null!;
    public MainWindow? Window { get; private set; }
    public TrayIcon Tray { get; } = new();
    string icon = "";
    long closed = -1000;
    NativeMenuItem focus = null!, stop = null!;

    public override void Initialize()
    {
        Name = "Blobkin";
        Styles.Add(new FluentTheme());
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            Time.Format = Here.TimeFormat;
            Store = NewStore();
            Pages.Quit = () => desktop.Shutdown();
            Pet = new Pet(Store, OpenBeside) { Doorway = () => Window?.Card };
            Shoulder = new Shoulder(Store);

            var open = new NativeMenuItem("Open Blobkin");
            open.Click += (_, _) => OpenAtTray();
            var quit = new NativeMenuItem("Quit Blobkin");
            quit.Click += (_, _) => Pages.Quit();
            focus = new NativeMenuItem("Focus") { Menu = new NativeMenu() };
            foreach (var n in FocusTimer.Choices)
            {
                var x = new NativeMenuItem($"{n} Minutes");
                x.Click += (_, _) => Store.StartFocus(n);
                focus.Menu.Items.Add(x);
            }
            stop = new NativeMenuItem("Stop Focusing") { IsVisible = false };
            stop.Click += (_, _) => Store.StopFocus();
            Tray.Menu = new NativeMenu { Items = { open, focus, stop, new NativeMenuItemSeparator(), quit } };
            // The click that closed the window also reaches the icon.
            Tray.Clicked += (_, _) => { if (Window is not null) Close(); else if (Environment.TickCount64 - closed > 300) OpenAtTray(); };
            UpdateTray();
            TrayIcon.SetIcons(this, [Tray]);

            Store.Changed += () => { UpdateTray(); Pet.Update(); };
            Store.Shown += Close;
            ActualThemeVariantChanged += (_, _) => { Close(); Pet.Repaint(); };
            Store.Start();
            // First run: say hello without waiting for a click.
            if (desktop.Args?.Contains("--window") == true || Store.Welcomes && Floating.Stage is null) Dispatcher.UIThread.Post(OpenAtTray, DispatcherPriority.Background);
        }
        base.OnFrameworkInitializationCompleted();
    }

    void UpdateTray()
    {
        var s = Store.Settings;
        var waiting = Store.Waiting;
        var look = $"{s.Friend} {s.Coat} {Store.Mood} {waiting} {Store.FocusLeft}";
        if (look == icon) return;
        icon = look;
        focus.IsVisible = s.Timer is null;
        stop.IsVisible = s.Timer is not null;
        stop.Header = $"Stop Focusing ({Store.FocusLeft})";
        Tray.Icon = new WindowIcon(Icon(new Blob { Friend = s.Friend, Coat = s.Coat, Mood = Store.Mood, Tiny = true }, waiting > 0, Here.TraySize));
        Tray.ToolTipText = waiting > 0 ? $"Blobkin, {waiting} waiting" : s.Timer is not null ? $"Blobkin, focusing, {Store.Desk.Focus.Left(Store.Clock())} minutes left" : Store.Mood switch
        {
            Mood.Focus => "Blobkin, working", Mood.Cheer => "Blobkin, finished", Mood.Hungry => "Blobkin, few cookies left", Mood.Nap when Store.Desk.Snapshot is not null => "Blobkin, out of cookies", _ => "Blobkin",
        };
    }

    /// <summary>Pip in the tray. Windows has no room for a number there, so a dot says that someone waits.</summary>
    public static RenderTargetBitmap Icon(Blob look, bool dot, int size)
    {
        var picture = new RenderTargetBitmap(new PixelSize(size, size));
        using var g = picture.CreateDrawingContext();
        look.Draw(g, new Rect(0, 0, size, size));
        if (dot) g.DrawEllipse(Look.Paint(0xe5315f), new Pen(Brushes.White, size * 0.06), new Point(size * 0.8, size * 0.2), size * 0.16, size * 0.16);
        return picture;
    }

    public void OpenAtTray() => Open(w => w.PutAtTray());
    void OpenBeside(Area pip, Page page)
    {
        var was = Window is not null;
        Close();
        if (!was || page != Page.Home) Open(w => w.PutBeside(pip), page);
    }

    void Open(Action<MainWindow> put, Page page = Page.Home)
    {
        if (Window is { } w) { w.Activate(); return; }
        w = new MainWindow(Store);
        if (page != Page.Home) w.Go(page);
        Window = w;
        w.Closed += (_, _) => { if (Window == w) { Window = null; closed = Environment.TickCount64; } }; // with Escape
        if (Floating.Stage is null) w.Deactivated += (_, _) => { if (Window == w) Close(); };
        put(w);
        // Only now it knows its size and the scaling of its screen.
        w.SizeChanged += (_, _) => put(w);
        w.Show();
        put(w);
        if (Floating.Stage is null) w.Activate();
    }
    public void Close()
    {
        if (Window is not { } w) return;
        Window = null;
        closed = Environment.TickCount64;
        w.Close();
    }
}
