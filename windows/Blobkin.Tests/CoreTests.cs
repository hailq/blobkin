using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Blobkin.Core;
using static Blobkin.Core.Time;

namespace Blobkin.Tests;

/// <summary>The first part follows Tests/BlobkinCoreTests, test by test. The second part is about Windows.</summary>
sealed partial class CoreTests : IDisposable
{
    public static readonly (string, Action<CoreTests>)[] All =
    [
        ("timestamps and names", t => t.TimestampAndNames()),
        ("replies count once and half lines wait", t => t.RepliesCountOnceAndHalfLinesWait()),
        ("session from logs and interrupt", t => t.SessionFromLogsAndInterrupt()),
        ("titles", t => t.Titles()),
        ("events ask and answer", t => t.EventsAskAndAnswer()),
        ("Codex counts differences and limits", t => t.CodexCountsDifferencesAndLimits()),
        ("limits merge and estimate", t => t.LimitsMergeAndEstimate()),
        ("jar shows the moving limit", t => t.JarShowsTheMovingLimit()),
        ("moods", t => t.MoodsFollowTheSnapshot()),
        ("small talk tells the most useful thing first", t => t.SmalltalkTellsTheMostUsefulThingFirst()),
        ("how long it took", t => t.HowLongItTook()),
        ("weather", t => t.WeatherAnswers()),
        ("scenery", t => t.SceneryFollowsTheWeather()),
        ("weather in small talk", t => t.WeatherInSmalltalk()),
        ("focus timer", t => t.FocusTimers()),
        ("special days", t => t.SpecialDays()),
        ("dizzy", t => t.Dizzy()),
        ("tummy", t => t.TummyFills()),
        ("shake", t => t.Shaking()),
        ("corner and edge", t => t.CornerAndEdge()),
        ("walk", t => t.Walking()),
        ("pushed against the edge", t => t.Pushed()),
        ("tidings from the edge", t => t.TidingsOnce()),
        ("absence", t => t.AwayAndBack()),
        ("doorway", t => t.Doors()),
        ("coach", t => t.CoachPicks()),
        ("muscle", t => t.MuscleGrowsAndGoes()),
        ("stickers from looking around", t => t.StickersFromLookingAround()),
        ("answered questions", t => t.AnsweredQuestions()),
        ("album", t => t.Album()),
        ("leisure", t => t.FreeTime()),
        ("after the gym", t => t.AfterTheGym()),
        ("muscle at stake", t => t.MuscleAtStake()),
        ("Windows: project names", t => t.WindowsNames()),
        ("Windows: PowerShell counts as running commands", t => t.PowerShell()),
        ("Windows: a log that is still open can be read, renamed and deleted", t => t.OpenLogs()),
        ("Windows: which helper is on", t => t.HelperIsOn()),
        ("nothing there, and rubbish", t => t.NothingAndRubbish()),
        ("long lines and big files", t => t.LongLines()),
        ("days with a changed clock", t => t.ChangedClock()),
        ("numbers in words", t => t.NumbersInWords()),
        ("new settings stay", t => t.NewSettingsStay()),
        ("training in the app", t => t.TrainingInTheApp()),
        ("free time in the app", t => t.FreeTimeInTheApp()),
        ("focus timer in the app", t => t.FocusInTheApp()),
        ("news at the desk", t => t.NewsAtTheDesk()),
        ("the weather never comes unasked", t => t.SkyKeepsToItself()),
        ("settings stay, also after damage", t => t.SettingsStay()),
        ("days together bring hats", t => t.DaysTogether()),
        ("muted and put away sessions do not count", t => t.MutedAndPutAway()),
        ("what the bubble says", t => t.BubbleWords()),
        ("each question is announced once", t => t.Announcements()),
        ("windows stay on the screen", t => t.WindowsStayOnTheScreen()),
        ("Pip swings in the hand and hangs still", t => t.Swinging()),
        ("refill times", t => t.RefillTimes()),
        ("the helper leaves no trace", t => t.HelperLeavesNoTrace()),
        ("the helper refuses what it does not understand", t => t.HelperRefuses()),
        ("the helper follows links and new files", t => t.HelperFollowsLinks()),
        ("the helper writes only names and states", t => t.HelperWritesOnlyNames()),
        ("the status line works in every shell", t => t.StatusLineInEveryShell()),
        ("the helper leaves AI Cockpit alone", t => t.HelperAndCockpit()),
        ("the helper gets a new version, also while it runs", t => t.HelperUpdates()),
        ("status line and old notes", t => t.StatusLineAndOldNotes()),
        ("many sessions write at the same moment", t => t.ManyWriters()),
        ("Windows: one status line for Git Bash and PowerShell", t => t.OneLineForBothShells()),
    ];

    readonly string home = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString());
    const double T0 = 1_798_000_000_000; // a fixed moment, so nothing depends on the clock
    const string Log = "claude/projects/a/s1.jsonl", Events = "helper/events/a.jsonl";

    public CoreTests() { foreach (var d in new[] { "claude/projects/a", "codex/sessions", "helper/events", "helper/status" }) Directory.CreateDirectory(At(d)); }
    public void Dispose() => Directory.Delete(home, true);

    string At(string path) => Path.Combine([home, .. path.Split('/')]);
    Places Places() => new(k => k switch { "CLAUDE_CONFIG_DIR" => At("claude"), "CODEX_HOME" => At("codex"), "COCKPIT_HOME" => At("helper"), "BLOBKIN_HOME" => At("own"), _ => null });
    Engine Engine() => new(Places());
    static string Stamp(double t) => DateTimeOffset.UnixEpoch.AddMilliseconds(t).ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'");
    void Append(string path, params JsonObject[] lines) => File.AppendAllText(At(path), string.Concat(lines.Select(l => l.ToJsonString() + "\n")));
    static JsonObject Reply(double t, string id, int output, string? stop = null) => new()
    {
        ["type"] = "assistant", ["sessionId"] = "s1", ["timestamp"] = Stamp(t), ["cwd"] = "/x/storefront", ["entrypoint"] = "claude-desktop",
        ["message"] = new JsonObject { ["id"] = id, ["model"] = "claude-opus-5-6", ["stop_reason"] = stop, ["usage"] = new JsonObject { ["output_tokens"] = output, ["input_tokens"] = 1000 } },
    };
    static JsonObject Event(double t, string e, string? tool = null, string? err = null)
    {
        var o = new JsonObject { ["t"] = t, ["e"] = e, ["s"] = "s1", ["p"] = "storefront" };
        if (tool is not null) o["tool"] = tool;
        if (err is not null) o["err"] = err;
        return o;
    }
    static Limit Five(double used, Provider p = Provider.Claude, double? resets = null) => new(p, "5 hours", used, resets ?? T0 + Hour, 5 * Hour, T0);
    static Snapshot Snap(State[] states, Limit[] limits) =>
        new(T0, [.. states.Select((s, i) => new Session($"{i}", Provider.Claude, "p", s, "", T0, T0))], limits, [], [], [.. limits.Select(l => l.Provider).Distinct()]);

    void TimestampAndNames()
    {
        Check.Same(Millis("2026-12-23T08:25:58.123Z"), 1_798_014_358_123);
        Check.Same(Millis("2026-12-23T08:25:58Z"), 1_798_014_358_000);
        foreach (var odd in new[] { "yesterday", "2026-13-45T99:99:99.000Z", "xxxx-xx-xxTxx:xx:xxZ", null }) Check.Same(Millis(odd), null);
        Check.Same(Names.Project("/Users/me/code/shop/.claude/worktrees/x"), "shop");
        Check.Same(Names.Project("/a/scratch-workspaces/1/scratch-2026-12-22-bc7b71/sub"), "No folder (7b71)");
        Check.Same(Names.Project(null), "Unknown");
        Check.Same(Names.Project("/"), "Unknown");
        Check.Same(Names.Project("/Users/me/", "/Users/me"), "Home");
    }

    void RepliesCountOnceAndHalfLinesWait()
    {
        var e = Engine();
        var half = Reply(T0, "m2", 7).ToJsonString();
        Append(Log, Reply(T0, "m1", 10), Reply(T0 + 1, "m1", 50));
        File.AppendAllText(At(Log), half[..60]);
        Check.Same(e.Collect(T0 + 1000).Week[^1].Claude, 50);
        File.AppendAllText(At(Log), half[60..] + "\n");
        Check.Same(e.Collect(T0 + 2000).Week[^1].Claude, 57);
        // Replaced by a shorter file: read again from the start.
        File.WriteAllText(At(Log), Reply(T0, "m3", 3).ToJsonString() + "\n");
        Check.Same(e.Collect(T0 + 3000).Week[^1].Claude, 60);
    }

    void SessionFromLogsAndInterrupt()
    {
        var e = Engine();
        Append(Log, Reply(T0, "m1", 1));
        var s = e.Collect(T0 + 1000).Sessions[0];
        Check.Same((s.State, s.Project, s.Place), (State.Working, "storefront", Place.ClaudeApp));
        Append(Log, Reply(T0 + 5000, "m2", 1, "end_turn"));
        Check.Same(e.Collect(T0 + 6000).Sessions[0].State, State.Finished);
        File.AppendAllText(At(Log), $$"""{"type":"user","sessionId":"s1","timestamp":"{{Stamp(T0 + 9000)}}","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]} }""" + "\n");
        Check.Same(e.Collect(T0 + 9500).Sessions.Count, 0);
    }

    void Titles()
    {
        var e = Engine();
        string Name() => e.Collect(T0 + 1).Sessions[0].Name;
        Append(Log, Reply(T0, "m1", 1));
        Check.Same(Name(), "storefront");
        Append(Log, new JsonObject { ["type"] = "ai-title", ["sessionId"] = "s1", ["aiTitle"] = "Fix the cart" });
        Check.Same(Name(), "Fix the cart");
        Append(Log, new JsonObject { ["type"] = "custom-title", ["sessionId"] = "s1", ["customTitle"] = "Cart" }, new JsonObject { ["type"] = "ai-title", ["sessionId"] = "s1", ["aiTitle"] = "Other" });
        Check.Same(Name(), "Cart");
    }

    void EventsAskAndAnswer()
    {
        var e = Engine();
        Append(Events, Event(T0, "UserPromptSubmit"), Event(T0 + 1, "PermissionRequest", "Bash"));
        var s = e.Collect(T0 + 10).Sessions[0];
        Check.Same((s.State, s.Detail), (State.Needs, "Wants to run a command"));
        Append(Events, Event(T0 + 20, "PostToolUse", "Read")); // a parallel tool is not the answer
        Check.Same(e.Collect(T0 + 30).Sessions[0].State, State.Needs);
        Append(Events, Event(T0 + 40, "PostToolUse", "Bash"));
        Check.Same(e.Collect(T0 + 50).Sessions[0].State, State.Working);
        Append(Events, Event(T0 + 60, "StopFailure", err: "rate_limit"));
        Check.Yes(e.Collect(T0 + 70).Sessions[0].LimitReached);
        Append(Events, Event(T0 + 80, "SessionEnd"));
        Check.Same(e.Collect(T0 + 90).Sessions.Count, 0);
    }

    void CodexCountsDifferencesAndLimits()
    {
        JsonObject Count(double t, int output) => JsonNode.Parse($$$"""
            {"timestamp":"{{{Stamp(t)}}}","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":30,"window_minutes":300,"resets_at":{{{(T0 + Hour) / 1000}}} },"secondary":null},
             "info":{"total_token_usage":{"input_tokens":{{{output * 2}}},"cached_input_tokens":0,"output_tokens":{{{output}}},"total_tokens":{{{output * 3}}} },"last_token_usage":{"output_tokens":{{{output}}} } } } }
            """)!.AsObject();
        Append("codex/sessions/r.jsonl",
            new JsonObject { ["timestamp"] = Stamp(T0), ["type"] = "session_meta", ["payload"] = new JsonObject { ["id"] = "c1", ["cwd"] = "/x/docs", ["originator"] = "Codex Desktop" } },
            new JsonObject { ["timestamp"] = Stamp(T0), ["type"] = "event_msg", ["payload"] = new JsonObject { ["type"] = "task_started" } },
            Count(T0 + 1, 10), Count(T0 + 2, 10), Count(T0 + 3, 25));
        var s = Engine().Collect(T0 + 1000);
        Check.Same(s.Week[^1].Codex, 25);
        Check.Same((s.Sessions[0].Place, s.Sessions[0].Project), (Place.CodexApp, "docs"));
        Check.SameAll(s.Limits, [new Limit(Provider.Codex, "5 hours", 30, T0 + Hour, 5 * Hour, T0 + 3)]);
        Check.SameAll(s.Active, [Provider.Codex]);
    }

    void LimitsMergeAndEstimate()
    {
        var end = T0 + Hour;
        Reading[] r = [new(T0, new() { ["five_hour"] = (20, end) }), new(T0 + 9000, new() { ["five_hour"] = (12, end) })];
        Spend[] uses = [new(T0 - Minute, 2), new(T0 + 10 * Minute, 1)];
        var merged = Limits.Merge(r, t => uses.Any(u => u.T > t));
        Check.Same(merged[0].Used, 20); Check.Yes(merged[0].UsedSince);
        var g = Limits.Estimate(merged, r, uses, T0 + 20 * Minute)[0];
        Check.Near(g.Used, 30); Check.Yes(g.Estimated);
        Check.Same(Limits.Estimate(merged, r, uses, end + Minute)[0].Used, 0); // nothing used since the reset
        Check.Same(Limits.Estimate(merged, r, [.. uses, new(T0 + 11 * Minute, 500)], T0 + 20 * Minute)[0].Used, 99); // a guess never says empty
    }

    void JarShowsTheMovingLimit()
    {
        static Limit Week(double used) => new(Provider.Claude, "Week", used, T0 + 3 * Day, 7 * Day, T0);
        static Limit? Jar(double five, double week, double now) => Snap([], [Five(five), Week(week)]).Jar(Provider.Claude, now);
        Check.Same(Jar(6, 60, T0)?.Label, "5 hours");
        Check.Same(Jar(6, 100, T0)?.Label, "Week");
        Check.Same(Jar(100, 60, T0)?.Left(T0), 0);
        Check.Same(Jar(100, 60, T0 + 2 * Hour)?.Left(T0 + 2 * Hour), 100);
        Check.Same(Snap([], []).Jar(Provider.Codex, T0), null);
    }

    void MoodsFollowTheSnapshot()
    {
        static Mood Of(State[] states, Limit[] limits, double after = 0) => Moods.Of(Snap(states, limits), T0 + after);
        const State working = State.Working, finished = State.Finished;
        Check.Same(Of([], []), Mood.Happy);
        Check.Same(Of([working], [Five(40)]), Mood.Focus);
        Check.Same(Of([working], [Five(85)]), Mood.Hungry);
        Check.Same(Of([working, State.Needs], [Five(100)]), Mood.Wave);
        Check.Same(Of([], [Five(100)]), Mood.Nap);
        Check.Same(Of([], [Five(100)], 2 * Hour), Mood.Happy); // refilled
        Check.Same(Of([], [Five(100), Five(10, Provider.Codex)]), Mood.Hungry); // one of two still has some
        // A full jar with a week that runs low: not hungry, the week row warns instead. An empty week is empty.
        static Limit Week(double used) => new(Provider.Codex, "Week", used, T0 + 4 * Day, 7 * Day, T0);
        var refilled = Five(100, Provider.Codex, T0 - Minute);
        Check.Same(Of([working], [Five(2), refilled, Week(89)]), Mood.Focus);
        Check.Same(Of([working], [Five(2), refilled, Week(100)]), Mood.Hungry);
        Check.Same(Snap([working], [Five(2), refilled, Week(100)]).Hungriest(T0), (Provider.Codex, 0));
        Check.Same(Of([finished], [], Minute), Mood.Cheer);
        // While others work, the cheer is short.
        Check.Same(Of([finished, working], [], 19_000), Mood.Cheer); Check.Same(Of([finished, working], [], 21_000), Mood.Focus);
        Check.Same(Of([finished], [], 11 * Minute), Mood.Happy);
    }

    void SmalltalkTellsTheMostUsefulThingFirst()
    {
        const double now = 1_700_000_000_000;
        static Session S(string name, State state, string detail, double minutes, bool limit = false) => new(name, Provider.Claude, name, state, detail, now - minutes * Minute, now) { LimitReached = limit };
        static Limit Jar(Provider p, double used, double inMinutes = 60) => new(p, "5 hours", used, now + inMinutes * Minute, 5 * Hour, now);
        static List<Fact> Facts(Session[] sessions, Limit[] limits, double week = 0) =>
            Smalltalk.Facts(new(now, sessions, limits, week == 0 ? [] : [new(now, week, 0)], [], [.. limits.Select(l => l.Provider)]), now, _ => "15:40");
        var all = Facts([S("docs", State.Working, "Editing files", 6), S("api", State.Working, "Working", 21), S("app", State.Finished, "Finished", 1), S("shop", State.Needs, "Wants to run a command", 3)],
            [Jar(Provider.Claude, 42), Jar(Provider.Codex, 86)], 1_250_000);
        Check.SameAll(all.Select(f => $"{f.Title}: {f.Text}"), ["shop: Wants to run a command", "app: is finished!", "Codex: 1 cookie left, more at 15:40", "2 are busy: api: working, 21 min",
            "Claude: 6 cookies left, more at 15:40", "This week: 1.2M tokens written, 1.2M today"]);
        Check.SameAll(all.Select(f => f.Offer), [Offer.Show, Offer.Show, Offer.Open, Offer.Open, Offer.Open, Offer.Open]);
        Check.Same(Facts([], []).Count, 0); // only the giggle
        // One session is told by name. A session that waits for a refill asks nothing.
        Check.Same(Facts([S("docs", State.Working, "Editing files", 6)], [])[0], new Fact("docs", "Editing files, 6 min", Offer.Open));
        Check.SameAll(Facts([S("docs", State.Needs, "Limit reached", 6, true)], [Jar(Provider.Claude, 100)]).Select(f => f.Text), ["Out of cookies, more at 15:40"]);
        Check.SameAll(Facts([], [Jar(Provider.Claude, 97), Jar(Provider.Codex, 100, -5)]).Select(f => f.Text), ["Only crumbs left, more at 15:40", "The cookie jar is full"]);
    }

    void HowLongItTook()
    {
        // From the logs.
        Append(Log, new JsonObject { ["type"] = "user", ["sessionId"] = "s1", ["timestamp"] = Stamp(T0), ["cwd"] = "/x/storefront", ["message"] = new JsonObject { ["content"] = "hi" } }, Reply(T0 + 12 * Minute, "m1", 1, "end_turn"));
        var s = Engine().Collect(T0 + 13 * Minute).Sessions[0];
        Check.Same((s.Took, s.DoneWords), (12 * Minute, "is finished! It took 12 min."));
        Check.Same((s with { Took = 20_000 }).DoneWords, "is finished!");
        Check.Same((s with { Took = null }).DoneWords, "is finished!");
        Check.Same((s with { Took = 65 * Minute }).DoneWords, "is finished! It took 1 h 5 min.");
        // From the helper: a second message in between belongs to the same work, a new one starts again.
        var t = new Tracker();
        double? Took(params JsonObject[] all)
        {
            foreach (var e in all) { using var d = JsonDocument.Parse(e.ToJsonString()); t.Apply(d.RootElement); }
            return t.List(T0 + Hour).First().Took;
        }
        Check.Same(Took(Event(T0, "Stop")), null); // the start was not seen
        Check.Same(Took(Event(T0 + Minute, "UserPromptSubmit"), Event(T0 + 2 * Minute, "UserPromptSubmit")), null);
        Check.Same(Took(Event(T0 + 6 * Minute, "Stop")), 5 * Minute);
        Check.Same(Took(Event(T0 + 20 * Minute, "UserPromptSubmit")), null);
        Check.Same(Took(Event(T0 + 23 * Minute, "Stop")), 3 * Minute);
        // Codex writes both ends down.
        static JsonObject Codex(double at, string type) => new() { ["timestamp"] = Stamp(at), ["type"] = "event_msg", ["payload"] = new JsonObject { ["type"] = type } };
        Append("codex/sessions/c.jsonl", Codex(T0, "task_started"), Codex(T0 + 4 * Minute, "task_complete"));
        Check.Same(Engine().Collect(T0 + 13 * Minute).Sessions.First(x => x.Provider == Provider.Codex).Took, 4 * Minute);
    }

    // Windows

    void WindowsNames()
    {
        const string me = @"C:\Users\Ann Lee";
        foreach (var (path, name) in new[]
        {
            (@"C:\Users\Ann Lee\code\shop", "shop"), (@"C:\Users\Ann Lee\code\shop\", "shop"), ("D:/work/shop", "shop"), (@"c:\users\ann lee", "Home"), (@"C:\Users\Ann Lee\", "Home"),
            (@"\\?\C:\Users\Ann Lee\code\shop", "shop"), (@"\\?\C:\Users\Ann Lee", "Home"), (@"\\server\share\shop", "shop"), (@"C:\code\shop\.claude\worktrees\x", "shop"),
            (@"C:\a\scratch-workspaces\1\scratch-2026-12-22-bc7b71\sub", "No folder (7b71)"), (@"D:\", "D:"), ("/c/Users/ann/shop", "shop"),
        }) Check.Same(Names.Project(path, me), name);
        Check.Same(Names.Project(@"/home/me/a\b", "/home/me"), @"a\b"); // not a Windows path
        // All the way from a log.
        var line = Reply(T0, "m1", 5); line["cwd"] = @"C:\Users\Ann Lee\code\Café";
        Append(Log, line);
        var s = Engine().Collect(T0 + 1);
        Check.Same((s.Sessions[0].Project, s.Projects[0].Name), ("Café", "Café"));
    }

    void PowerShell()
    {
        var e = Engine();
        Append(Events, Event(T0, "UserPromptSubmit"), Event(T0 + 1, "PermissionRequest", "PowerShell"));
        Check.Same(e.Collect(T0 + 10).Sessions[0].Detail, "Wants to run a command");
        Append(Events, Event(T0 + 20, "PostToolUse", "PowerShell"));
        Check.Same(e.Collect(T0 + 30).Sessions[0].Detail, "Running commands");
    }

    void OpenLogs()
    {
        var e = Engine();
        using (var writer = new FileStream(At(Log), FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete))
        {
            for (var i = 1; i <= 3; i++)
            {
                writer.Write(Encoding.UTF8.GetBytes(Reply(T0 + i, $"m{i}", 10).ToJsonString() + "\n"));
                writer.Flush();
                Check.Same(e.Collect(T0 + 100).Week[^1].Claude, 10 * i);
            }
        }
        using (Files.Open(At(Log)))
        {
            File.AppendAllText(At(Log), "\n");
            File.Move(At(Log), At("claude/projects/a/s2.jsonl"));
            File.Delete(At("claude/projects/a/s2.jsonl"));
        }
        Check.Same(e.Collect(T0 + 200).Week[^1].Claude, 30);
    }

    void HelperIsOn()
    {
        void Settings(string command) => File.WriteAllText(At("claude/settings.json"), new JsonObject { ["hooks"] = new JsonObject { ["Stop"] = new JsonArray(new JsonObject { ["hooks"] = new JsonArray(new JsonObject { ["type"] = "command", ["command"] = command }) }) } }.ToJsonString());
        Check.No(Places().HelperIsOn);
        Settings("say done"); Check.No(Places().HelperIsOn);
        Settings(Path.Combine(At("own"), "bin", "blobkin-helper.exe")); Check.Yes(Places().HelperIsOn);
        // With its own helper on, Blobkin listens only to that one.
        Directory.CreateDirectory(At("own/events"));
        Append(Events, Event(T0, "PermissionRequest", "Bash"));
        Check.Same(Engine().Collect(T0 + 1).Sessions.Count, 0);
        Append("own/events/a.jsonl", Event(T0, "PermissionRequest", "Bash"));
        Check.Same(Engine().Collect(T0 + 1).Sessions.Count, 1);
        foreach (var odd in new[] { "[]", "{", """{"hooks":[]}""", """{"hooks":{"Stop":"x","Start":[1,{"hooks":[1,{"command":2}]}]}}""" })
        {
            File.WriteAllText(At("claude/settings.json"), odd);
            Check.No(Places().HelperIsOn);
        }
    }

    void NothingAndRubbish()
    {
        var empty = new Engine(new(_ => null, At("nobody"))).Collect(T0);
        Check.Same((empty.Sessions.Count, empty.Active.Count, empty.Week.Count), (0, 0, 7));
        File.WriteAllText(At(Log), "not json \"type\":\"user\"\n[\"type\":\"user\"]\n[1,\"type\\\":\\\"user\"]\n\n{\"type\":\"user\"}\n{\"type\":\"assistant\",\"sessionId\":\"s1\",\"timestamp\":5,\"message\":7}\n");
        File.WriteAllBytes(At("claude/projects/a/s2.jsonl"), [.. "{\"type\":\"user\",\"sessionId\":\""u8, 0xff, 0xfe, .. "\",\"timestamp\":\"2026-12-23T08:25:58Z\"}\n"u8]);
        File.WriteAllText(At("helper/status/a.json"), "{");
        File.WriteAllText(At("helper/status/b.json"), """{"rate_limits":{"five_hour":null,"seven_day":3}}""");
        File.WriteAllText(At(Events), "1\n{\"s\":1}\n{\"s\":\"a\",\"e\":\"Stop\",\"t\":\"now\"}\n");
        File.WriteAllText(At("codex/sessions/x.jsonl"), "{\"type\":\"token_count\"}\n{\"timestamp\":\"2026-12-23T08:25:58Z\",\"payload\":{\"type\":\"token_count\",\"info\":null,\"rate_limits\":null}}\n");
        var s = Engine().Collect(T0);
        Check.Same((s.Limits.Count, s.Active.Count), (0, 0));
    }

    void LongLines()
    {
        // Longer than one read, so the line has to be put together again.
        var big = Reply(T0, "m1", 5); big["filler"] = new string('x', 9_000_000);
        Append(Log, big, Reply(T0 + 1, "m2", 6), big, Reply(T0 + 2, "m3", 7));
        Check.Same(Engine().Collect(T0 + 10).Week[^1].Claude, 18);
    }

    void ChangedClock()
    {
        // Santiago skips midnight in spring. Havana has it twice in autumn.
        // Windows has its own names for them, and the app itself only ever asks for the zone of the computer.
        Dictionary<string, string> windows = new() { ["America/Santiago"] = "Pacific SA Standard Time", ["America/Havana"] = "Cuba Standard Time", ["Europe/Berlin"] = "W. Europe Standard Time", ["Asia/Ho_Chi_Minh"] = "SE Asia Standard Time" };
        string Start(string zone, string at, int back = 0) => Stamp(StartOfDay(Millis(at)!.Value, back, TimeZoneInfo.FindSystemTimeZoneById(OperatingSystem.IsWindows() ? windows[zone] : zone)));
        Check.Same(Start("America/Santiago", "2026-09-06T15:00:00Z"), "2026-09-06T04:00:00.000Z");
        Check.Same(Start("America/Havana", "2026-11-01T15:00:00Z"), "2026-11-01T04:00:00.000Z");
        Check.Same(Start("Europe/Berlin", "2026-03-30T10:00:00Z", 1), "2026-03-28T23:00:00.000Z");
        Check.Same(Start("Asia/Ho_Chi_Minh", "2026-12-23T18:00:00Z"), "2026-12-23T17:00:00.000Z");
    }

    void NumbersInWords() =>
        Check.SameAll(new double[] { 0, 999, 1000, 1500, 2500, 999_499, 999_500, 1_150_000, 1_250_000, 1_350_000, 1_750_000, 12_340_000 }.Select(Smalltalk.Compact),
            ["0", "999", "1K", "2K", "3K", "999K", "1.0M", "1.1M", "1.2M", "1.4M", "1.8M", "12.3M"]);

    // Settings, the desktop pet and its bubble

    void SettingsStay()
    {
        var file = At("own/settings.json");
        var a = new Settings(file, T0);
        Check.Yes(a.Fresh);
        var changes = 0; a.Changed += () => changes++;
        a.Name = "A name that is far too long"; a.Friend = Friend.Robot; a.Coat = Coat.Sky; a.Hat = Hat.Crown; a.Quiet = a.Pet = a.HidCodexHint = true;
        a.PetAt = (-1200, 40); a.Muted = ["Café \"x\"", "shop"];
        Check.Same(changes, 8); // its place changes nothing on screen
        a.Quiet = true; Check.Same(changes, 8); // nothing new
        var b = new Settings(file, T0 + 5 * Day);
        Check.No(b.Fresh);
        Check.Same((b.Name, b.Friend, b.Coat, b.Hat, b.Quiet, b.Pet, b.Notify, b.HidCodexHint, b.PetAt, b.Born), ("A name that is", Friend.Robot, Coat.Sky, Hat.Crown, true, true, false, true, (-1200, 40), T0));
        Check.SameAll(b.Muted, ["Café \"x\"", "shop"]);
        // One thing from a newer Blobkin does not cost the rest.
        File.WriteAllText(file, """{"friend":"dragon","coat":"7","hat":"crown","name":5,"pet":"yes","quiet":true,"petX":1e99,"petY":2,"muted":[1,"shop"],"born":-3}""");
        var c = new Settings(file, T0);
        Check.Same((c.Friend, c.Coat, c.Hat, c.Name, c.Pet, c.Quiet, c.PetAt, c.Born), (Friend.Blob, Coat.Mint, Hat.Crown, "", false, true, (1_000_000, 2), T0));
        Check.SameAll(c.Muted, ["shop"]);
        foreach (var odd in new[] { "", "{", "[]", "null" }) { File.WriteAllText(file, odd); Check.Same(new Settings(file, T0).Hat, Hat.None); }
        Check.Same(Directory.GetFiles(At("own")).Length, 1);
        new Settings().Quiet = true; // kept nowhere
    }

    void DaysTogether()
    {
        var s = new Settings(null, T0);
        Check.Same((s.Days(T0), s.Days(T0 + Day), s.Days(T0 + 29 * Day), s.Days(T0 - 5 * Day)), (1, 2, 30, 1));
        Check.SameAll(Settings.Wardrobe.Where(h => Settings.Day(h) <= s.Days(T0 + 6 * Day)), [Hat.None, Hat.Flower, Hat.Beanie, Hat.Party]);
    }

    void MutedAndPutAway()
    {
        var s = new Settings(null, T0);
        var d = new Desk(s, T0 - Hour);
        Check.Same((d.Mood(T0), d.Waiting(T0), d.Visible(T0).Count), (Mood.Nap, 0, 0)); // nothing read yet
        d.Snapshot = Demo.Of(Mood.Wave, T0);
        Check.Same((d.Mood(T0), d.Waiting(T0)), (Mood.Wave, 1));
        d.Mute("storefront", true); d.Mute("storefront", true);
        Check.SameAll(s.Muted, ["storefront"]);
        Check.Same((d.Mood(T0), d.Waiting(T0)), (Mood.Focus, 0));
        d.Mute("storefront", false);
        Check.Same(d.Mood(T0), Mood.Wave);
        d.Dismiss(d.Question(T0)!);
        Check.Same(d.Mood(T0), Mood.Focus);
        // The next question of the same session is a new one.
        d.Snapshot = d.Snapshot with { Sessions = [d.Snapshot.Sessions[0] with { Since = T0 }] };
        Check.Same(d.Mood(T0), Mood.Wave);
        d.Snapshot = Demo.Of(Mood.Cheer, T0);
        Check.Same((d.Visible(T0).Count, d.Visible(T0 + Hour).Count), (2, 1)); // finished work leaves after an hour
        d.Snapshot = Demo.Of(Mood.Hungry, T0); Check.Same(d.HungryWords(T0), "Only a few Claude cookies left.");
        d.Snapshot = Demo.Of(Mood.Nap, T0); Check.Same(d.HungryWords(T0), "Claude is out of cookies.");
    }

    void BubbleWords()
    {
        var s = new Settings(null, T0);
        var d = new Desk(s, T0);
        Check.Same(d.Words(T0, _ => true), null);
        d.Snapshot = Demo.Of(Mood.Wave, T0);
        var q = d.Words(T0, _ => true)!;
        Check.Same((q.Title, q.Text, q.Button, q.Also), ("storefront", "Wants to run a command", "Show me", null));
        Check.Same(d.Words(T0, _ => false)!.Button, "Got it");
        s.Quiet = true; Check.Same(d.Words(T0, _ => true)!.Title, "storefront"); // questions also in quiet mode
        d.Snapshot = Demo.Of(Mood.Cheer, T0); Check.Same(d.Words(T0, _ => true), null);
        s.Quiet = false;
        var f = d.Words(T0, _ => true)!;
        Check.Same((f.Title, f.Text, f.Button, f.Also), ("mobile-app", "is finished! It took 12 min.", "Show me", "Got it"));
        Check.Same(d.Words(T0 + 11 * Minute, _ => true), null);
        d.Dismiss(f.Session!); Check.Same(d.Words(T0, _ => true), null);
        // A used up limit is no question.
        var w = Demo.Of(Mood.Wave, T0);
        d.Snapshot = w with { Sessions = [w.Sessions[0] with { LimitReached = true }] };
        Check.Same((d.Words(T0, _ => true), d.Waiting(T0)), (null, 0));
    }

    void Announcements()
    {
        var s = new Settings(null, T0);
        var d = new Desk(s, T0);
        void Ask(params double[] since) => d.Snapshot = Demo.Of(Mood.Happy, T0) with { Sessions = [.. since.Select((t, i) => new Session($"s{i}", Provider.Claude, "shop", State.Needs, "Asks", t, t))] };
        Ask(T0 + 1000); Check.Same(d.Announce(T0 + 9000).New.Count, 0); // switched off
        s.Notify = true;
        Ask(T0 - 1000); Check.Same(d.Announce(T0 + 9000).New.Count, 0); // was there before Blobkin
        Ask(T0 + 1000);
        var early = d.Announce(T0 + 2000);
        Check.Same((early.New.Count, early.Again), (0, 2100.0));
        Check.Same(d.Announce(T0 + 4100).New.Count, 1);
        Check.Same(d.Announce(T0 + 5000).New.Count, 0);
        Ask(T0 + 1000, T0 + 2000); Check.SameAll(d.Announce(T0 + 9000).New.Select(x => x.Id), ["s1"]);
        Ask(T0 + 1000); Check.SameAll(d.Announce(T0 + 9500).Answered, [$"s1@{(long)T0 + 2000}"]);
        Ask(T0 + 10_000); Check.Same(d.Announce(T0 + 20_000).New.Count, 1); // the same session asks again
        d.Mute("shop", true); Check.Same((d.Announce(T0 + 21_000).Answered.Count, d.Announce(T0 + 22_000).New.Count), (1, 0));
    }

    void WindowsStayOnTheScreen()
    {
        // Two screens, the second one to the left of the first and a little higher.
        Area main = new(0, 0, 1920, 1040), left = new(-1280, -200, 1280, 984), pip = new(1700, 850, 150, 171);
        Check.Same(Spots.Nearest(pip, [main, left]), (1700.0, 850.0));
        Check.Same(Spots.Nearest(pip with { X = 5000, Y = 5000 }, [main, left]), (1770.0, 869.0));
        Check.Same(Spots.Nearest(pip with { X = -900 }, [main, left]), (-900.0, 613.0));
        Check.Same(Spots.Nearest(pip with { X = -900 }, [main]), (0.0, 850.0)); // unplugged
        Check.Same(Spots.Nearest(pip, []), (1700.0, 850.0));
        Check.Same(Spots.Beside(pip, 340, 560, main, 8), (1352.0, 461.0));
        Check.Same(Spots.Beside(pip with { X = 20, Y = 0 }, 340, 560, main, 8), (178.0, 8.0));
        Check.Same(Spots.Tray(340, 560, new(0, 0, 1920, 1080), main, 12), (1568.0, 468.0));
        Check.Same(Spots.Tray(340, 560, new(0, 0, 1920, 1080), new(0, 40, 1920, 1040), 12), (1568.0, 52.0)); // the taskbar is at the top
        Check.Same(Spots.Above(pip, 40, 200, 80, main, 4), (1675.0, 810.0));
        Check.Same(Spots.Above(pip with { X = 1800, Y = 10 }, 40, 300, 80, main, 4), (1616.0, 177.0)); // no room above
    }

    void Swinging()
    {
        var s = new Swing();
        for (var i = 0; i < 30; i++) s.Step(12, 1 / 60.0);
        Check.Yes(s.Angle is > 10 and <= 30);
        for (var i = 0; i < 120; i++) s.Step(0, 1 / 60.0);
        Check.Yes(Math.Abs(s.Angle) < 0.1);
        for (var i = 0; i < 200; i++) { s.Step(i % 2 == 0 ? 9000 : -9000, 0.05); Check.Yes(Math.Abs(s.Angle) <= 30); }
        s.Step(5, 0); Check.Yes(double.IsFinite(s.Angle));
    }

    void RefillTimes()
    {
        var at = Millis("2026-12-23T14:05:00Z")!.Value;
        Check.Same((Refill(at, at - Hour, TimeZoneInfo.Utc), Refill(at, at - 3 * Day, TimeZoneInfo.Utc)), ("14:05", "Wed 14:05"));
        Format = "h:mm tt";
        try { Check.Same(Refill(at, at - Hour, TimeZoneInfo.Utc), "2:05 PM"); } finally { Format = "HH:mm"; }
    }

    // MARK: The helper

    /// <summary>The real program, as one file. Only with BLOBKIN_HELPER, see check.sh.</summary>
    static string Built => Environment.GetEnvironmentVariable("BLOBKIN_HELPER") is { Length: > 0 } p && File.Exists(p) ? p : throw new Failure("BLOBKIN_HELPER does not name the built helper. Use check.sh");
    string ClaudeSettings => At("claude/settings.json");
    Helper Helper() => new(Places(), home);
    JsonNode Read(string path) => path.Split('/').Aggregate(JsonNode.Parse(File.ReadAllText(ClaudeSettings))!, (n, k) => (int.TryParse(k, out var i) ? n[i] : n[k])!);
    string Line => (string)Read("statusLine/command")!;

    /// <summary>Only Git Bash will do: a plain "bash" can be the one for Linux on Windows. check.sh names it.</summary>
    static string Bash => Environment.GetEnvironmentVariable("BLOBKIN_BASH") is { Length: > 0 } p ? p : OperatingSystem.IsWindows() ? throw new Failure("BLOBKIN_BASH does not name Git Bash. Use check.sh") : "bash";

    static (int, string) Run(string program, string[] arguments, string input, string? me = null)
    {
        var how = new System.Diagnostics.ProcessStartInfo(program, arguments) { RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, StandardInputEncoding = new UTF8Encoding(false), StandardOutputEncoding = Encoding.UTF8 };
        how.Environment.Remove("CLAUDE_PROJECT_DIR");
        how.Environment.Remove("PSModulePath"); // each PowerShell finds its own
        if (me is not null)
        {
            // What "~" stands for, in Git Bash and in every PowerShell.
            how.Environment["HOME"] = how.Environment["USERPROFILE"] = me;
            if (OperatingSystem.IsWindows()) { how.Environment["HOMEDRIVE"] = me[..2]; how.Environment["HOMEPATH"] = me[2..]; }
        }
        using var p = System.Diagnostics.Process.Start(how)!;
        try { p.StandardInput.Write(input); p.StandardInput.Close(); } catch (IOException) { }
        var (text, errors) = (p.StandardOutput.ReadToEndAsync(), p.StandardError.ReadToEndAsync());
        if (!p.WaitForExit(60_000)) { p.Kill(true); throw new Failure($"{program} {string.Join(' ', arguments)} never ends"); }
        return (p.ExitCode, text.Result + errors.Result);
    }
    /// <summary>The way Claude Code starts a hook with "args": no shell.</summary>
    (int, string) Hook(string name, string input) => Run((string)Read($"hooks/{name}/0/hooks/0/command")!, [.. Read($"hooks/{name}/0/hooks/0/args").AsArray().Select(a => (string)a!)], input);
    (int, string) Shell(string line, string input) => Run(Bash, ["-c", line], input, home);

    void HelperLeavesNoTrace()
    {
        const string mine = """
            {
              "zebra": 1.50,
              "hooks": {
                "Stop": [
                  {
                    "hooks": [
                      {
                        "type": "command",
                        "command": "say 'done' && echo ü \u00fc 🍪 <b>"
                      }
                    ]
                  }
                ],
                "PreCompact": []
              },
              "statusLine": {
                "type": "command",
                "command": "npx -y ccstatusline@latest | cat",
                "padding": 2
              },
              "käse \"x\"": {},
              "apple": 1e3
            }

            """;
        var lines = mine.Replace("\r\n", "\n");
        foreach (var start in new[] { lines, lines.Replace("  ", "\t"), lines.Replace("\n", "\r\n"), "\ufeff" + lines, lines.Replace("npx -y ccstatusline@latest | cat", "a=1; echo $a"), "{}", "{\n  \"model\": \"opus\"\n}" })
        {
            File.WriteAllText(ClaudeSettings, start);
            var bytes = File.ReadAllBytes(ClaudeSettings);
            if (!OperatingSystem.IsWindows()) File.SetUnixFileMode(ClaudeSettings, (UnixFileMode)0b110_100_000);
            Check.No(Helper().IsOn);
            Helper().Add(Built);
            Check.Yes(Helper().IsOn); Check.No(Helper().Heard);
            Check.Same(Helper().NoLimits, start.Contains("a=1"));
            var once = File.ReadAllText(ClaudeSettings);
            Check.Same(once.Contains('\n') && once.Replace("\r\n", "").Contains('\n'), !start.Contains("\r\n"));
            Helper().Add(Built);
            Check.Same(File.ReadAllText(ClaudeSettings), once); // adding twice changes nothing
            Helper().Remove();
            Check.SameAll(File.ReadAllBytes(ClaudeSettings), bytes);
            Check.No(Helper().IsOn); Check.No(Directory.Exists(At("own")));
            Check.SameAll(Directory.GetFiles(At("claude")), [ClaudeSettings]);
            if (!OperatingSystem.IsWindows()) Check.Same((int)File.GetUnixFileMode(ClaudeSettings), 0b110_100_000);
        }
    }

    void HelperRefuses()
    {
        static Helper.Trouble? Why(Action act) { try { act(); return null; } catch (Helper.Problem p) { return p.What; } }
        foreach (var odd in new[] { "{ // a comment\n}", "[]", "{\"hooks\": []}", "{\"hooks\": {\"Stop\": \"x\"}}", "{\"a\": 1, \"a\": 2}", "{\"a\":", "null" })
        {
            File.WriteAllText(ClaudeSettings, odd);
            Check.Same(Why(() => Helper().Add(Built)), Blobkin.Core.Helper.Trouble.Settings);
            Check.Same(File.ReadAllText(ClaudeSettings), odd); Check.No(Directory.Exists(At("own")));
        }
        byte[] broken = [(byte)'{', (byte)'"', 0xff, (byte)'"', (byte)':', (byte)'1', (byte)'}'];
        File.WriteAllBytes(ClaudeSettings, broken);
        Check.Same(Why(() => Helper().Add(Built)), Blobkin.Core.Helper.Trouble.Settings);
        Check.SameAll(File.ReadAllBytes(ClaudeSettings), broken);
        File.WriteAllText(ClaudeSettings, "{}");
        Check.Same(Why(() => Helper().Add(At("nowhere"))), Blobkin.Core.Helper.Trouble.Missing);
        Check.Same(File.ReadAllText(ClaudeSettings), "{}");
        // Blobkin's own settings survive when the helper goes.
        new Settings(At("own/settings.json")).Name = "Mochi";
        Helper().Add(Built); Helper().Remove();
        Check.SameAll(Directory.GetFileSystemEntries(At("own")).Select(Path.GetFileName), ["settings.json"]);
    }

    void HelperFollowsLinks()
    {
        Helper().Add(Built); // no settings file yet
        Check.Yes(Helper().IsOn);
        if (OperatingSystem.IsWindows()) return; // links need special rights there
        File.Move(ClaudeSettings, At("dotfiles.json"));
        File.CreateSymbolicLink(ClaudeSettings, At("dotfiles.json"));
        Helper().Remove();
        Check.Same(File.ReadAllText(At("dotfiles.json")), "{}\n");
        Check.Same(new FileInfo(ClaudeSettings).LinkTarget, At("dotfiles.json"));
    }

    void HelperWritesOnlyNames()
    {
        File.WriteAllText(ClaudeSettings, """{"statusLine": {"type": "command", "command": "tr -d ' '"}}""");
        var e = Engine();
        Check.Same(e.Collect().Sessions.Count, 0);
        Helper().Add(Built);
        const string input = """{"hook_event_name":"PermissionRequest","session_id":"s9","cwd":"/secret/place/shop","tool_name":"Bash","tool_input":{"command":"private words"},"prompt":"private words","transcript_path":"/secret/x"}""";
        Check.Same(Hook("PermissionRequest", input), (0, ""));
        var note = File.ReadAllText(Directory.GetFiles(At("own/events")).Single());
        Check.No(note.Contains("private")); Check.No(note.Contains("secret")); Check.Yes(Helper().Heard);
        // The same engine hears it, although the helper came later.
        Check.SameAll(e.Collect().Sessions.Select(s => (s.Detail, s.Project)), [("Wants to run a command", "shop")]);

        const string line = """{"session_id":"s9","cwd":"/x/käse 🍪","model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":5},"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":4000000000}}}""";
        var (code, text) = Shell(Line, line);
        if (code != 0) throw new Failure($"{Bash} -c {Line} ended with {code}: {text}");
        Check.Yes(text.All(c => c < 128));
        Check.Same((string)JsonNode.Parse(text)!["cwd"]!, "/x/käse🍪"); // their own line gets the same input
        Check.Same(e.Collect().Limits.First().Used, 42);
        Check.No(File.ReadAllText(Directory.GetFiles(At("own/status")).Single()).Contains("se"  + "\""));

        // Rubbish in: still quiet.
        foreach (var rubbish in new[] { "not json", "", "[]", "{\"hook_event_name\":5}" }) Check.Same(Hook("Stop", rubbish), (0, ""));
        Check.Same(Shell(Line, "not json"), (0, "notjson"));
        // An old Claude Code that does not know "args" starts it without any.
        Check.Same(Run((string)Read("hooks/Stop/0/hooks/0/command")!, [], """{"hook_event_name":"Stop","session_id":"s9"}"""), (0, ""));
        Check.Same(e.Collect().Sessions.Single().State, State.Finished);
        // Taken out: nothing is left of its sessions.
        Helper().Remove();
        Check.Same(e.Collect().Sessions.Count, 0);
        Helper().Add(Built);
        File.WriteAllText(ClaudeSettings, File.ReadAllText(ClaudeSettings).Replace(" pass | tr -d ' '", " status"));
        Check.Same(Shell(Line, line), (0, "Opus | 5h 42%\n"));
        Helper().Remove();
        Check.Same(File.ReadAllText(ClaudeSettings).Contains("statusLine"), false);
    }

    /// <summary>A status line of someone's own goes on working and Blobkin gets the limits, whichever shell Claude Code uses, also with a space in the person's name.</summary>
    void StatusLineInEveryShell()
    {
        const string input = """{"session_id":"s9","cwd":"/x/käse 🍪","model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":5},"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":4000000000}}}""";
        var me = Path.Combine(home, "Jo Ann");
        var script = Names.Slashes(Path.Combine(me, "line.ps1"));
        Directory.CreateDirectory(me);
        File.WriteAllText(script, "$i = [Console]::In.ReadToEnd() | ConvertFrom-Json\n'mine: ' + $i.model.display_name + ' ' + $i.cwd.Length\n");
        var places = new Places(k => k == "CLAUDE_CONFIG_DIR" ? At("claude") : k == "COCKPIT_HOME" ? At("helper") : k == "BLOBKIN_HOME" ? Path.Combine(me, "AppData", "Local", "Blobkin") : null, me);
        var status = Path.Combine(places.Own, "status");

        void Try(string shell, string[] how, string mine, string want)
        {
            foreach (var shared in new[] { true, false })
            {
                File.WriteAllText(ClaudeSettings, shared ? new JsonObject { ["statusLine"] = new JsonObject { ["type"] = "command", ["command"] = mine } }.ToJsonString() : "{}");
                var helper = new Helper(places, me);
                helper.Add(Built);
                Check.Yes(Line.StartsWith("~/AppData/Local/Blobkin/bin/blobkin-helper"));
                var (code, text) = Run(shell, [.. how, Line], input, me);
                var saved = Directory.GetFiles(status) is [var one] ? File.ReadAllText(one) : "nothing";
                if (code != 0 || text.Trim() != (shared ? want : "Opus | 5h 42%") || !saved.Contains("42")) throw new Failure($"{shell} {string.Join(' ', how)} {Line}\n        ended with {code}: {text.Trim()}\n        saved: {saved}");
                helper.Remove();
                Check.No(Directory.Exists(places.Own));
            }
        }
        Try(Bash, ["-c"], "tr -d ' ' | tr -cd 'a-zO' | cut -c1-9", "sessionid");
        if (!OperatingSystem.IsWindows()) return;
        // People without Git Bash get PowerShell. How exactly Claude Code starts it is not written down anywhere, this is the usual way.
        var old = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
        List<string> shells = [old];
        if ((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';').Select(d => Path.Combine(d, "pwsh.exe")).FirstOrDefault(File.Exists) is { } fresh) shells.Add(fresh);
        List<string> wrong = [];
        foreach (var shell in shells)
            try { Try(shell, ["-NoProfile", "-NonInteractive", "-Command"], $"powershell -NoProfile -ExecutionPolicy Bypass -File \"{script}\"", "mine: Opus 10"); Console.WriteLine($"        works in {shell}"); }
            catch (Failure e) { wrong.Add(e.Message); }
        if (wrong.Count > 0) throw new Failure(string.Join("\n        ", wrong));
    }

    void HelperAndCockpit()
    {
        const string c = "\"/opt/node\" \"/Users/me/.ai-cockpit/bin/statusline.mjs\"";
        File.WriteAllText(ClaudeSettings, new JsonObject { ["statusLine"] = new JsonObject { ["type"] = "command", ["command"] = c } }.ToJsonString());
        Helper().Add(Built);
        Check.Same(Line, c); Check.No(Helper().NoLimits);
    }

    void HelperUpdates()
    {
        File.WriteAllText(At("new"), "new version");
        Helper().Update(At("new"));
        Check.No(Directory.Exists(At("own"))); // never without being asked
        Helper().Add(Built);
        var program = Path.Combine(At("own/bin"), Blobkin.Core.Helper.File);
        using (var busy = new System.Diagnostics.Process { StartInfo = new(program, ["hook"]) { RedirectStandardInput = true } })
        {
            busy.Start(); Thread.Sleep(200);
            Helper().Update(At("nowhere")); Check.Yes(new FileInfo(program).Length > 1000);
            Helper().Update(At("new"));
            Check.Same(File.ReadAllText(program), "new version");
            busy.StandardInput.Write("""{"hook_event_name":"Stop","session_id":"s1"}"""); busy.StandardInput.Close(); busy.WaitForExit();
            Check.Same(busy.ExitCode, 0);
        }
        Check.Yes(Helper().IsOn);
        Helper().Update(At("new"));
        Check.Yes(Directory.GetFiles(At("own/bin")).Length <= 2);
    }

    void StatusLineAndOldNotes()
    {
        var n = new Notes(At("own"));
        ReadOnlyMemory<byte> Say(int api) => Encoding.UTF8.GetBytes("{\"session_id\":\"a/../s1\",\"model\":{\"display_name\":\"Opus\"},\"context_window\":{\"used_percentage\":12.4},\"cost\":{\"total_api_duration_ms\":" + api + "},\"rate_limits\":{\"five_hour\":{\"used_percentage\":6}}}");
        JsonNode Saved() => JsonNode.Parse(File.ReadAllText(Directory.GetFiles(n.Limits).Single()))!;
        Check.Same(n.Status(Say(1), T0), "Opus | context 12% | 5h 6%");
        n.Status(Say(1), T0 + Minute);
        Check.Same((double)Saved()["t"]!, T0); // a redraw is not a new reading
        n.Status(Say(2), T0 + Minute);
        Check.Same((double)Saved()["t"]!, T0 + Minute);
        var stop = Encoding.UTF8.GetBytes("""{"hook_event_name":"Stop","session_id":"s1"}""");
        n.Event(stop, null, T0);
        File.SetLastWriteTimeUtc(Directory.GetFiles(n.Events).Single(), DateTime.UnixEpoch.AddMilliseconds(T0));
        n.Event(stop, null, T0 + 5 * Day);
        Check.Same(Directory.GetFiles(n.Events).Length, 1);
    }

    void ManyWriters()
    {
        var input = Encoding.UTF8.GetBytes($$"""{"hook_event_name":"Stop","session_id":"{{new string('x', 3000)}}"}""");
        var all = Enumerable.Range(0, 8).Select(_ => new Thread(() => { for (var i = 0; i < 25; i++) new Notes(At("own")).Event(input, null, T0); })).ToList();
        all.ForEach(t => t.Start()); all.ForEach(t => t.Join());
        var lines = File.ReadAllLines(Directory.GetFiles(At("own/events")).Single());
        Check.Same(lines.Length, 200);
        Check.Yes(lines.All(l => l == lines[0]));
    }

    void OneLineForBothShells()
    {
        string? W(string program, string home) => Blobkin.Core.Helper.Word(program, home);
        Check.Same(W(@"C:\Users\ann\AppData\Local\Blobkin\bin\blobkin-helper.exe", @"C:\Users\ann"), "C:/Users/ann/AppData/Local/Blobkin/bin/blobkin-helper.exe");
        Check.Same(W(@"C:\Users\Jo O'Neil\AppData\Local\Blobkin\bin\blobkin-helper.exe", @"C:\Users\Jo O'Neil"), "~/AppData/Local/Blobkin/bin/blobkin-helper.exe");
        Check.Same(W(@"D:\My things\blobkin-helper.exe", @"C:\Users\ann"), null);
        foreach (var yes in new[] { "npx -y ccstatusline@latest", "~/.claude/statusline.sh", "powershell -NoProfile -File C:/Users/u/.claude/statusline.ps1", "bash -c 'a; b && c'", "jq -r .model | cat", "\"C:/x y/a.exe\" b" })
            Check.Yes(Blobkin.Core.Helper.Shareable(yes));
        foreach (var no in new[] { "", "a; b", "a && b", "a || b", "$input | b", "& 'x'", "a > b", "$(a)", "echo `a`", "a\nb", "{ a; }", "if ($x) { y }", "echo 'a", "[Console]::In" })
            Check.No(Blobkin.Core.Helper.Shareable(no));
    }
}
