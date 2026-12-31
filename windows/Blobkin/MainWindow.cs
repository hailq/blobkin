using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Blobkin.Core;

namespace Blobkin;

enum Page { Home, Tokens, Outfits, Stickers, Settings }

/// <summary>The window at the tray or next to Pip. It closes as soon as someone clicks anywhere else.</summary>
sealed class MainWindow : Floating
{
    const int Around = 14; // room for the shadow
    readonly Store store;
    readonly Header header;
    readonly Border tabs = new(), top = new(), inside = new() { CornerRadius = new(22), ClipToBounds = true };
    readonly DockPanel all = new();
    Welcome? welcome;
    int news = -1;
    readonly ScrollViewer body = new() { HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled };
    string shown = "";
    Pages pages;

    public Page Page { get; private set; }

    public MainWindow(Store store) : base(false)
    {
        this.store = store;
        header = new Header(store);
        pages = NewPages();
        header.SetValue(DockPanel.DockProperty, Dock.Top);
        top.SetValue(DockPanel.DockProperty, Dock.Top);
        tabs.SetValue(DockPanel.DockProperty, Dock.Bottom);
        all.Children.AddRange([header, tabs, top, body]);
        Content = new Border
        {
            Width = 340, Height = 560, Margin = new(Around), CornerRadius = new(22), Background = Look.Card, BoxShadow = new(new BoxShadow { Blur = 12, OffsetY = 3, Color = Color.FromArgb(70, 0, 0, 0) }),
            Child = inside,
        };
        store.Changed += Update;
        Closed += (_, _) => store.Changed -= Update;
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
        Go(Page.Home);
    }

    public void Go(Page p)
    {
        Page = p; shown = "";
        pages = NewPages(); // a new day for "picked" and the like
        body.Offset = default;
        Tabs();
        Update();
    }
    Pages NewPages() => new(store) { Picked = Update };

    void Tabs()
    {
        news = Page == Page.Stickers || store.Album.Still ? 0 : store.Album.Stickers.New.Count;
        var row = new Grid();
        foreach (var q in Enum.GetValues<Page>())
        {
            row.ColumnDefinitions.Add(new(1, GridUnitType.Star));
            var words = Look.Text(q.ToString(), 13, q == Page ? FontWeight.SemiBold : FontWeight.Medium);
            words.HorizontalAlignment = HorizontalAlignment.Center;
            var inner = new Panel { Children = { words } };
            if (q == Page.Stickers && news > 0) inner.Children.Add(new Border { Width = 7, Height = 7, CornerRadius = new(3.5), Background = Look.Hot, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new(0, 3, 2, 0) });
            var b = Look.Press(new Border { Child = inner, Height = 32, Margin = new(1, 0), CornerRadius = new(12), Background = q == Page ? Look.Card : Brushes.Transparent }, q == Page.Stickers && news > 0 ? $"{q}, {news} new" : q.ToString(), () => Go(q));
            b.SetValue(Grid.ColumnProperty, (int)q);
            row.Children.Add(b);
        }
        tabs.Child = row; tabs.Padding = new(5, 6); tabs.Background = Look.Tile;
    }

    /// <summary>Builds the page again, but only when it would look different. So nothing vanishes under a click.</summary>
    void Update()
    {
        if (store.Welcomes)
        {
            inside.Child = welcome ??= new Welcome(store, NewPages());
            welcome.Update();
            return;
        }
        if (inside.Child != all) { inside.Child = all; welcome = null; }
        header.Update();
        if (Page == Page.Stickers) pages.Visit();
        else if (!store.Album.Still && store.Album.Stickers.New.Count != news) Tabs();
        var now = pages.Key(Page);
        if (now == shown) return;
        shown = now;
        var at = body.Offset;
        var page = pages.Build(Page);
        top.Child = Page == Page.Stickers ? pages.Album() : null;
        page.Margin = Page == Page.Stickers ? new(12, 4, 12, 12) : Page == Page.Settings ? new(14, 9) : new(12);
        body.Content = page;
        Dispatcher.UIThread.Post(() => body.Offset = at, DispatcherPriority.Loaded);
    }
    public void Redraw() { shown = ""; Update(); }

    /// <summary>Where it is, without the room for the shadow.</summary>
    public Area Card => new(Position.X + Around * Dots, Position.Y + Around * Dots, 340 * Dots, 560 * Dots);
    public void PutAtTray() { var s = MainScreen; Put(Spots.Tray(340 * Dots, 560 * Dots, s.All, s.Free, 12 * Dots)); }
    public void PutBeside(Area pip) => Put(Spots.Beside(pip, 340 * Dots, 560 * Dots, ScreenAt(new((int)pip.Middle, (int)(pip.Y + pip.Height / 2))).Free, 8 * Dots));
    void Put((double X, double Y) p) => MoveTo((p.X - Around * Dots, p.Y - Around * Dots));
}

/// <summary>Pip on its hills, and what it has to say.</summary>
sealed class Header : Panel
{
    readonly Store store;
    readonly PipView pip = new() { Headroom = 16, Width = 142, Height = 152, HorizontalAlignment = HorizontalAlignment.Left, Cursor = new Cursor(StandardCursorType.Hand) };
    readonly TextBlock title = Look.Text("", 16, FontWeight.Bold, wrap: true), text = Look.Text("", 13, color: Look.Soft, wrap: true);
    readonly Border chip = new() { Height = 20, CornerRadius = new(10), Padding = new(8, 0), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Margin = new(130, 0, 10, 6), IsVisible = false };
    readonly Drawing scene;
    readonly DispatcherTimer calm = new() { Interval = TimeSpan.FromSeconds(2) }, hop = new() { Interval = TimeSpan.FromSeconds(0.5) }, sky = new() { Interval = TimeSpan.FromMilliseconds(50) };
    readonly System.Diagnostics.Stopwatch watch = System.Diagnostics.Stopwatch.StartNew();
    readonly Spin spin = new();
    Weather? weather;
    bool dizzy;
    int boops;

    public Header(Store store)
    {
        this.store = store;
        Height = 152; ClipToBounds = true;
        var tip = new Border { Width = 14, Height = 14, CornerRadius = new(4), Background = Look.Card, RenderTransform = new RotateTransform(45), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Margin = new(-5, 0, 0, 0) };
        var bubble = new Panel { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Margin = new(142, 0, 14, 0) };
        bubble.Children.AddRange([tip, new Border { CornerRadius = new(18), Background = Look.Card, Padding = new(14, 10), Child = Look.Down(2, title, text) }]);
        scene = new Drawing(double.NaN, double.NaN, (g, r) => Scene.Draw(g, r.Size, store.Night, store.Sky.Now, sky.IsEnabled ? watch.Elapsed.TotalSeconds : null));
        Children.AddRange([scene, pip, bubble, chip]);
        AutomationProperties.SetName(pip, "Pip");
        pip.PointerPressed += (_, _) => Boop();
        calm.Tick += (_, _) => { calm.Stop(); Update(); };
        hop.Tick += (_, _) => { hop.Stop(); Update(); };
        sky.Tick += (_, _) => scene.InvalidateVisual();
        DetachedFromVisualTree += (_, _) => sky.Stop();
    }

    void Boop()
    {
        if (dizzy) return;
        store.Remember(Sticker.Boop);
        if (spin.Click(store.Clock()) && store.Mood != Mood.Nap)
        {
            dizzy = true;
            store.Remember(Sticker.Dizzy);
            DispatcherTimer.RunOnce(() => { dizzy = false; Update(); }, TimeSpan.FromSeconds(4));
        }
        else if (store.Moves)
        {
            hop.Stop(); hop.Start();
            pip.Play(store.Mood == Mood.Nap ? Move.Stir : Touch.Reaction(store.Settings.Friend, Touch.Spot.Face));
        }
        boops++;
        calm.Stop(); calm.Start();
        Update();
    }

    (string, string) Words()
    {
        const string free = "Nothing needs you right now.";
        if (store.Desk.Snapshot is not { } s) return ("Waking up…", "Reading the last three weeks.");
        if (dizzy) return ("Whoa…", "Everything is spinning!");
        if (calm.IsEnabled) return (Touch.Giggle(store.Settings.Name, boops), "That tickles.");
        var mood = store.Mood;
        if (mood != Mood.Wave)
        {
            if (store.Settings.Timer is not null) return ("Shh, focusing", store.FocusLeft + ". Only questions get through.");
            if (store.Desk.Focus.Finished is { } t) return (Core.Focus.DoneTitle, Core.Focus.Done(t));
        }
        var pastime = store.Desk.Pastime(store.Now);
        switch (mood)
        {
            case Mood.Focus: return (store.Desk.Workout(store.Now) switch { Workout.Run => "On the run!", Workout.Lift => "One more rep!", Workout.Bike => "Pedal, pedal!", _ => "Shh, we’re working" }, free);
            case Mood.Wave: return ("Over here!", store.Waiting == 1 ? "Someone has a question for you." : $"{store.Waiting} sessions need you.");
            case Mood.Cheer: return (pastime == Pastime.Rest ? "Phew! We did it!" : "We did it!", "Finished and ready to look at.");
            case Mood.Hungry: return ("Getting hungry…", store.Desk.HungryWords(store.Now));
            case Mood.Nap:
                var wake = s.Active.Select(p => s.Tightest(p, store.Now)).OfType<Limit>().Min(l => (double?)l.ResetsAt);
                return ("Zzz…", "Out of cookies." + (wake is { } w ? $" I’ll wake up at {Time.Refill(w, store.Now)}." : ""));
        }
        if (store.Special is { } day) return (day.Title, day.Text);
        if (pastime is { } p) return (p.Header(), free);
        return s.Limits.Count == 0 && s.Active.Count == 0 ? ("Hello!", "Start Claude Code or Codex and I’ll watch.") : ("All calm!", "A good time for something big.");
    }

    public void Update()
    {
        var (o, d, now) = (store.Settings, store.Desk, store.Now);
        var workout = d.Workout(now);
        pip.Show(new Blob
        {
            Friend = o.Friend, Coat = o.Coat, Hat = store.Hat, Mood = dizzy || hop.IsEnabled && workout is not null ? Mood.Happy : store.Mood, Wears = Clothes.For(store.Sky.Now), Dizzy = dizzy, Build = store.Gym.Build,
            Workout = hop.IsEnabled ? null : workout, Flex = d.Victory(now) || hop.IsEnabled && store.Gym.Build > Build.Soft, Pastime = dizzy ? null : d.Pastime(now),
        }, store.Moves);
        (title.Text, text.Text) = Words();
        var w = store.Sky.Now;
        if (store.Moves && Scene.Moves(w)) sky.Start(); else sky.Stop();
        if (w == weather) return;
        weather = w;
        scene.InvalidateVisual();
        chip.IsVisible = w is not null;
        if (w is null || store.Sky.City is not { } city) return;
        chip.Background = Look.Card;
        var name = Look.Text(city.Name, 11, FontWeight.Medium);
        chip.Child = Look.Row(4, Look.Sign(Look.Sign(w), 13), name, Look.Text(w.Words(Here.Fahrenheit), 11, FontWeight.Medium));
    }
}

/// <summary>The first run: meet Pip, look for Claude Code and Codex, let Pip out on the desktop, choose how Pip may call you.
/// Nothing is switched on here without a click, and closing the window half way keeps the place.</summary>
sealed class Welcome : DockPanel
{
    readonly Store store;
    readonly Pages pages;
    readonly PipView pip = new() { Width = 168, Height = 160, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom };
    readonly TextBlock title = Look.Text("", 20, FontWeight.Bold, wrap: true), text = Look.Text("", 13, color: Look.Soft, wrap: true);
    readonly ScrollViewer body = new() { HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled };
    readonly Border bottom = new() { Padding = new(16, 0, 16, 14) };
    string shown = "";

    Settings Set => store.Settings;
    bool Knows => Set.Drags >= Settings.KnowsShaking;

    public Welcome(Store store, Pages pages)
    {
        this.store = store; this.pages = pages;
        var top = new Panel { Height = 176, ClipToBounds = true, Children = { new Drawing(double.NaN, double.NaN, (g, r) => Scene.Draw(g, r.Size, false)), pip } };
        title.TextAlignment = text.TextAlignment = TextAlignment.Center;
        var words = Look.Down(3, title, text);
        words.Margin = new(16, 12, 16, 0);
        top.SetValue(DockProperty, Dock.Top); words.SetValue(DockProperty, Dock.Top); bottom.SetValue(DockProperty, Dock.Bottom);
        Children.AddRange([top, words, bottom, body]);
    }

    (Mood, string, string) Words() => Set.Welcome switch
    {
        1 => (Mood.Wave, "Hi! I’m new here.", "I’ll watch your AI sessions, so you don’t have to."),
        2 => (Mood.Focus, "May I peek?", "I look for Claude Code and Codex on this PC."),
        3 when !Set.Pet => (Mood.Happy, "May I come out?", "I can live on your desktop, too."),
        3 when Knows => (Mood.Cheer, "You’ve got it!", "That’s how you get me out of the way."),
        3 => (Mood.Happy, "I’m out here!", "Now shake the pointer over me."),
        _ => (Mood.Cheer, "All set!", "I live down in your taskbar. Click me any time."),
    };

    public void Update()
    {
        (var mood, title.Text, text.Text) = Words();
        var step = Set.Welcome;
        pip.Show(new Blob { Friend = Set.Friend, Coat = Set.Coat, Mood = mood }, store.Moves);
        pip.Opacity = step == 3 && Set.Pet ? 0 : 1; // it is on the desktop now
        var now = string.Join('|', [step, Set.Friend, Set.Coat, Set.Pet, Knows, Set.Notify, store.HelperOn, store.OfferHelper, store.HelperTrouble, store.HasCodex, store.Sky.City, store.Sky.Message, .. store.Sky.Results]);
        if (now == shown) return;
        shown = now;
        var page = step switch { 1 => Meet(), 2 => Peek(), 3 => Out(), _ => Call() };
        page.Margin = new(16, 12);
        body.Content = page;
        var dots = Look.Across(6, [.. Enumerable.Range(1, Settings.Steps).Select(i => new Border { Width = i == step ? 22 : 8, Height = 8, CornerRadius = new(4), Background = i == step ? Look.Hot : Look.Line })]);
        dots.HorizontalAlignment = HorizontalAlignment.Center;
        AutomationProperties.SetName(dots, $"Step {step} of {Settings.Steps}");
        bottom.Child = Look.Down(10, Buttons(), dots);
    }

    Control Meet()
    {
        static Control Middle(Control c) { c.HorizontalAlignment = HorizontalAlignment.Center; return c; }
        return Look.Down(14, Middle(Look.Text("Who am I, and what’s my name?", 13, FontWeight.SemiBold)), pages.Friends(), Middle(pages.Name(180)), Middle(pages.Coats(36)));
    }

    Control Peek()
    {
        var all = Look.Down(8);
        if (store.OfferHelper)
        {
            all.Children.Add(Tile("Claude Code needs a small helper",
                "It adds a few lines to Claude Code’s settings, so I can hear questions and see your limits. In the terminal it also adds a status line. It never notes what you or Claude write. You can take it out in Settings.", Look.Butter));
            if (store.HelperTrouble is { } p) all.Children.Add(Look.Text(p + ".", 12, wrap: true));
        }
        else if (store.HelperOn is { } on) all.Children.Add(Tile("Claude Code is ready", on ? "My helper is in place." : "AI Cockpit’s helper already tells me everything.", Look.Mint));
        if (store.HasCodex) all.Children.Add(Tile("Codex is ready", "Nothing to set up.", Look.Mint));
        if (store.HelperOn is null && !store.HasCodex) all.Children.Add(Tile("I can’t see either one yet", "That’s fine. I’ll notice when you start using them.", Look.Tile));
        return all;
    }

    Control Out() => Set.Pet
        ? Look.Down(8, Tile("Shake the pointer over me", "I hop to a better place. Twice, and I hide at the side of the screen.", Knows ? Look.Mint : Look.Butter, Knows),
            Tile("Drag me", "Carry me anywhere. At the left or right side I hide and only look out.", Look.Tile),
            Tile("Click me", "I tell you what’s going on. A right-click has cookies and a focus timer.", Look.Tile))
        : Look.Down(8, Tile("I tell you right away", "When a session has a question or is finished, I say so.", Look.Mint),
            Tile("Your windows come first", "Am I in your way? Shake the pointer over me, and I hop aside.", Look.Butter));

    Control Call() => Look.Down(12,
        Look.Switch("Notifications", "A tap on the shoulder when a session needs you", Set.Notify, on => Set.Notify = on),
        Here.CanOpenAtLogin || Floating.Stage is not null ? Look.Switch("Open at login", "I’m there when Windows starts", Here.OpensAtLogin, on => Here.OpensAtLogin = on) : null,
        pages.Cities());

    Control Buttons()
    {
        Button Wide(string words, Action act, bool hot = false)
        {
            var t = Look.Text(words, 14, FontWeight.SemiBold, hot ? Look.OnHot : Look.Ink);
            t.HorizontalAlignment = HorizontalAlignment.Center;
            return Look.Press(new Border { Child = t, Height = 36, CornerRadius = new(18), Background = hot ? Look.Hot : Look.Tile }, words, act);
        }
        static Grid Two(Control a, Control b)
        {
            b.SetValue(Grid.ColumnProperty, 1);
            return new Grid { ColumnDefinitions = new("*,*"), ColumnSpacing = 8, Children = { a, b } };
        }
        switch (Set.Welcome)
        {
            case 1: return Wide("Nice to meet you", () => Set.Welcome = 2, true);
            case 2: return store.OfferHelper ? Two(Wide("Not now", () => { Set.AskedHelper = true; Set.Welcome = 3; }), Wide("Add the helper", () => store.SetHelper(true), true)) : Wide("Next", () => Set.Welcome = 3, true);
            case 3: return Set.Pet ? Wide("Next", () => { Set.AskedPet = true; Set.Welcome = 4; }, true)
                : Two(Wide("Stay inside", () => { Set.AskedPet = true; Set.Welcome = 4; }), Wide("Come out!", () => Set.Pet = true, true));
            default: return Wide("Let’s go", () => { Set.AskedNotify = true; Set.Welcome = Settings.Steps + 1; }, true);
        }
    }

    static Border Tile(string title, string text, IBrush color, bool done = false) =>
        Look.Box(Look.Down(3, Look.Across(5, Look.Text(title, 13, FontWeight.SemiBold), done ? Look.Sign("check", 14) : null), Look.Text(text, 12, wrap: true)), color, new(12, 10));
}
