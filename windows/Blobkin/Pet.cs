using System.Diagnostics;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Blobkin.Core;

namespace Blobkin;

/// <summary>A window without a frame that floats above the others.</summary>
class Floating : Window
{
    protected override Type StyleKeyOverride => typeof(Window);
    /// <param name="shy">Never takes the keyboard.</param>
    public Floating(bool shy)
    {
        Title = "Blobkin";
        WindowDecorations = WindowDecorations.None;
        TransparencyLevelHint = [WindowTransparencyLevel.Transparent];
        Background = Brushes.Transparent;
        CanResize = ShowInTaskbar = false;
        Topmost = true;
        SizeToContent = SizeToContent.WidthAndHeight; // each content knows its size
        ShowActivated = !shy && Stage is null;
        WindowStartupLocation = WindowStartupLocation.Manual;
        if (shy) Here.Float(this);
    }

    /// <summary>Tests play on a screen that nobody sees.</summary>
    public static PixelRect? Stage;

    /// <summary>Everything about places is in the pixels of the screen. This many make one unit of a drawing.</summary>
    public double Dots => DesktopScaling;
    static Area Area(PixelRect r) => new(r.X, r.Y, r.Width, r.Height);
    /// <summary>The free parts of all screens.</summary>
    public IEnumerable<Area> Free => Stage is { } s ? [Area(s)] : Screens.All.Select(x => Area(x.WorkingArea));
    public (Area All, Area Free) ScreenAt(PixelPoint p)
    {
        if (Stage is { } s) return (Area(s), Area(s));
        var at = Screens.ScreenFromPoint(p) ?? Screens.Primary ?? Screens.All.FirstOrDefault();
        return at is null ? default : (Area(at.Bounds), Area(at.WorkingArea));
    }
    /// <summary>The screens around the one at a place.</summary>
    public Area[] Others(PixelPoint p) => Stage is not null ? [] : Screens.ScreenFromPoint(p) is var at ? [.. Screens.All.Where(s => s != at).Select(s => Area(s.Bounds))] : [];
    public (Area All, Area Free) MainScreen => ScreenAt(Stage?.Position ?? Screens.Primary?.Bounds.Position ?? default);
    /// <summary>Where it is, once it is shown.</summary>
    public Area Place => new(Position.X, Position.Y, ClientSize.Width * Dots, ClientSize.Height * Dots);
    public void MoveTo((double X, double Y) p) => Position = new((int)Math.Round(p.X), (int)Math.Round(p.Y));
}

/// <summary>Pip on the desktop: drag to move, click to boop, shake the pointer on it to send it away, right-click for the menu. It never takes the keyboard.</summary>
sealed class Pet
{
    /// <summary>Wide enough for the arms when Pip swings.</summary>
    public const int Width = 190, Height = 171, Headroom = 28;
    static readonly Stopwatch stopwatch = Stopwatch.StartNew();
    static double Seconds => stopwatch.Elapsed.TotalSeconds;

    // Tests decide these themselves.
    public static Func<double> Idle { get; set; } = () => Here.Idle;
    public static Func<bool> Locked { get; set; } = () => Here.Locked;
    public static Func<Area?> WindowInUse { get; set; } = () => Here.WindowInUse;

    readonly Store store;
    readonly Action<Area, Page> open;
    readonly DispatcherTimer clock = new(DispatcherPriority.Render) { Interval = TimeSpan.FromMilliseconds(16) }, aim = new(), hush = new();

    /// <summary>Where the window is, so Pip can hop out of it when it is let out.</summary>
    public Func<Area?> Doorway { get; init; } = () => null;
    public Floating? Body { get; private set; }
    public Floating? Bubble { get; private set; }
    public Floating? Menu { get; private set; }
    public Treat? Treat { get; private set; }
    public PipView? View { get; private set; }
    public Say? Said { get; private set; }
    Outline? outline;
    Blob? drawn;
    bool through, wasHungry;

    /// <summary>What Pip says for a moment, and the question that was already known then. A new question interrupts.</summary>
    (Say Say, string? Known)? talk;
    /// <summary>Which fact comes next while someone keeps clicking.</summary>
    int turn, boops;
    bool chatting;
    readonly Tidings tidings = new();
    readonly Absence absence = new();
    double? looked;

    // What it does for a moment
    readonly Spin spin = new();
    readonly Tummy tummy = new();
    bool dizzy, flexing;
    int flexes;
    string? machine;
    Mouth? mouth;

    // In the hand, on the way, behind the edge
    PixelPoint? pressed;
    Point grab;
    int clicks;
    Swing swing = new();
    double lastX, twist;
    bool carried, travelling, plop;
    Action? step;
    readonly Shake shake = new();
    PixelPoint? pointer;
    double shooed = double.NegativeInfinity;
    /// <summary>Pip looks out from behind the edge, unless something needs you.</summary>
    public bool Peeks { get; private set; }
    /// <summary>Which way Pip leans in the picture: behind the edge, or held against it.</summary>
    Edge? tilt;

    Edge? Side { get => store.Settings.Edge; set => store.Settings.Edge = value; }
    static double Lean(Edge? e) => e switch { Edge.Left => 60, Edge.Right => -60, _ => 0 };
    bool OnTheMove => travelling || carried || plop;
    Session? Question => store.Desk.Question(store.Now);
    bool WantsPeek => Side is not null && Question is null && store.Desk.Focus.Finished is null;
    bool Quiet => store.Settings.Quiet;
    static bool Someone => Idle() < Absence.Back;

    public Pet(Store store, Action<Area, Page> open)
    {
        this.store = store; this.open = open;
        clock.Tick += (_, _) => step?.Invoke();
        aim.Tick += (_, _) => Aim();
        hush.Tick += (_, _) => Hush();
        store.Focused += () =>
        {
            if (Body is null) return;
            chatting = false;
            Tell(new($"{store.Settings.Timer?.Minutes} minutes of focus. I’ll only speak up for questions.", "Glasses on!"), 5);
        };
    }

    public void Update()
    {
        if (!store.Settings.Pet) { Leave(); return; }
        if (Body is null) Come();
        WelcomeBack();
        Announce();
        if (WantsPeek != Peeks) Settle(); else Paint();
        var hungry = store.Mood == Mood.Hungry;
        if (hungry && !wasHungry && !Quiet && Side is null) Tell(new($"Psst. {store.Desk.HungryWords(store.Now)}"), 20);
        if (!hungry && wasHungry && talk?.Say.Text.StartsWith("Psst.") == true) talk = null; // not true any more
        wasHungry = hungry;
        Greet();
        Grow();
        Shrink();
        Stick();
        Speak();
    }

    void Come()
    {
        var b = new Floating(true);
        View = new PipView { Headroom = Headroom, Width = Width, Height = Height };
        AutomationProperties.SetName(View, "Pip on the desktop");
        b.Content = View;
        View.PointerPressed += Pressed;
        View.PointerMoved += Moved;
        View.PointerReleased += Released;
        View.PointerCaptureLost += (_, _) => { if (carried) Drop(); pressed = null; };
        b.Screens.Changed += (_, _) => ScreensChanged();
        Body = b;
        (double X, double Y) Home() => store.Settings.PetAt is { } p ? (p.X, p.Y) : (b.MainScreen.Free.Right - (Width + 40) * b.Dots, b.MainScreen.Free.Bottom - (Height + 20) * b.Dots);
        b.MoveTo(Home());
        b.Show();
        // Only now the window knows the scaling of its screen, and Windows may have put it somewhere else.
        b.MoveTo(Home());
        var (x, y) = Home();
        b.MoveTo(Spots.Nearest(new(x, y, Width * b.Dots, Height * b.Dots), b.Free));
        through = false;
        if (Here.CanPassThrough) { aim.Interval = TimeSpan.FromMilliseconds(30); aim.Start(); }
        if (WantsPeek && Side is { } e) { Peeks = true; tilt = e; b.MoveTo(Hideout(e)); }
        else if (Doorway() is { } door) ComeOut(door);
        // The first layout can still push the window away.
        var place = At;
        Dispatcher.UIThread.Post(() => { if (Body == b && !travelling && !carried) b.MoveTo(place); }, DispatcherPriority.Background);
    }

    /// <summary>Let out for the first time: hops from the window to its place and tells how to get rid of it again.</summary>
    void ComeOut(Area door)
    {
        var b = Body!;
        var home = At;
        // From the side of the window that is nearer to its place.
        var start = Spots.Nearest(new(home.X > door.Middle ? door.Right - 20 * b.Dots : door.X - (Width - 20) * b.Dots, door.Bottom - (Height + 60) * b.Dots, Width * b.Dots, Height * b.Dots), [Where().Free]);
        var knows = store.Settings.Drags >= Settings.KnowsShaking;
        if (store.Moves) b.MoveTo(start);
        Go(home, () => Tell(knows ? new("Here I am!") : new("Now shake the pointer over me.", "Here I am!"), knows ? 3 : 12));
    }

    /// <summary>Light and dark have changed.</summary>
    public void Repaint() { Said = null; Speak(); }

    void Leave()
    {
        if (Body is null) return;
        Halt(); aim.Stop(); hush.Stop();
        CloseMenu();
        Treat?.Close(); Bubble?.Close(); Body.Close();
        Treat = null; Bubble = Body = null; View = null; Said = null; talk = null; drawn = null; outline = null; pressed = null; pointer = null; tilt = null; mouth = null; machine = null;
        carried = chatting = wasHungry = dizzy = flexing = Peeks = false;
        twist = 0;
    }

    void ScreensChanged()
    {
        if (Body is null || carried) return;
        Halt();
        var s = Where();
        // The edge may be gone, or be between two screens now.
        if (Side is { } e && Shoo.Side(Body.Place, s.All, s.Free, s.Others) != e) { Side = null; Peeks = false; tilt = null; }
        if (Peeks && Side is { } still) Body.MoveTo(Hideout(still)); else Body.MoveTo(Spots.Nearest(Body.Place, Body.Free));
        Update();
    }

    void Paint()
    {
        if (View is null) return;
        var s = store.Settings;
        // Muscles come out at rest, and at the machines only for a proper boop.
        bool moment = flexing && !dizzy && mouth is null && tilt is null, busy = travelling || carried;
        var look = new Blob
        {
            Friend = s.Friend, Coat = s.Coat, Mood = dizzy || mouth is not null || tilt is not null || moment ? Mood.Happy : store.Mood, Hat = tilt is null ? store.Hat : Hat.None,
            Wears = tilt is null ? Clothes.For(store.Sky.Now) : null, Dizzy = dizzy, Mouth = mouth, Lean = Lean(tilt), Aloft = busy, Build = tilt is null ? store.Gym.Build : Build.Soft,
            Workout = busy ? null : store.Desk.Workout(store.Now), Flex = moment || store.Desk.Victory(store.Now), Pastime = store.Desk.Pastime(store.Now),
        };
        var now = busy ? null : look.Training?.ToString() ?? look.Resting?.ToString();
        View.Show(look, store.Moves && !OnTheMove && !moment);
        if (now != machine) { machine = now; if (store.Moves && !OnTheMove && !moment) View.Play(Move.Swap); }
        // On the way nobody can click it, and in the hand nobody has to.
        if (look != drawn && (!busy || outline is null)) { drawn = look; outline = new Outline(look, Headroom, Width, Height); }
        Aim();
    }

    /// <summary>Only Pip itself takes clicks. Everything around it, like the room for hats, belongs to the window behind.</summary>
    /// <param name="given">For tests. There only the pretended pointer counts. Together with the real one it would look like shaking.</param>
    public void Aim(PixelPoint? given = null, double? time = null)
    {
        if (Body is null || pressed is not null || travelling || (given ?? (Floating.Stage is null ? Here.Pointer : pointer)) is not { } p) return;
        Point In(double x, double y) => new((x - Body.Position.X) / Body.Dots, (y - Body.Position.Y) / Body.Dots);
        bool On(double x, double y) => outline?.Touches(In(x, y)) ?? true;
        var at = In(p.X, p.Y);
        var near = at.X > -200 && at.Y > -200 && at.X < Width + 200 && at.Y < Height + 200;
        aim.Interval = TimeSpan.FromMilliseconds(near ? 30 : 200);
        var last = pointer;
        pointer = p;
        if (last is { } l && l != p)
        {
            // Back after a while: Pip has something to tell.
            if (absence.Since is not null) Dispatcher.UIThread.Post(Update);
            // A fast pointer jumps, so look at the way in between, too.
            if (!Peeks && shake.Move(p.X / Body.Dots, near && Enumerable.Range(0, 9).Any(i => On(l.X + (p.X - l.X) * i / 8.0, l.Y + (p.Y - l.Y) * i / 8.0)), time ?? store.Clock())) { ShooAway(time ?? store.Clock()); return; }
        }
        var past = !On(p.X, p.Y);
        if (past != through) { through = past; Here.PassThrough(Body, past); }
    }

    // MARK: News, when nothing else is going on and someone is there

    /// <summary>Nothing to say, nothing to do, and someone to hear it.</summary>
    bool Free => Question is null && talk is null && Words() is null && !Peeks && !travelling && !carried && Treat is null && store.Settings.Timer is null && !Quiet && Someone && store.Desk.Snapshot is not null;

    /// <summary>Back after a while: everything in one sentence, not one bubble after another.</summary>
    void WelcomeBack()
    {
        var now = store.Clock();
        // Blobkin looks around several times a minute. When it did not, the computer was asleep.
        if (store.Ticks && looked is { } l && now - l > 2 * Time.Minute) absence.Leave(l);
        looked = now;
        if (Locked()) { absence.Leave(now); return; }
        if (absence.Look(Idle(), now) is not { } left || Quiet || store.Settings.Timer is not null || store.Desk.Focus.Finished is not null) return;
        var done = store.Visible.Where(s => s.State == State.Finished && s.Since > left).ToList();
        if (Absence.Words(done.Count, store.Waiting) is not { } words) return;
        store.Desk.Told(done);
        if (Side is not null) tidings.Know(done.Select(Desk.Key));
        Tell(new(words, "Welcome back!", "Open Blobkin"), 12);
    }

    /// <summary>While Pip hides, news shows up in a bubble next to it for a moment. Pip stays where it is.</summary>
    void Announce()
    {
        if (store.Desk.Snapshot is null) return;
        var done = store.Visible.Where(s => s.State == State.Finished).ToList();
        var keys = done.Select(Desk.Key).ToList();
        var low = store.Desk.LowWords(store.Now);
        var calm = store.Settings.Timer is null && store.Desk.Focus.Finished is null && Question is null;
        if (Side is null || Quiet)
        {
            // Out here everything is said the usual way, and in quiet mode nothing is.
            if (calm || Quiet) tidings.Know(keys, low);
            return;
        }
        // Nobody is there to hear it: later, then.
        if (talk is not null || !Peeks || travelling || carried || !calm || !Someone || tidings.Next(keys, low) is not { } next) return;
        if (next.Finished is { } k) Tell(Desk.Finished(done.First(s => Desk.Key(s) == k), store.CanShow), 8);
        else Tell(new($"Psst. {next.Low}"), 8);
    }

    /// <summary>Once on a special day.</summary>
    void Greet()
    {
        if (store.Special is not { } day || Question is not null || talk is not null || Peeks || store.Settings.Timer is not null || Quiet || !Someone || store.Desk.Snapshot is null) return;
        var mark = $"{day.Kind} {DateTimeOffset.FromUnixTimeMilliseconds((long)(store.Pretended ?? store.Clock())).LocalDateTime.Year}";
        if (store.Settings.Greeted == mark) return;
        store.Settings.Greeted = mark;
        Tell(new(day.Text, day.Title), 8);
    }

    /// <summary>A new build: Pip shows it once.</summary>
    void Grow()
    {
        if (store.Gym.Muscle.News is not { } b || !Free) return;
        store.Gym.Shown();
        if (store.Gym.Build != b) return; // someone wants Pip to stay as it is
        Flex(6);
        Tell(new(b == Build.Mighty ? "I’m mighty now. Thank you, coach!" : $"All that training. I’m {b.ToString().ToLowerInvariant()} now!", "Look at me!"), 7);
    }

    /// <summary>What days off do to the muscles, in time to change it and when it happened. Only when a build is at stake, so it is rare.</summary>
    void Shrink()
    {
        var m = store.Gym.Muscle;
        if (store.Welcomes || m.Workouts == 0 && m.Loss is null || !Free) return;
        if (m.Loss is { } b)
        {
            store.Gym.Shown();
            if (store.Gym.Build == b) Tell(new($"All that rest! I’m {b.ToString().ToLowerInvariant()} again. One long session, and I’m back at it.", "I’ve been lazy"), 8);
            return;
        }
        var today = Time.StartOfDay(store.Now);
        if (Store.Hour < 16 || m.Risk(store.Now) is not { } less || store.Gym.Build != m.Build || store.Settings.Hinted == today) return;
        store.Settings.Hinted = today;
        Tell(new($"That’s fine! I’ll just be {less.ToString().ToLowerInvariant()} again tomorrow.", "No workout today?"), 8);
    }

    /// <summary>New stickers. Behind the edge it waits.</summary>
    void Stick()
    {
        if (store.Album.News is not var (title, text) || store.Welcomes || !Free) return;
        store.Album.Told();
        Tell(new(text, title, "Open the album"), 10);
    }

    void Flex(double seconds)
    {
        flexing = true;
        var mine = ++flexes;
        Paint();
        DispatcherTimer.RunOnce(() => { if (mine == flexes) { flexing = false; Paint(); } }, TimeSpan.FromSeconds(seconds));
    }

    // MARK: Talking

    Say? Words() => talk is { } t && (Question is not { } q || Desk.Key(q) == t.Known) ? t.Say : store.Desk.Words(store.Now, store.CanShow, Peeks);

    void Speak()
    {
        if (Body is null) return;
        var say = carried || travelling || Menu is not null ? null : Words();
        if (say is null) { Bubble?.Close(); Bubble = null; Said = null; return; }
        if (say != Said || Bubble is null)
        {
            var b = Bubble ?? new Floating(true);
            b.Content = Words(say);
            Said = say;
            if (Bubble is null)
            {
                Bubble = b;
                b.SizeChanged += (_, _) => Below();
                // Out of sight until its size is known.
                b.Opacity = 0;
                b.Show();
            }
        }
        Below();
    }

    Control Words(Say s)
    {
        void Act(string button)
        {
            Hush();
            if (s.Session is not { } x) { if (button == "Got it") store.PutFocusAway(); else OpenWindow(button == "Open the album" ? Page.Stickers : Page.Home); }
            else if (button == "Show me") store.Show(x);
            else if (button == "Got it") store.Dismiss(x);
            else OpenWindow();
        }
        var title = s.Title is null ? null : Look.Across(5, s.Session is { } x ? Look.Badge(x.Provider, 17) : null, Look.Text(s.Title, 13, FontWeight.Bold));
        if (title is not null) { title.HorizontalAlignment = HorizontalAlignment.Center; ((TextBlock)title.Children[^1]).MaxWidth = 180; }
        var text = Look.Text(s.Text, 13, wrap: true, lines: 3);
        text.MaxWidth = 200; text.TextAlignment = TextAlignment.Center;
        var buttons = s.Button is null ? null : Look.Across(6, [.. new[] { s.Button, s.Also }.OfType<string>().Select(b => Look.Pill(b, () => Act(b), b == "Show me"))]);
        if (buttons is not null) { buttons.HorizontalAlignment = HorizontalAlignment.Center; buttons.Margin = new(0, 5, 0, 0); }
        return Paper(Look.Down(1, title, text, buttons), new(14, 10));
    }
    public static Border Paper(Control content, Thickness padding, double width = double.NaN) => new()
    {
        Width = width, Child = content, Padding = padding, Margin = new(4), Background = Look.Card, BorderBrush = Look.Line, BorderThickness = new(1), CornerRadius = new(18),
    };

    /// <summary>Puts the bubble over Pip's head.</summary>
    void Below()
    {
        if (Body is null || Bubble is not { } b || b.ClientSize.Width < 1) return;
        var middle = new PixelPoint((int)Body.Place.Middle, (int)(Body.Place.Y + Body.Place.Height / 2));
        var head = Math.Max(20, (outline?.Top ?? 40) - 14) * Body.Dots;
        b.MoveTo(Spots.Above(Body.Place, head, b.ClientSize.Width * Body.Dots, b.ClientSize.Height * Body.Dots, Body.ScreenAt(middle).Free, 4 * Body.Dots));
        b.Opacity = 1;
    }

    void Tell(Say s, double seconds)
    {
        talk = (s, Question is { } q ? Desk.Key(q) : null);
        hush.Interval = TimeSpan.FromSeconds(seconds);
        hush.Stop(); hush.Start();
        Speak();
    }
    void Hush()
    {
        hush.Stop(); talk = null; chatting = false;
        Speak();
        // There may be more news.
        if (Side is not null || store.Album.News is not null || store.Gym.Muscle.News is not null || store.Gym.Muscle.Loss is not null) Dispatcher.UIThread.Post(Update);
    }

    // MARK: Hands

    void Pressed(object? sender, PointerPressedEventArgs e)
    {
        CloseMenu();
        var at = e.GetPosition(View);
        if (outline?.Touches(at) != true || !e.GetCurrentPoint(View).Properties.IsLeftButtonPressed) return;
        pressed = View!.PointToScreen(at);
        grab = at;
        clicks = e.ClickCount;
    }

    void Moved(object? sender, PointerEventArgs e)
    {
        if (pressed is not { } start || Body is null) return;
        var now = View!.PointToScreen(e.GetPosition(View));
        if (!carried)
        {
            double dx = now.X - start.X, dy = now.Y - start.Y;
            if (Math.Sqrt(dx * dx + dy * dy) < 4 * Body.Dots) return;
            // Picked up, maybe in the middle of a hop.
            Halt();
            carried = true; Side = null; Peeks = false; swing = new(); lastX = Body.Position.X; twist = 0;
            if (tilt is null) Paint();
            Speak();
            if (store.Moves) Run(3600, (_, dt) => Dangle(dt));
        }
        Body.MoveTo((now.X - grab.X * Body.Dots, now.Y - grab.Y * Body.Dots));
        var s = Where();
        var against = Shoo.Pushed(Body.Position.X + heart.X * Body.Dots, s.All, s.Free, s.Others, Body.Dots);
        if (against == tilt) return;
        // Tips over softly: the new picture starts turned like the old one.
        twist += Lean(tilt) - Lean(against);
        tilt = against;
        Paint();
        if (store.Moves) Hang();
    }

    void Released(object? sender, PointerReleasedEventArgs e)
    {
        if (Body is null) return;
        var at = e.GetPosition(View);
        if (e.InitialPressMouseButton == MouseButton.Right) { if (outline?.Touches(at) == true) OpenMenu(View!.PointToScreen(at)); return; }
        if (pressed is null) return;
        pressed = null;
        if (carried) { Drop(); return; }
        // The first click of a double click has already made Pip react.
        if (clicks > 1) Twirl();
        if (clicks == 2) OpenWindow(); else if (clicks < 2) Boop(at);
    }

    /// <summary>Held at the head, so the feet stay behind. At the edge it turns around its middle.</summary>
    static readonly Point head = new(Width / 2 - 3, 71), heart = new(Width / 2 - 3, 115), feet = new(Width / 2.0, Height - 9);
    void Dangle(double dt)
    {
        if (Body is null) return;
        swing.Step((Body.Position.X - lastX) / Body.Dots, dt);
        lastX = Body.Position.X;
        twist *= Math.Exp(-14 * dt);
        Hang();
    }
    void Hang() => View?.Hold(new(Turn: twist + (tilt is null ? swing.Angle : 0), Wide: 0.98, Tall: 1.03), tilt is null && Math.Abs(twist) < 5 ? head : heart);

    void Drop()
    {
        if (Body is null) return;
        Halt();
        carried = false; pressed = null;
        if (tilt is { } e) { Duck(e); return; }
        var (from, to) = (At, Whole(Spots.Nearest(Body.Place, Body.Free)));
        if (store.Moves)
        {
            // Plop: to a place where it is completely visible, and once up and down.
            plop = true;
            Paint();
            var hung = twist + swing.Angle;
            Run(0.4, (t, _) =>
            {
                double k = Math.Min(1, t / 0.4), w = Math.Cos(k * 3 * Math.PI) * Math.Pow(1 - k, 2), s = Walk.Springy(k);
                Body?.MoveTo((from.X + (to.X - from.X) * s, from.Y + (to.Y - from.Y) * s));
                View?.Hold(new(Turn: hung * Math.Cos(k * 2 * Math.PI) * Math.Pow(1 - k, 2), Wide: 1 + 0.07 * w, Tall: 1 - 0.11 * w), head);
            }, () => { Body?.MoveTo(to); Paint(); Speak(); });
        }
        else { Body.MoveTo(to); Paint(); }
        Save(to);
        if (Treat is { } t && Near(t.Middle)) Eat(); // Pip can come to the cookie, too
        // Someone who keeps dragging Pip away may like to know the quick way.
        var n = store.Settings.Drags;
        if (n < 3) store.Settings.Drags = n + 1;
        if (n == 2 && Treat is null && Question is null) Tell(new("Just shake the pointer on me, and I’ll move.", "In your way?"), 7);
        Speak();
    }

    /// <summary>A click: Pip reacts to where it was touched and tells the most useful thing. More clicks tell the rest.</summary>
    void Boop(Point at)
    {
        if (travelling) return;
        if (Peeks) { ComeBack(); return; }
        if (Twirl()) return;
        store.Remember(Sticker.Boop);
        var s = store.Settings;
        var k = Math.Min(Width / Blob.Box.Width, (Height - Headroom) / Blob.Box.Height);
        var spot = Touch.At(Blob.Box.Bottom - (Height - at.Y) / k, store.Hat is not (Hat.None or Hat.Flower));
        var asleep = store.Mood == Mood.Nap;
        // Strong friends like to show it, every other time.
        var proud = !asleep && spot == Touch.Spot.Face && boops % 2 == 0 && store.Mood != Mood.Wave && store.Gym.Build > Build.Soft;
        if (proud) Flex(1.8);
        if (store.Moves) View!.Play(asleep ? Move.Stir : proud ? Move.Pump : Touch.Reaction(s.Friend, spot));
        var facts = store.Desk.Snapshot is { } x ? Smalltalk.Facts(x with { Sessions = store.Visible }, store.Now, t => Time.Refill(t, store.Now), store.Sky.Now, Here.Fahrenheit, store.Desk.Focus.Left(store.Clock())) : [];
        turn = chatting ? turn + 1 : 0;
        var word = asleep ? "Five more minutes…" : proud ? Training.Brag(boops / 2) : spot == Touch.Spot.Face && store.Desk.Pastime(store.Now) is { } p ? p.Words() : Touch.Word(s.Friend, spot, s.Name, boops, store.Special);
        boops++;
        if (turn % (facts.Count + 1) is var i && i < facts.Count)
        {
            var f = facts[i];
            var button = f.Offer switch { null => null, Offer.Open => "Open Blobkin", _ => f.Session is { } q && store.CanShow(q) ? "Show me" : "Got it" };
            Tell(new(f.Text, f.Title ?? word, button, Session: f.Session), 7);
        }
        else Tell(new(word), 2.4);
        chatting = true;
    }

    /// <summary>Counts every click, also the quick ones that do nothing else. True while Pip is dizzy.</summary>
    bool Twirl()
    {
        if (dizzy || mouth == Mouth.Munch) return true;
        if (!spin.Click(store.Clock()) || store.Mood == Mood.Nap) return false;
        dizzy = true;
        store.Remember(Sticker.Dizzy);
        Paint();
        Tell(new("Everything is spinning!", "Whoa…"), 4);
        DispatcherTimer.RunOnce(() => { dizzy = false; Paint(); }, TimeSpan.FromSeconds(4));
        return true;
    }

    // MARK: Out of the way

    (double X, double Y) At => (Body!.Position.X, Body.Position.Y);
    static (double X, double Y) Whole((double X, double Y) p) => (Math.Round(p.X), Math.Round(p.Y));
    void Save((double X, double Y) p) => store.Settings.PetAt = ((int)Math.Round(p.X), (int)Math.Round(p.Y));
    /// <summary>The screen Pip is on, its free part, and the other ones.</summary>
    (Area All, Area Free, Area[] Others) Where()
    {
        var middle = new PixelPoint((int)Body!.Place.Middle, (int)(Body.Place.Y + Body.Place.Height / 2));
        var (all, free) = Body.ScreenAt(middle);
        return (all, free, Body.Others(middle));
    }

    /// <summary>Shaken: to a better corner first, and behind the edge when that was not enough.</summary>
    void ShooAway(double now)
    {
        store.Settings.Drags = Settings.KnowsShaking; // knows the trick already
        store.Remember(Sticker.Shoo);
        if (now - shooed < 15_000 && Tuck()) return;
        shooed = now;
        MoveOver();
    }
    public void MoveOver()
    {
        if (Body is not { } b || travelling) return;
        var p = pointer ?? new((int)b.Place.Middle, (int)(b.Place.Y + b.Place.Height / 2));
        var to = Whole(Shoo.Corner(b.Place, Where().Free, WindowInUse(), (p.X, p.Y), b.Dots));
        Side = null; Peeks = false; tilt = null;
        Save(to);
        Go(to, () => Tell(new("Oops, sorry!"), 2));
    }
    /// <summary>Behind the nearer edge.</summary>
    public bool Tuck()
    {
        if (Body is null || travelling) return false;
        var s = Where();
        if (Shoo.Side(Body.Place, s.All, s.Free, s.Others) is not { } e) return false;
        Duck(e);
        return true;
    }
    void Duck(Edge e)
    {
        Side = e;
        PutAway();
        hush.Stop(); talk = null; chatting = false;
        Settle();
        store.Remember(Sticker.Peek);
    }
    void ComeBack() { Side = null; Settle(() => Tell(new("Here I am!"), 2)); }

    /// <summary>The eyes stay visible, the rest is behind the edge.</summary>
    (double X, double Y) Hideout(Edge e)
    {
        var s = Where();
        return Whole((e == Edge.Right ? s.All.Right - (heart.X + 14) * Body!.Dots : s.All.X - (heart.X - 14) * Body!.Dots, Math.Max(s.Free.Y, Math.Min(Body.Position.Y, s.Free.Bottom - Body.Place.Height))));
    }
    /// <summary>Goes behind the edge or steps out from it.</summary>
    void Settle(Action? done = null)
    {
        if (Body is not { } b || travelling || carried) return;
        var was = tilt;
        Peeks = WantsPeek;
        var side = Peeks ? Side!.Value : was ?? Edge.Right;
        var (free, hidden) = (Where().Free, Hideout(side));
        var beside = Whole((side == Edge.Left ? free.X + 8 * b.Dots : free.Right - b.Place.Width - 8 * b.Dots, hidden.Y));
        if (Peeks)
        {
            void Slip() => Slide(hidden, side, true, done);
            // Walks there first, unless it is at the edge already.
            if (was is null && store.Moves && Math.Sqrt(Math.Pow(At.X - beside.X, 2) + Math.Pow(At.Y - beside.Y, 2)) > 30 * b.Dots) Go(beside, Slip); else Slip();
        }
        else { Save(beside); Slide(beside, side, false, done); }
    }
    /// <summary>Tips over behind the edge, or up again.</summary>
    void Slide((double X, double Y) to, Edge side, bool leaning, Action? done)
    {
        if (Body is null) return;
        var (from, was) = (At, tilt);
        travelling = true;
        tilt = leaning ? side : null;
        Paint(); Speak();
        if (!store.Moves) { Arrive(to, done); return; }
        // The new picture starts turned like the old one.
        const double seconds = 0.5;
        var start = Lean(was) - Lean(tilt) + twist;
        Run(seconds, (t, _) =>
        {
            var k = Walk.Springy(t / seconds);
            Body?.MoveTo((from.X + (to.X - from.X) * k, from.Y + (to.Y - from.Y) * k));
            View?.Hold(new(Turn: start * (1 - k)), heart);
        }, () => Arrive(to, done));
    }
    /// <summary>Hops to a place on the screen.</summary>
    void Go((double X, double Y) to, Action? done = null)
    {
        if (Body is null) return;
        var (from, dots) = (At, Body.Dots);
        travelling = true;
        Paint(); Speak();
        if (!store.Moves) { Arrive(to, done); return; }
        var walk = new Walk((0, 0), ((to.X - from.X) / dots, (to.Y - from.Y) / dots));
        Run(walk.Seconds, (t, _) =>
        {
            var s = walk.At(t);
            Body?.MoveTo((from.X + s.X * dots, from.Y + s.Y * dots));
            View?.Hold(new(Turn: s.Turn, Wide: s.Wide, Tall: s.Tall), feet);
        }, () => Arrive(to, done));
    }
    void Arrive((double X, double Y) to, Action? done)
    {
        travelling = false; twist = 0; pointer = null;
        shake.Forget();
        if (Body is null) return;
        Body.MoveTo(to);
        // Its new shape, before anyone asks where it can be clicked.
        Paint();
        done?.Invoke();
        Update();
    }

    /// <summary>Calls <paramref name="each"/> for every picture, with the time since the start and since the last one, in seconds.</summary>
    void Run(double seconds, Action<double, double> each, Action? done = null)
    {
        var start = Seconds;
        var last = start;
        step = () =>
        {
            var now = Seconds;
            if (now - start >= seconds) { Halt(); done?.Invoke(); return; }
            each(now - start, Math.Min(0.05, now - last));
            last = now;
        };
        clock.Start();
        each(0, 0);
    }
    void Halt() { clock.Stop(); step = null; travelling = plop = false; View?.Hold(null); }

    // MARK: Cookies

    (double X, double Y) Lips => (Body!.Position.X + heart.X * Body.Dots, Body.Position.Y + 127 * Body.Dots);
    double FromLips((double X, double Y) p) => Math.Sqrt(Math.Pow(p.X - Lips.X, 2) + Math.Pow(p.Y - Lips.Y, 2)) / Body!.Dots;
    bool Near((double X, double Y) p) => FromLips(p) < 62;

    /// <summary>Puts a cookie next to Pip, on the side with more room, or takes it away again.</summary>
    public void Cookie()
    {
        if (Treat is not null) { PutAway(); return; }
        if (Body is null || mouth == Mouth.Munch) return;
        var (pip, free, dots) = (Body.Place, Where().Free, Body.Dots);
        var t = new Treat();
        t.Dragged += p => Open(FromLips(p) < 110 && !dizzy);
        t.Dropped += p => { if (Near(p) && !dizzy) Eat(); else Open(false); };
        t.Clicked += () => { if (dizzy) return; Open(true); t.Fly(Lips, Eat); };
        Treat = t;
        t.Put((pip.X - free.X > free.Right - pip.Right ? pip.X - 6 * dots : pip.Right + 6 * dots, pip.Bottom - 30 * dots));
        // Nobody wants an old cookie lying around.
        DispatcherTimer.RunOnce(() => { if (Treat == t) PutAway(); }, TimeSpan.FromSeconds(120));
    }
    void Open(bool wide)
    {
        if (mouth == Mouth.Munch || wide == (mouth == Mouth.Open)) return;
        mouth = wide ? Mouth.Open : null;
        Paint();
    }
    void PutAway() { Treat?.Close(); Treat = null; Open(false); }

    void Eat()
    {
        if (Treat is null || mouth == Mouth.Munch) return;
        PutAway();
        bool asleep = store.Mood == Mood.Nap, low = store.Mood == Mood.Hungry;
        if (tummy.Offer(store.Clock()) is not { } n)
        {
            if (store.Moves) View?.Play(Move.Shake);
            Tell(new("I’ll save it for later.", "I’m so full!"), 3.5);
            store.Remember(Sticker.Full);
            return;
        }
        mouth = Mouth.Munch;
        Paint();
        Tell(new("Nom nom nom…"), Blob.Meal + 0.2);
        store.Remember(Sticker.Cookie);
        DispatcherTimer.RunOnce(() =>
        {
            mouth = null;
            if (Body is null) return;
            Paint();
            // Honest when it matters: this cookie fills nobody's jar.
            Tell(new(asleep ? "Yum. Back to sleep… zzz" : low ? "Yum! It doesn’t refill the jar, though." : new[] { "Yum, thank you!", "Crunchy!", "You’re the best!" }[(n - 1) % 3]), 3);
        }, TimeSpan.FromSeconds(Blob.Meal));
    }

    // MARK: Menu

    void OpenMenu(PixelPoint at)
    {
        CloseMenu();
        // Unlike Pip it takes the keyboard, so a click anywhere else closes it.
        var m = new Floating(false);
        void Fill(params IEnumerable<(string Text, Action Act)> items) => m.Content = Paper(Look.Down(0, [.. items.Select(i =>
            Look.Press(new Border { Child = Look.Text(i.Text), Padding = new(12, 6), Background = Brushes.Transparent }, i.Text, i.Act))]), new(4, 6));
        (string, Action) Item(string text, Action act) => (text, () => { CloseMenu(); act(); });
        List<(string, Action)> all = [Item("Open Blobkin", () => OpenWindow())];
        all.Add(store.Settings.Timer is not null ? Item($"Stop Focusing ({store.FocusLeft})", store.StopFocus)
            : ("Focus…", () => Fill(FocusTimer.Choices.Select(n => Item($"{n} Minutes", () => store.StartFocus(n))))));
        if (Gym.Preview)
        {
            all.Add(("Try a Workout (Preview)…", () => Fill(Enum.GetValues<Workout>().Select(w => Item(w switch { Workout.Run => "Running", Workout.Lift => "Lifting", _ => "Cycling" }, () => store.Try(w))))));
            all.Add(("Try Free Time (Preview)…", () => Fill(Enum.GetValues<Pastime>().Select(p => Item(p switch { Pastime.Read => "Reading", Pastime.Water => "Watering a Plant", Pastime.Yoyo => "Playing Yo-Yo", Pastime.Dance => "Dancing", Pastime.Doze => "Dozing", _ => "After the Gym" }, () => store.Try(p))))));
        }
        if (!Peeks) all.AddRange([Item("Move Over", MoveOver), Item(Treat is null ? "Give a Cookie" : "Put the Cookie Away", Cookie)]);
        all.AddRange([Item(Quiet ? "Move Again" : "Quiet Mode", () => store.Settings.Quiet = !Quiet), Item("Hide from the Desktop", () => store.Settings.Pet = false)]);
        Fill(all);
        m.Deactivated += (_, _) => { if (Floating.Stage is null) CloseMenu(); };
        m.KeyDown += (_, e) => { if (e.Key == Key.Escape) CloseMenu(); };
        void Fit()
        {
            var free = Body!.ScreenAt(at).Free;
            double w = m.ClientSize.Width * m.Dots, h = m.ClientSize.Height * m.Dots;
            m.MoveTo(Spots.Nearest(new(at.X, at.Y - h, w, h), [free]));
        }
        m.SizeChanged += (_, _) => { if (Body is not null) Fit(); };
        Menu = m;
        m.Position = at;
        m.Show();
        Fit();
        Speak();
    }
    void CloseMenu()
    {
        if (Menu is not { } m) return;
        Menu = null;
        m.Close();
        // Not in the middle of closing everything.
        Dispatcher.UIThread.Post(Speak);
    }

    /// <summary>Next to Pip and its bubble, so neither is covered.</summary>
    void OpenWindow(Page page = Page.Home)
    {
        if (Body is null) return;
        Hush();
        var a = Body.Place;
        if (Bubble is { } b)
        {
            var c = new Area(b.Position.X, b.Position.Y, b.ClientSize.Width * Body.Dots, b.ClientSize.Height * Body.Dots);
            double x = Math.Min(a.X, c.X), y = Math.Min(a.Y, c.Y);
            a = new(x, y, Math.Max(a.Right, c.Right) - x, Math.Max(a.Bottom, c.Bottom) - y);
        }
        open(a, page);
    }
}

/// <summary>A cookie on the desktop. Drag it to Pip's mouth, or just click it.</summary>
sealed class Treat : Floating
{
    const double Size = 48;
    PixelPoint? pressed;
    (double X, double Y) grab;
    bool dragging;

    /// <summary>Where its middle is while someone drags it, and where it was let go.</summary>
    public event Action<(double X, double Y)>? Dragged, Dropped;
    public event Action? Clicked;

    public Treat() : base(true)
    {
        var picture = new Drawing(Size, Size, (g, r) =>
        {
            g.FillRectangle(Brushes.Transparent, r);
            g.DrawEllipse(Look.Paint(0x43203f, 0.18), null, new Rect(9, 39, 30, 5));
            Blobkin.Cookie.Draw(g, new Rect(7, 6, 34, 34), 1);
        }) { Cursor = new Cursor(StandardCursorType.Hand) };
        AutomationProperties.SetName(picture, "Cookie for Pip");
        ToolTip.SetTip(picture, "Drag me to Pip, or click");
        Content = picture;
        picture.PointerPressed += (_, e) =>
        {
            if (!e.GetCurrentPoint(picture).Properties.IsLeftButtonPressed) return;
            var p = picture.PointToScreen(e.GetPosition(picture));
            pressed = p; dragging = false;
            grab = (p.X - Middle.X, p.Y - Middle.Y);
        };
        picture.PointerMoved += (_, e) =>
        {
            if (pressed is not { } start) return;
            var p = picture.PointToScreen(e.GetPosition(picture));
            dragging |= Math.Sqrt(Math.Pow(p.X - start.X, 2) + Math.Pow(p.Y - start.Y, 2)) > 4 * Dots;
            if (!dragging) return;
            To((p.X - grab.X, p.Y - grab.Y));
            Dragged?.Invoke(Middle);
        };
        void Let(bool click)
        {
            if (pressed is null) return;
            pressed = null;
            if (dragging) Dropped?.Invoke(Middle); else if (click) Clicked?.Invoke();
        }
        picture.PointerReleased += (_, _) => Let(true);
        picture.PointerCaptureLost += (_, _) => Let(false);
    }

    public (double X, double Y) Middle => (Position.X + Size / 2 * Dots, Position.Y + Size / 2 * Dots);
    void To((double X, double Y) middle) => MoveTo((middle.X - Size / 2 * Dots, middle.Y - Size / 2 * Dots));
    public void Put((double X, double Y) middle) { To(middle); Show(); To(middle); }

    /// <summary>Rolls over to a place by itself.</summary>
    public void Fly((double X, double Y) to, Action done)
    {
        var (from, watch) = (Middle, Stopwatch.StartNew());
        DispatcherTimer.Run(() =>
        {
            var k = Math.Min(1, watch.Elapsed.TotalSeconds / 0.35);
            k = k * k * (3 - 2 * k);
            To((from.X + (to.X - from.X) * k, from.Y + (to.Y - from.Y) * k));
            if (k < 1) return true;
            done();
            return false;
        }, TimeSpan.FromMilliseconds(16));
    }
}
