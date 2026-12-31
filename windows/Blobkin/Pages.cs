using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Blobkin.Core;

namespace Blobkin;

/// <summary>What the pages show. Each page is built again whenever its key changes.</summary>
sealed class Pages(Store store)
{
    int picked = 6;
    string typed = "";
    Settings Set => store.Settings;
    double Now => store.Now;

    public string Key(Page p)
    {
        var s = store.Desk.Snapshot;
        IEnumerable<object?> Parts() => p switch
        {
            Page.Home => [s is null, store.Sky.Now, store.Sky.City, store.FocusLeft, Set.AskedNotify, Set.Notify, Set.AskedPet, Set.Pet, Set.AskedHelper, store.OfferHelper, store.HelperOn, store.HelperTrouble, store.NoLimits, Set.Details, Set.HidClaudeHint, Set.HidCodexHint, .. Set.Muted,
                .. store.Visible.SelectMany(x => new object?[] { Desk.Key(x), x.Name, x.State, x.Detail, Smalltalk.Ago(x.Since, Now), store.CanShow(x) }),
                .. s?.Limits.SelectMany(l => new object?[] { l.Provider, l.Label, Percent(l), l.ResetsAt, Now >= l.ResetsAt, l.Estimated, Age(l) }) ?? [], .. s?.Active.Cast<object?>() ?? []],
            Page.Tokens => [picked, .. s?.Week.Cast<object?>() ?? [], .. s?.Projects.Cast<object?>() ?? []],
            Page.Outfits => [Set.Friend, Set.Coat, Set.Hat, Set.Days(store.Clock()), Set.DressUp, store.Special, store.Gym.Build, store.Gym.Muscle.Build, store.Gym.Words(Now)],
            Page.Stickers => [Set.Friend, Set.Coat, sticker, store.Album.Stickers.Count],
            _ => [Set.Details, Set.Notify, Set.Pet, Set.Quiet, store.HelperOn, store.HelperText, store.Sky.City, store.Sky.Message, .. store.Sky.Results],
        };
        return string.Join('|', Parts());
    }

    public Control Build(Page p) => p switch { Page.Home => Home(), Page.Tokens => Tokens(), Page.Outfits => Outfits(), Page.Stickers => Stickers(), _ => Choices() };

    // MARK: Home

    Control Home()
    {
        var all = Look.Down(8);
        if (store.Sky is { Now: { } weather, City: { } city }) all.Children.Add(Sky(city, weather));
        if (Set.Timer is not null)
        {
            var words = Look.Down(1, Look.Text("Focus timer", 14, FontWeight.SemiBold), Look.Text(store.FocusLeft, 12));
            words.VerticalAlignment = VerticalAlignment.Center;
            all.Children.Add(Look.Box(Look.Row(8, null, words, Look.Pill("Stop", store.StopFocus)), Look.Lilac, new(12, 7, 8, 7)));
        }
        if (store.Desk.Snapshot is not { } s) return all;
        if (!Set.AskedPet && !Set.Pet)
            all.Children.Add(Ask("May I come out on your desktop?", "I’ll tell you right away when a session needs you or is finished. Shake the pointer over me, and I hop out of the way.",
                "Come out!", () => { Set.AskedPet = true; Set.Pet = true; }, "Stay inside", () => Set.AskedPet = true));
        else if (AsksHelper)
            all.Children.Add(Ask("May I listen to Claude Code?",
                "I’d add a small helper to Claude Code’s settings. It notes project names, what Claude is doing and your limits, never what you or Claude write. In the terminal it also adds a status line. You can take it out in Settings.",
                "Yes, please", () => store.SetHelper(true), "No, thanks", () => Set.AskedHelper = true, store.HelperTrouble));
        else if (!Set.AskedNotify && !Set.Notify)
            all.Children.Add(Ask("May I tap you on the shoulder when a session needs you?", null, "Yes, please", () => { Set.AskedNotify = true; Set.Notify = true; }, "No, thanks", () => Set.AskedNotify = true));

        var seen = store.Visible;
        all.Children.AddRange(seen.Where(x => x.State == State.Needs).Select(Line));
        foreach (var p in new[] { Provider.Claude, Provider.Codex })
        {
            if (s.Jar(p, Now) is { } jar) all.Children.Add(Jar(p, s.Limits.Where(l => l.Provider == p).ToList(), jar));
            // The question about the helper already explains Claude's missing cookies.
            else if (!(p == Provider.Claude && AsksHelper) && store.Desk.Hint(p, store.Places, store.OfferHelper, store.NoLimits) is var (title, text))
                all.Children.Add(Look.Box(Look.Row(8, Top(Look.Badge(p)), Look.Down(6, Look.Text(title, 13, FontWeight.SemiBold, wrap: true), Look.Text(text, 12, color: Look.Soft, wrap: true),
                    Look.Pill("Got it", () => { if (p == Provider.Claude) Set.HidClaudeHint = true; else Set.HidCodexHint = true; }))), Look.TileOf(p)));
        }
        all.Children.AddRange(seen.Where(x => x.State != State.Needs).Select(Line));
        foreach (var m in Set.Muted)
        {
            var row = Look.Row(6, Look.Bell(), Look.Text($"{m} is muted", 12, color: Look.Soft), Look.Press(Look.Text("Unmute", 12, FontWeight.SemiBold), $"Unmute {m}", () => store.Desk.Mute(m, false)));
            row.Margin = new(10, 0);
            all.Children.Add(row);
        }
        if (seen.Count == 0)
        {
            var none = Look.Text("No sessions right now.", color: Look.Soft);
            none.HorizontalAlignment = HorizontalAlignment.Center; none.Margin = new(0, 9);
            all.Children.Add(none);
        }
        return all;
    }

    static readonly uint[] levels = [0x3fae6b, 0xe8b82e, 0xf08a3c, 0xd9445c, 0x8f5bbd, 0x7a2e3e];
    /// <summary>The city's weather and air.</summary>
    static Control Sky(City city, Weather w)
    {
        var f = Here.Fahrenheit;
        TextBlock? Small(string text) => text.Length == 0 ? null : Look.Text(text, 12, color: Look.Soft, wrap: true);
        // The air has its own line below.
        var all = Look.Down(1, Look.Row(6, null, Look.Text(city.Name, 14, FontWeight.SemiBold), Look.Text((w with { Air = null }).Words(f), 12, FontWeight.SemiBold)), Small(w.More(f)), Small(w.AirWords(f)));
        if (w.Air is { } a)
        {
            var scale = new Drawing(double.NaN, 9, (g, r) =>
            {
                var wide = (r.Width - 15) / 6;
                for (var i = 0; i < 6; i++)
                {
                    double h = i == a.Level ? 9 : 5;
                    g.DrawRectangle(Look.Paint(levels[i], i == a.Level ? 1 : 0.25), null, new Rect(i * (wide + 3), (9 - h) / 2, wide, h), h / 2, h / 2);
                }
            }) { VerticalAlignment = VerticalAlignment.Center };
            var line = Look.Row(6, Look.Text("Air", 12, FontWeight.SemiBold), scale, Look.Text($"{a.Aqi}, {a.Title}", 12, FontWeight.SemiBold));
            line.Margin = new(0, 6, 0, 3);
            all.Children.AddRange([line, Small(a.Advice)!]);
            ToolTip.SetTip(all, "US air quality index. Up to 50 is good, above 150 is unhealthy");
        }
        return Look.Box(all, Look.Tile, new(12, 9));
    }

    static Control Top(Control c) { c.VerticalAlignment = VerticalAlignment.Top; return c; }

    bool AsksHelper => store.OfferHelper && !Set.AskedHelper;

    static Control Ask(string title, string? text, string yes, Action onYes, string no, Action onNo, string? trouble = null) =>
        Look.Box(Look.Down(8, Look.Text(title, 13, FontWeight.SemiBold, wrap: true), text is null ? null : Look.Text(text, 12, wrap: true),
            Look.Across(8, Look.Pill(yes, onYes, true), Look.Pill(no, onNo)),
            trouble is null ? null : Look.Text(trouble + ".", 12, FontWeight.SemiBold, wrap: true)), Look.Butter);

    Control Line(Session s)
    {
        var needs = s.State == State.Needs && !s.LimitReached;
        var can = store.CanShow(s) && !s.LimitReached;
        var words = Look.Down(1, Look.Text(s.Name, 14, FontWeight.SemiBold), Look.Text($"{s.Detail}, {Smalltalk.Ago(s.Since, Now)}", 12, wrap: true, lines: 2));
        words.VerticalAlignment = VerticalAlignment.Center;
        var mute = Look.Press(new Border { Child = Look.Bell(), Padding = new(5, 7), Background = Brushes.Transparent }, $"Mute {s.Project}", () => store.Desk.Mute(s.Project, true), $"Mute {s.Project}. I won’t tell you about its sessions.");
        mute.VerticalAlignment = VerticalAlignment.Center;
        var button = s.State == State.Working ? null : can ? Look.Pill("Show me", () => store.Show(s), needs) : Look.Pill("Got it", () => store.Dismiss(s));
        var box = Look.Box(Look.Row(8, Look.Badge(s.Provider, 26), words, mute, button), needs ? Look.Butter : s.State == State.Working || s.LimitReached ? Look.Tile : Look.Mint, new(10, 7, 8, 7));
        box.MinHeight = 46;
        ToolTip.SetTip(words, $"{s.Name}, a {s.Provider} session in {s.Project}");
        return box;
    }

    string Percent(Limit l) => $"{Math.Round(l.Left(Now), MidpointRounding.AwayFromZero)}% left";
    string About(Limit l) => $"{l.Label}: {(Now >= l.ResetsAt ? "refilled at" : "refills")} {Time.Refill(l.ResetsAt, Now)}";
    /// <summary>Readings only arrive while an app is used, so an old one says how old it is.</summary>
    string? Age(Limit l) => Now - l.At > 10 * Time.Minute ? $"last used {Smalltalk.Ago(l.At, Now)} ago" : null;

    Control Jar(Provider p, List<Limit> limits, Limit jar)
    {
        var left = jar.Left(Now);
        var head = Look.Row(6, Look.Badge(p), Look.Across(6, Look.Text(p.ToString(), 14, FontWeight.SemiBold), Age(jar) is { } a ? Look.Text(a, 11, color: Look.Soft) : null),
            Look.Text(left < 1 ? $"Empty, more at {Time.Refill(jar.ResetsAt, Now)}" : Percent(jar), 12, FontWeight.SemiBold));
        var cookies = new Drawing(double.NaN, 24, (g, r) =>
        {
            double w = Math.Min(r.Height, r.Width / 10 - 4), step = (r.Width - w) / 9;
            for (var i = 0; i < 10; i++) Cookie.Draw(g, new Rect(i * step, (r.Height - w) / 2, w, w), left / 10 - i);
        });
        var all = Look.Down(5, head, cookies);
        foreach (var l in limits.Where(l => l != jar))
        {
            var rest = l.Left(Now);
            var low = rest < 20;
            var color = low ? Look.Hot : Look.Soft;
            var bar = new Drawing(double.NaN, 5, (g, r) =>
            {
                using (g.PushOpacity(0.45)) g.DrawRectangle(Look.Line, null, r, 2.5, 2.5);
                g.DrawRectangle(Look.Of(p), null, new Rect(0, 0, Math.Max(5, r.Width * rest / 100), 5), 2.5, 2.5);
            });
            all.Children.Add(Look.Row(8, Look.Text(l.Label, 12, low ? FontWeight.SemiBold : FontWeight.Normal, color), bar,
                Look.Text(Percent(l) + (low ? $" until {Time.Refill(l.ResetsAt, Now)}" : ""), 12, low ? FontWeight.SemiBold : FontWeight.Normal, color)));
        }
        if (Set.Details)
            all.Children.Add(Look.Text(string.Join('\n', limits.Select(About).Concat(limits.Exists(l => l.Estimated) ? ["Estimated from your tokens"] : [])), 12, color: Look.Soft, wrap: true));
        return Look.Press(Look.Box(all, Look.TileOf(p), new(12, 9)), $"{p}: " + string.Join(". ", limits.Select(l => $"{Percent(l)}, {About(l)}")), () => Set.Details = !Set.Details,
            Set.Details ? "Hide refill times" : "Show refill times");
    }

    // MARK: Tokens

    Control Tokens()
    {
        if (store.Desk.Snapshot is not { Week.Count: 7 } s) return new Panel();
        var numbers = Look.Text("", 20, FontWeight.Bold);
        var words = Look.Text("", 12, color: Look.Soft, wrap: true);
        var top = Math.Max(1, s.Week.Max(d => d.Total));
        var bars = new Grid { Height = 122 };
        var plates = new List<(Border Plate, TextBlock Name)>();
        void Pick(int i)
        {
            picked = i;
            var d = s.Week[i];
            numbers.Text = $"{Smalltalk.Compact(d.Total)} tokens";
            words.Text = $"Written {(i == 6 ? "today" : "on " + Time.Weekday(d.Start + Time.Hour, true))}: Claude {Smalltalk.Compact(d.Claude)}, Codex {Smalltalk.Compact(d.Codex)}";
            foreach (var (j, (plate, name)) in plates.Index()) { plate.Background = i == j ? Look.Card : Brushes.Transparent; name.FontWeight = i == j ? FontWeight.Bold : FontWeight.Medium; }
        }
        for (var i = 0; i < 7; i++)
        {
            var (me, d) = (i, s.Week[i]);
            Border? Bar(double n, Provider p) => n > 0 ? new Border { Height = Math.Max(3, n / top * 86), CornerRadius = new(4), Background = Look.Of(p) } : null;
            var name = Look.Text(i == 6 ? "Today" : Time.Weekday(d.Start + Time.Hour, false), 11);
            name.HorizontalAlignment = HorizontalAlignment.Center;
            var stack = Look.Down(2, Bar(d.Codex, Provider.Codex), Bar(d.Claude, Provider.Claude), name);
            stack.VerticalAlignment = VerticalAlignment.Bottom;
            var plate = new Border { Child = stack, Padding = new(3, 4), CornerRadius = new(8), Height = 122 };
            plates.Add((plate, name));
            var b = Look.Press(plate, $"{Time.Weekday(d.Start + Time.Hour, true)}: Claude {Smalltalk.Compact(d.Claude)}, Codex {Smalltalk.Compact(d.Codex)} tokens", () => Pick(me));
            b.PointerEntered += (_, _) => Pick(me);
            b.Margin = new(1.5, 0);
            b.SetValue(Grid.ColumnProperty, i);
            bars.ColumnDefinitions.Add(new(1, GridUnitType.Star));
            bars.Children.Add(b);
        }
        Pick(picked);
        var busiest = s.Projects.Count == 0 ? null : Look.Down(5, [Look.Text("Busiest projects this week", 13, FontWeight.SemiBold),
            .. s.Projects.Take(3).Select(p => Look.Row(8, null, Look.Text(p.Name, 12), Look.Text(Smalltalk.Compact(p.Output), 12)))]);
        return Look.Down(10, Look.Down(1, numbers, words), Look.Box(bars, Look.Tile, new(8)),
            Look.Across(14, [.. new[] { Provider.Claude, Provider.Codex }.Select(p => Look.Across(5, Look.Badge(p, 16), Look.Text(p.ToString(), 12)))]), busiest);
    }

    // MARK: Outfits

    Control Outfits()
    {
        var days = Set.Days(store.Clock());
        var gym = store.Gym;
        var builds = Columns(4, Enum.GetValues<Build>().Select(b =>
        {
            var locked = gym.Locked(b);
            return Choice(new Blob { Friend = Set.Friend, Coat = Set.Coat, Build = b, Flex = true }, 58, b.ToString(), locked ? $"{b.Needs()} workouts" : gym.Build == b ? "That’s me" : " ", gym.Build == b, locked, () => gym.Choose(b));
        }));
        return Look.Down(12, Look.Row(8, null, Name(), Coats()), Friends(), Look.Down(6, builds, Look.Text(gym.Words(Now), 12, color: Look.Soft, wrap: true)),
            Look.Text($"{(days == 1 ? "Our first day together" : $"{days} days together")}. New hats come with days, never with tokens.", 12, color: Look.Soft, wrap: true),
            Look.Switch("Special days", store.Special is not null ? "I’m dressed up today. Then I wear your hat again" : "I dress up for holidays and my birthday", Set.DressUp, on => Set.DressUp = on),
            Columns(3, Settings.Wardrobe.Select(h =>
            {
                var wait = Settings.Day(h) - days;
                return Choice(new Blob { Friend = Set.Friend, Coat = Set.Coat, Hat = h, Build = gym.Build }, 78, h.Title(), wait > 0 ? $"In {wait} day{(wait == 1 ? "" : "s")}" : Set.Hat == h ? "Wearing it" : " ", Set.Hat == h, wait > 0, () => Set.Hat = h);
            })));
    }

    /// <summary>Pip's own name. Empty means Pip.</summary>
    public Control Name(double width = 120)
    {
        var name = new TextBox
        {
            Text = Set.Name, PlaceholderText = "Pip", MaxLength = 14, Width = width, HorizontalAlignment = HorizontalAlignment.Left, Height = 30, MinHeight = 30, Padding = new(8, 4), FontSize = 14, FontWeight = FontWeight.SemiBold, TextAlignment = TextAlignment.Center,
            CornerRadius = new(10), Foreground = Look.Ink, VerticalContentAlignment = VerticalAlignment.Center,
        };
        AutomationProperties.SetName(name, "Name");
        ToolTip.SetTip(name, "Give me a name");
        name.TextChanged += (_, _) => Set.Name = name.Text ?? "";
        return name;
    }
    public Control Coats(double size = 30) => Look.Across(4, [.. Enum.GetValues<Coat>().Select(c => Look.Press(new Drawing(size, size, (g, r) =>
        {
            g.DrawRectangle(Brushes.Transparent, null, r);
            g.DrawEllipse(Look.Paint(c.Body()), null, r.Center, size * 0.4, size * 0.4);
            if (Set.Coat == c) g.DrawEllipse(null, new Pen(Look.Hot, 2.5), r.Center, size / 2 - 1.25, size / 2 - 1.25);
        }), c.ToString(), () => Set.Coat = c))]);

    /// <summary>Blob, cat or robot. The name, color and hat stay the same.</summary>
    public Control Friends() => Columns(3, Enum.GetValues<Friend>().Select(f => Choice(new Blob { Friend = f, Coat = Set.Coat }, 66, f.ToString(), null, Set.Friend == f, false, () => Set.Friend = f)));

    /// <summary>Something to wear or to be.</summary>
    static Control Choice(Blob look, double height, string title, string? text, bool on, bool locked, Action act)
    {
        var picture = new Drawing(double.NaN, height, (g, r) => look.Draw(g, r)) { Opacity = locked ? 0.35 : 1 };
        var a = Look.Text(title, 12, FontWeight.SemiBold); a.HorizontalAlignment = HorizontalAlignment.Center;
        var b = text is null ? null : Look.Text(text, 11, color: Look.Soft); if (b is not null) b.HorizontalAlignment = HorizontalAlignment.Center;
        var box = Look.Box(Look.Down(1, picture, a, b), Look.Tile, new(0, 4));
        box.BorderThickness = new(2.5); box.BorderBrush = on ? Look.Hot : Brushes.Transparent;
        var press = Look.Press(box, text is null or " " ? title : $"{title}, {text}", act);
        press.IsEnabled = !locked;
        return press;
    }

    static Grid Columns(int n, IEnumerable<Control> parts, double gap = 8)
    {
        var g = new Grid { ColumnSpacing = gap, RowSpacing = gap };
        for (var i = 0; i < n; i++) g.ColumnDefinitions.Add(new(1, GridUnitType.Star));
        foreach (var (i, c) in parts.Index())
        {
            if (i % n == 0) g.RowDefinitions.Add(new(GridLength.Auto));
            c.SetValue(Grid.ColumnProperty, i % n); c.SetValue(Grid.RowProperty, i / n);
            g.Children.Add(c);
        }
        return g;
    }

    // MARK: Stickers

    Sticker? sticker;
    /// <summary>Came since the last visit. They are pressed on while you watch.</summary>
    HashSet<Sticker> fresh = [];
    System.Diagnostics.Stopwatch? landing;

    /// <summary>The album is open: what is new gets pressed on, and then it is not new any more.</summary>
    public void Visit()
    {
        if (store.Album.Stickers.New is not { Count: > 0 } now || store.Album.Still) return;
        fresh = [.. now]; sticker = null;
        landing = store.Moves ? System.Diagnostics.Stopwatch.StartNew() : null;
        store.Album.Opened();
    }

    /// <summary>The picked sticker, or the last one that came. It stays on top while the rest scrolls.</summary>
    public Control Album()
    {
        var all = store.Album.Stickers;
        var now = sticker ?? all.Latest ?? Sticker.Boop;
        var date = all.Date(now);
        var words = Look.Down(2, Look.Text(now.Title(), 17, FontWeight.Bold), Look.Text(date is null ? now.Hint() : now.Memory(), 13, wrap: true), Look.Text(date is { } d ? Time.Date(d) : "Still missing", 12, color: Look.Soft));
        words.VerticalAlignment = VerticalAlignment.Center;
        var box = Look.Box(Look.Row(12, new Drawing(84, 84, (g, r) => StickerArt.Draw(g, r, now, date is not null, Set.Friend, Set.Coat)), words), Look.Lilac, new(12, 0));
        box.Height = 104; box.Margin = new(12, 12, 12, 6);
        return box;
    }

    Control Stickers()
    {
        var all = store.Album.Stickers;
        var now = sticker ?? all.Latest ?? Sticker.Boop;
        Control Place(Sticker s)
        {
            var got = all.Date(s) is not null;
            var title = Look.Text(s.Title(), 11, FontWeight.Medium, got ? Look.Ink : Look.Soft);
            title.HorizontalAlignment = HorizontalAlignment.Center;
            var picture = new Drawing(double.NaN, 64, (g, r) => StickerArt.Draw(g, r, s, got, Set.Friend, Set.Coat));
            var b = Look.Press(new Border { Child = Look.Down(0, picture, title), Padding = new(0, 5), CornerRadius = new(14), Background = s == now ? Look.Tile : Brushes.Transparent }, got ? s.Title() : $"{s.Title()}, still missing", () => { sticker = s; Picked(); });
            if (landing is not null && fresh.Contains(s)) Land(picture, b);
            return b;
        }
        var page = Look.Down(6);
        foreach (var (i, name) in Core.Stickers.Groups.Index())
        {
            var head = Look.Text(name, 13, FontWeight.SemiBold);
            if (i > 0) head.Margin = new(0, 6, 0, 0);
            page.Children.AddRange([head, Columns(4, Core.Stickers.All.Skip(i * 8).Take(8).Select(Place), 4)]);
        }
        page.Children.Add(Look.Text($"{all.Count} of {Core.Stickers.All.Length} so far. They come from our time together, never from tokens.", 12, color: Look.Soft, wrap: true));
        return page;
    }
    /// <summary>Someone picked another sticker, so the page looks different.</summary>
    public Action Picked { get; init; } = () => { };

    /// <summary>Comes down from above and settles.</summary>
    void Land(Control picture, Control place)
    {
        var watch = landing!;
        place.ZIndex = 1;
        bool Step()
        {
            var k = (watch.Elapsed.TotalSeconds - 0.25) / 0.45;
            // Past its place once, and back.
            var far = k <= 0 ? 1 : k >= 1 ? 0 : Math.Exp(-5 * k) * Math.Cos(k * 1.5 * Math.PI);
            picture.Opacity = Math.Clamp(k * 4, 0, 1);
            picture.RenderTransform = k >= 1 ? null : new TransformGroup { Children = { new ScaleTransform(1 + 0.7 * far, 1 + 0.7 * far), new RotateTransform(25 * far) } };
            return k < 1;
        }
        if (Step()) Avalonia.Threading.DispatcherTimer.Run(Step, TimeSpan.FromMilliseconds(16));
    }

    // MARK: Settings

    /// <summary>Type a city, pick it from the list, or forget it again.</summary>
    public Control Cities()
    {
        var sky = store.Sky;
        Control right;
        if (sky.City is not null) right = Look.Pill("Forget", sky.Forget);
        else
        {
            var box = new TextBox { Text = typed, PlaceholderText = "City", Width = 110, Height = 28, MinHeight = 28, Padding = new(10, 3), FontSize = 13, CornerRadius = new(10), Foreground = Look.Ink, VerticalContentAlignment = VerticalAlignment.Center };
            AutomationProperties.SetName(box, "City");
            box.TextChanged += (_, _) => typed = box.Text ?? "";
            box.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { e.Handled = true; _ = sky.Search(typed = box.Text ?? ""); } };
            right = box;
        }
        var where = sky.City is { } c ? $"In {c.Name}{(c.Region.Length == 0 ? "" : $", {c.Region}")}" : "Looked up at open-meteo.com";
        var all = Look.Down(6, Look.Row(8, null, Look.Down(1, Look.Text("Weather and air", 13, FontWeight.SemiBold), Look.Text(where, 12, color: Look.Soft)), right),
            sky.Message is { } m ? Look.Text(m, 12, color: Look.Soft, wrap: true) : null);
        foreach (var x in sky.Results)
            all.Children.Add(Look.Press(Look.Box(Look.Row(4, Look.Text(x.Name, 12, FontWeight.SemiBold), Look.Text(x.Region, 12, color: Look.Soft)), Look.Tile, new(10, 5)), $"{x.Name}, {x.Region}", () => { typed = ""; _ = sky.Pick(x); }));
        return all;
    }

    /// <summary>Quits Blobkin. Set by the app.</summary>
    public static Action Quit { get; set; } = () => { };
    const string Site = "https://hailq.github.io/blobkin/";

    Control Choices()
    {
        var online = store.Sky.City is null ? Look.Text("Blobkin never goes online.", 12, color: Look.Soft, wrap: true)
            : (Control)Look.Press(Look.Text("Only weather and air are online, by Open-Meteo.", 12, color: Look.Soft, wrap: true), "Open-Meteo", () => Here.Browse("https://open-meteo.com"), "Opens open-meteo.com in your browser");
        var end = Look.Row(8, null, online, Look.Pill("Quit Blobkin", () => Quit()));
        end.Margin = new(0, 6, 0, 0);
        return Look.Down(12,
            Look.Switch("Refill times", "When each limit fills up again", Set.Details, on => Set.Details = on),
            Look.Switch("Notifications", "A tap on the shoulder when a session needs you", Set.Notify, on => { Set.AskedNotify = true; Set.Notify = on; }),
            Look.Switch("Desktop pet", "Drag me around, or click for a boop", Set.Pet, on => { Set.AskedPet = true; Set.Pet = on; }),
            store.HelperOn is { } on ? Look.Switch("Claude helper", store.HelperText, on, store.SetHelper) : null,
            Cities(),
            Look.Switch("Quiet mode", "No movement and no sounds", Set.Quiet, on => Set.Quiet = on),
            Here.CanOpenAtLogin || Floating.Stage is not null ? Look.Switch("Open at login", "Blobkin is there when Windows starts", Here.OpensAtLogin, on => Here.OpensAtLogin = on) : null,
            Look.Row(10, null, Look.Down(1, Look.Text("New versions", 13, FontWeight.SemiBold), Look.Text("Opens the website in your browser", 12, color: Look.Soft, wrap: true)), Look.Pill("Open", () => Here.Browse(Site))),
            end);
    }
}
