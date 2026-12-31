using Avalonia.Threading;
using Blobkin.Core;

namespace Blobkin;

/// <summary>Watches the files, keeps the latest snapshot, and tells everyone when something changed. Lives on the window thread.</summary>
sealed class Store
{
    readonly Engine? engine;
    readonly Snapshot? demo;
    readonly Dictionary<string, FileSystemWatcher> watchers = [];
    readonly DispatcherTimer tick = new() { Interval = TimeSpan.FromSeconds(20) }, soon = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly DispatcherTimer minutes = new(), minute = new() { Interval = TimeSpan.FromMinutes(1) };
    double due;
    bool scanning, again;

    public Settings Settings { get; }
    public Places Places { get; } = new();
    public Desk Desk { get; }
    public double Now => demo?.At ?? Time.Now;
    public event Action? Changed;
    /// <summary>A question that deserves a tap on the shoulder, and the ones that were answered.</summary>
    public event Action<Session>? Asked;
    public event Action<string>? Answered;
    public event Action? Shown;
    /// <summary>The focus timer began, and it is over.</summary>
    public event Action? Focused;
    public event Action<FocusTimer>? FocusDone;

    /// <summary>The time on the wall. Made-up data stands still, but Pip does not.</summary>
    public Func<double> Clock { get; init; } = () => Time.Now;
    public Sky Sky { get; }
    public Gym Gym => Desk.Gym;
    public Album Album => Desk.Album;
    /// <summary>Tests can pretend it is another day.</summary>
    public double? Pretended { get; set; }
    /// <summary>Why Pip is dressed up today, if it is. Made-up data stays plain unless it asks for a day.</summary>
    public SpecialDay? Special => Settings.DressUp && (Pretended is not null || demo is null) ? SpecialDay.On(Pretended ?? Clock(), Settings.Born) : null;
    /// <summary>A special day's costume covers the chosen hat until the day is over.</summary>
    public Hat Hat => Special?.Hat ?? Settings.Hat;
    /// <summary>The first run is still going on.</summary>
    public bool Welcomes => !Settings.Welcomed && (demo is null || Greets);
    public bool Greets { get; init; }
    public static Func<int> HourNow { get; set; } = () => DateTime.Now.Hour;
    public static int Hour => HourNow();
    /// <summary>Looks around again and again. Made-up data stands still.</summary>
    public bool Ticks => engine is not null;
    public bool Night => Sky.Now is { } w ? !w.Day : Hour is < 6 or >= 19;

    /// <param name="load">Gets an address of the weather service. Tests bring their own answers.</param>
    public Store(Settings settings, Snapshot? demo = null, Func<string, Task<byte[]?>>? load = null)
    {
        Settings = settings;
        this.demo = demo;
        Desk = new Desk(settings, Now) { Snapshot = demo };
        Album.Still = demo is not null;
        Sky = new(settings, load ?? Web.Get, () => Clock());
        settings.Changed += Again;
        Sky.Changed += Again;
        // Not at once: Pip finishes its sentence first.
        Album.Changed += () => Dispatcher.UIThread.Post(() => Changed?.Invoke());
        minutes.Tick += (_, _) => CheckFocus();
        minute.Tick += (_, _) => _ = Sky.Tick();
        if (demo is null) engine = new Engine(Places);
        // Tried out on a Mac, these would be the settings of the Mac's Claude Code. Those are left alone unless other folders are given.
        static bool Given(string name) => Environment.GetEnvironmentVariable(name) is { Length: > 0 };
        if (demo is null && (OperatingSystem.IsWindows() || (Given("CLAUDE_CONFIG_DIR") && Given("BLOBKIN_HOME")))) helper = new Helper(Places);
        tick.Tick += (_, _) => Refresh();
        soon.Tick += (_, _) => { soon.Stop(); Refresh(); };
    }

    public void Start()
    {
        helper?.Update(HelperProgram);
        CheckHelper();
        CheckFocus();
        if (engine is null) return;
        tick.Start(); minute.Start();
        _ = Sky.Tick();
        Refresh();
    }

    // Shorthands for what the windows ask all the time.
    public List<Session> Visible => Desk.Visible(Now);
    public Mood Mood => Desk.Mood(Now);
    public int Waiting => Desk.Waiting(Now);
    public bool Moves => !Settings.Quiet && !Here.Calm;
    public Func<Session, bool> CanShow { get; init; } = Here.CanShow;
    public Action<Session> Bring { get; init; } = Here.Show;

    /// <summary>Pip's muscles, free time and album follow what there is to see, and then everyone else does.</summary>
    void Again()
    {
        Desk.Look(Now, Clock(), Hour, Sky.Now, Special);
        Changed?.Invoke();
    }
    /// <summary>Something quick happened that only the album wants to know.</summary>
    public void Remember(Sticker s) => Album.Add(s, Clock());

    // MARK: The focus timer

    public string FocusLeft => Desk.Focus.LeftWords(Clock());
    public void StartFocus(int length) { Desk.Focus.Start(length, Clock()); CheckFocus(); Focused?.Invoke(); }
    public void StopFocus() { Desk.Focus.Stop(); CheckFocus(); }
    public void PutFocusAway() { Desk.Focus.PutAway(); CheckFocus(); }
    /// <summary>Looks at the clock, then sleeps until the next minute.</summary>
    void CheckFocus()
    {
        minutes.Stop();
        var (done, again) = Desk.Focus.Check(Clock());
        // After a night of sleep a long wait can be wrong, so the slow tick looks, too.
        if (again is { } wait) { minutes.Interval = TimeSpan.FromMilliseconds(Math.Min(wait, Time.Minute) + 20); minutes.Start(); }
        Again();
        if (done && Desk.Focus.Finished is { } t) FocusDone?.Invoke(t);
    }

    // MARK: Trying things out, in previews

    public void Try(Workout w) { Desk.Free.Stop(); Gym.Try(w, Clock()); Trying(); }
    public void Try(Pastime p) { Gym.Stop(); Desk.Free.Try(p, Clock()); Trying(); }
    void Trying() { Again(); DispatcherTimer.RunOnce(Again, TimeSpan.FromMilliseconds(Time.Minute + 500)); }

    public void Dismiss(Session s) { Desk.Dismiss(s); Tell(); }
    public void Show(Session s)
    {
        if (s.State == State.Finished) Dismiss(s);
        if (CanShow(s)) Remember(Sticker.Door);
        Shown?.Invoke();
        Bring(s);
    }

    // MARK: The helper in Claude Code

    readonly Helper? helper;
    /// <summary>The helper that came with this Blobkin.</summary>
    public static string HelperProgram { get; set; } = Path.Combine(AppContext.BaseDirectory, Helper.File);
    /// <summary>Whether Blobkin's helper is part of Claude Code's settings. Null without Claude Code, and in the demo.</summary>
    public bool? HelperOn { get; private set; }
    public bool NoLimits { get; private set; }
    public string? HelperTrouble { get; private set; }
    bool heard;

    /// <summary>Without any notes Pip cannot hear questions, so it offers its helper.</summary>
    public bool OfferHelper => HelperOn == false && !Places.HasCockpit;
    public bool HasCodex => Directory.Exists(Path.GetDirectoryName(Places.Codex));
    public string HelperText => HelperTrouble ?? (HelperOn == true ? !heard ? "Ready. Claude’s next message wakes it up" : NoLimits ? "Hears questions. Your status line stays yours, so limits stay hidden" : "Hears questions and sees Claude’s limits"
        : Places.HasCockpit ? "Not needed while AI Cockpit’s helper is here" : "Lets me hear questions and see Claude’s limits");

    void CheckHelper()
    {
        HelperOn = helper?.Possible == true ? helper.IsOn : null;
        NoLimits = HelperOn == true && helper!.NoLimits;
        heard = HelperOn == true && helper!.Heard;
    }

    public void SetHelper(bool on)
    {
        if (helper is null) return;
        HelperTrouble = null;
        try { if (on) helper.Add(HelperProgram); else helper.Remove(); }
        catch (Helper.Problem p)
        {
            HelperTrouble = p.What switch
            {
                Helper.Trouble.Missing => "Part of Blobkin is missing. Please download it again",
                Helper.Trouble.Changed => "Claude’s settings just changed. Please try again",
                _ => "I can’t read or save Claude’s settings, so I left them alone",
            };
        }
        CheckHelper();
        if (HelperOn == true) Settings.AskedHelper = true;
        Again();
        Refresh();
    }

    /// <summary>Tests change what there is to see.</summary>
    public void Pretend(Snapshot s) { Desk.Snapshot = s; Tell(); }

    async void Refresh()
    {
        if (engine is null) return;
        if (scanning) { again = true; return; }
        scanning = true;
        Watch();
        try { Desk.Snapshot = await Task.Run(() => engine.Collect()); }
        finally { scanning = false; }
        CheckHelper(); // Claude Code's settings can also change outside Blobkin
        // Claude and Codex can keep a log open for a long time, and Windows then reports its changes late. So look more often while they work.
        tick.Interval = TimeSpan.FromSeconds(Visible.Exists(s => s.State is State.Working or State.Needs) ? 5 : 20);
        CheckFocus();
        Tell();
        // Back to work on time, not only with the next slow tick.
        if (Mood == Mood.Cheer && Visible.Where(s => s.State == State.Finished).Max(s => (double?)s.Since) is { } last && Moods.QuickCheer - (Now - last) is > 0 and var rest) Soon(rest / 1000 + 0.2);
        if (again) { again = false; Soon(1); }
    }
    /// <summary>The earliest wish counts.</summary>
    void Soon(double seconds)
    {
        var at = Time.Now + seconds * 1000;
        if (soon.IsEnabled && due <= at) return;
        due = at;
        soon.Stop(); soon.Interval = TimeSpan.FromSeconds(seconds); soon.Start();
    }

    void Tell()
    {
        var (fresh, answered, wait) = Desk.Announce(Now);
        foreach (var k in answered) Answered?.Invoke(k);
        foreach (var q in fresh) Asked?.Invoke(q);
        if (wait is { } w) Soon(w / 1000);
        Again();
    }

    /// <summary>The folders may appear only later, when someone uses Claude Code or Codex for the first time.</summary>
    void Watch()
    {
        foreach (var folder in Places.Watched)
        {
            if (watchers.ContainsKey(folder) || !Directory.Exists(folder)) continue;
            try
            {
                var w = new FileSystemWatcher(folder) { IncludeSubdirectories = true, NotifyFilter = NotifyFilters.FileName | NotifyFilters.DirectoryName | NotifyFilters.Size | NotifyFilters.LastWrite };
                FileSystemEventHandler changed = (_, _) => Dispatcher.UIThread.Post(() => Soon(1));
                w.Changed += changed; w.Created += changed; w.Deleted += changed;
                w.Renamed += (_, _) => Dispatcher.UIThread.Post(() => Soon(1));
                // Broken, for example because the folder is gone: the slow tick starts a new one.
                w.Error += (_, _) => Dispatcher.UIThread.Post(() => { if (watchers.Remove(folder, out var old)) old.Dispose(); });
                w.EnableRaisingEvents = true;
                watchers[folder] = w;
            }
            catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { }
        }
    }
}

/// <summary>The only way online, and only to the weather service.</summary>
static class Web
{
    static readonly Lazy<HttpClient> client = new(() => new HttpClient { Timeout = TimeSpan.FromSeconds(15), MaxResponseContentBufferSize = 1 << 20 });
    public static async Task<byte[]?> Get(string url)
    {
        try { return await client.Value.GetByteArrayAsync(url); }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { return null; } // offline, slow or an answer that is not OK
    }
}
