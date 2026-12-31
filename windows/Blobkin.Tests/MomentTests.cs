using System.Text;
using Blobkin.Core;
using static Blobkin.Core.Time;

namespace Blobkin.Tests;

/// <summary>Workouts, free time, stickers, weather, surprises and moving about. Follows Tests/BlobkinCoreTests, test by test.
/// Times are milliseconds here, and on the screen y grows downwards.</summary>
sealed partial class CoreTests
{
    static ReadOnlyMemory<byte> Raw(string s) => Encoding.UTF8.GetBytes(s);

    void WeatherAnswers()
    {
        var found = OpenMeteo.Cities(Raw("""{"results":[{"name":"London","latitude":51.50853,"longitude":-0.12574,"country":"United Kingdom","admin1":"England"},{"name":"Singapore","latitude":1.29,"longitude":103.85,"country":"Singapore"},{"name":"Singapore","latitude":1.3,"longitude":103.8,"country":"Singapore"}]}"""))!;
        Check.SameAll(found, [new City("London", "England, United Kingdom", 51.51, -0.13), new City("Singapore", "", 1.29, 103.85)]);
        Check.Same(OpenMeteo.Cities(Raw("""{"generationtime_ms":0.1}"""))!.Count, 0);
        Check.Same(OpenMeteo.Cities(Raw("<html>")), null);
        Check.Yes(OpenMeteo.SearchUrl("São Paulo & co").Contains("name=S%C3%A3o%20Paulo%20%26%20co"));
        Check.Yes(OpenMeteo.WeatherUrl(found[0]).Contains("latitude=51.51&longitude=-0.13"));
        var w = OpenMeteo.Weather(Raw("""{"current":{"temperature_2m":11.3,"weather_code":61,"is_day":0}}"""), 0)!;
        Check.Same(w, new Weather(WeatherKind.Rain, 11.3, false, 0) { Strength = 0.3 });
        Check.Same((w.Words(false), w.Words(true)), ("11°, bring an umbrella", "52°, bring an umbrella"));
        var full = OpenMeteo.Weather(Raw("""{"current":{"temperature_2m":20.4,"apparent_temperature":21.3,"weather_code":3,"is_day":1},"daily":{"temperature_2m_max":[20.5],"temperature_2m_min":[15.1],"precipitation_probability_max":[4]}}"""), 0)!;
        Check.Same((full.More(false), w.More(false)), ("Feels like 21°, today 15° to 21°, rain 4%", ""));
        Check.Same(OpenMeteo.Air(Raw("""{"current":{"us_aqi":96}}"""), 0), new Air(96, 0));
        Check.Same(OpenMeteo.Air(Raw("""{"current":{"us_aqi":null}}"""), 0), null);
        Check.SameAll(new[] { 0, 50, 51, 100, 101, 150, 151, 200, 201, 300, 301, 500 }.Select(n => new Air(n, 0).Level), [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5]);
        Check.Same(new Weather(WeatherKind.Sun, 30, true, 0) { Air = new(151, 0) }.Words(false), "30°, wear a mask");
        Check.Same(OpenMeteo.Weather(Raw("""{"error":true}"""), 0), null);
        Check.SameAll(new[] { 0, 3, 45, 65, 75, 82, 86, 95 }.Select(OpenMeteo.Kind), [WeatherKind.Sun, WeatherKind.Cloud, WeatherKind.Fog, WeatherKind.Rain, WeatherKind.Snow, WeatherKind.Rain, WeatherKind.Snow, WeatherKind.Storm]);
        // The city stays, and a damaged one does not.
        Check.Same(City.Load(found[0].Save()), found[0]);
        foreach (var bad in new[] { null, "", "x", "{}", """{"name":"A","lat":91,"lon":0}""" }) Check.Same(City.Load(bad), null);
    }

    void SceneryFollowsTheWeather()
    {
        var hanoi = OpenMeteo.Weather(Raw("""{"current":{"temperature_2m":20.5,"apparent_temperature":21.7,"relative_humidity_2m":72,"weather_code":3,"cloud_cover":100,"wind_speed_10m":4.0,"is_day":1}}"""), 0)!;
        Check.Same((hanoi.AirWords(false), hanoi.Words(false)), ("Humidity 72%, wind 4 km/h", "21°, cloudy"));
        var s = Scenery.Of(hanoi);
        Check.Same((s.Gray, s.Mist, s.Wind), (1.0, 0.0, 0.0));
        static Weather W(WeatherKind k, double feels = 20, double humidity = 50, double? cover = null, double wind = 5, int aqi = 20) =>
            new(k, feels, true, 0) { Feels = feels, Humidity = humidity, Cover = cover, Wind = wind, Air = new(aqi, 0) };
        const WeatherKind sun = WeatherKind.Sun, cloud = WeatherKind.Cloud, fog = WeatherKind.Fog;
        Check.Same((Scenery.Of(W(sun)).Gray, Scenery.Of(W(cloud)).Gray), (0.0, 1.0)); // no cloud cover reported
        Check.Yes(Scenery.Of(W(cloud, cover: 50)).Gray < 0.4); Check.Yes(Scenery.Of(W(WeatherKind.Rain, cover: 20)).Gray >= 0.8);
        Check.Yes(Scenery.Of(W(cloud, humidity: 95)).Mist > 0.4); Check.Same(Scenery.Of(W(fog)).Mist, 1);
        Check.Same((Scenery.Of(W(sun, 40)).Heat, Scenery.Of(W(sun, 20)).Heat, Scenery.Of(W(sun, 20)).Cold, Scenery.Of(W(sun, -5)).Cold), (1.0, 0.0, 0.0, 1.0));
        Check.Same((Scenery.Of(W(sun, aqi: 250)).Smog, Scenery.Of(W(sun, wind: 60)).Wind), (1.0, 1.0));
        Check.SameAll(new[] { W(fog), W(cloud, cover: 50), W(cloud, wind: 40), W(sun, 36), W(sun, 2), W(cloud, humidity: 95), W(WeatherKind.Storm), W(fog, aqi: 170) }.Select(w => w.Words(false).Split(", ")[1]),
            ["foggy", "partly cloudy", "hold your hat", "very hot", "scarf weather", "gray and damp", "thunderstorm", "wear a mask"]);
        // What Pip puts on.
        Check.Same(Clothes.For(null), null);
        Check.Same(Clothes.For(W(sun)), new(false, false, true, false));
        Check.Same(Clothes.For(W(WeatherKind.Rain, 3, aqi: 180)), new(true, true, false, true));
    }

    void WeatherInSmalltalk()
    {
        const double now = 1_700_000_000_000;
        var sky = new Weather(WeatherKind.Sun, 18, true, 0) { Rain = 60 };
        List<Fact> Tell(Session[] all) => Smalltalk.Facts(new(now, all, [new(Provider.Claude, "5 hours", 42, now + Hour, 5 * Hour, now)], [], [], [Provider.Claude]), now, _ => "15:40", sky);
        // On a calm day the weather comes first, otherwise last.
        Check.SameAll(Tell([]).Select(f => f.Text), ["18°, sunny. Rain today: 60%", "6 cookies left, more at 15:40"]);
        Check.Same(Tell([new("a", Provider.Claude, "a", State.Working, "Thinking", now, now)])[^1].Text, "18°, sunny. Rain today: 60%");
        sky = sky with { Kind = WeatherKind.Rain }; Check.Same(Tell([])[0].Text, "18°, bring an umbrella");
    }

    void FocusTimers()
    {
        const double start = 1_700_000_000_000;
        var t = FocusTimer.From(25, start);
        Check.SameAll(new[] { 0, 1, 60, 1439, 1441, 1499 }.Select(s => t.Left(start + s * 1000.0)), [25, 25, 24, 2, 1, 1]);
        Check.SameAll(new[] { 0, 1, 60, 1499 }.Select(s => t.NextChange(start + s * 1000.0)), [60_000, 59_000, 60_000, 1000]);
        Check.SameAll(new[] { 1499, 1500, 2099, 2100 }.Select(s => t.At(start + s * 1000.0)), [FocusTimer.Phase.Running, FocusTimer.Phase.Finished, FocusTimer.Phase.Finished, FocusTimer.Phase.Missed]);
        Check.Same(t.Left(start + 5_000_000), 0);
        // Focus comes after a question and before everything else.
        static Session S(string n, State state) => new(n, Provider.Claude, n, state, "Working", start, start);
        var f = Smalltalk.Facts(new(start, [S("a", State.Finished), S("b", State.Needs)], [], [], [], []), start, _ => "", focus: 18);
        Check.SameAll(f.Select(x => x.Title), ["b", "Focusing", "a"]);
        Check.Same(f[1].Text, "18 min left");
    }

    void SpecialDays()
    {
        static double D(string s) => Millis(s + "T12:00:00Z")!.Value;
        static SpecialDay? On(string s, string? born = null) => SpecialDay.On(D(s), born is null ? null : D(born), TimeZoneInfo.Utc);
        static Special? Kind(string s) => On(s)?.Kind;
        Check.SameAll(new[] { "2026-12-23", "2026-12-24", "2026-12-26", "2026-12-27", "2026-12-31", "2027-01-01", "2027-02-14", "2026-10-31" }.Select(Kind),
            [null, Special.Christmas, Special.Christmas, null, Special.NewYearsEve, Special.NewYear, Special.Valentine, Special.Halloween]);
        const Special lunar = Special.LunarNewYear;
        Check.SameAll(new[] { "2025-01-28", "2025-01-29", "2025-01-31", "2025-02-01", "2026-02-17", "2027-02-06" }.Select(Kind), [null, lunar, lunar, null, lunar, lunar]);
        Check.Same(On("2027-12-25", "2026-12-25"), new SpecialDay(Special.Birthday, 1)); // before Christmas
        Check.Same(On("2026-06-10", "2026-06-10"), null);
        Check.Same(On("2025-02-28", "2024-02-29"), new SpecialDay(Special.Birthday, 1));
        Check.Same(On("2028-02-29", "2024-02-29"), new SpecialDay(Special.Birthday, 4));
        Check.Same(On("2026-04-10", "2026-01-01"), new SpecialDay(Special.HundredDays));
        // The day changes at midnight where the computer is.
        var east = TimeZoneInfo.CreateCustomTimeZone("east", TimeSpan.FromHours(7), null, null);
        Check.Same(SpecialDay.On(Millis("2026-12-23T20:00:00Z")!.Value, null, east)?.Kind, Special.Christmas);
        // Far away dates are no reason to stop working.
        Check.Same(SpecialDay.On(Millis("0001-06-01T00:00:00Z")!.Value, null, TimeZoneInfo.Utc), null);
        Check.Same(SpecialDay.On(Millis("2150-06-01T00:00:00Z")!.Value, null, TimeZoneInfo.Utc), null);
    }

    void Dizzy()
    {
        static int[] Run(IEnumerable<double> gaps)
        {
            var s = new Spin(); double at = 1_700_000_000_000; var spun = new List<int>();
            foreach (var (i, g) in gaps.Index()) { at += g; if (s.Click(at)) spun.Add(i + 1); }
            return [.. spun];
        }
        Check.SameAll(Run(Enumerable.Repeat(300.0, 16)), [8, 16]);
        Check.SameAll(Run(Enumerable.Repeat(1500.0, 30)), []);
        Check.SameAll(Run([300, 300, 300, 300, 300, 300, 2000, 300, 300]), []);
    }

    void TummyFills()
    {
        const double t = 1_700_000_000_000;
        var tummy = new Tummy();
        Check.SameAll(new[] { 0, 10, 20, 30, 599, 600, 601, 610 }.Select(s => tummy.Offer(t + s * 1000.0)), [1, 2, 3, null, null, 4, null, 5]);
        Check.Same(tummy.Offer(t - 5_000_000), 6); // the clock was set back
    }

    void Shaking()
    {
        static bool Run(double[] xs, double every = 50, bool on = true) { var k = new Shake(); return xs.Index().Any(p => k.Move(p.Item, on, p.Index * every)); }
        double[] wiggle = [0, 40, 0, 40, 0, 40, 0];
        Check.Yes(Run(wiggle));
        Check.No(Run(wiggle, every: 500)); // slowly
        Check.No(Run(wiggle, on: false)); // somewhere else
        Check.No(Run([0, 8, 0, 8, 0, 8, 0, 8, 0])); // a trembling hand
        Check.No(Run([0, 50, 100, 150, 100, 50, 0])); // there and back
    }

    void CornerAndEdge()
    {
        // The Mac's screen, upside down.
        Area screen = new(0, 0, 1440, 900), free = new(0, 30, 1440, 800), pip = new(1250, 639, 150, 171);
        (double, double) at = (1320, 750);
        // A window on the right half leaves the left side free, and the far corner wins.
        Check.Same(Shoo.Corner(pip, free, new Area(720, 30, 720, 800), at), (8.0, 38.0));
        // Only the bottom left is free.
        Check.Same(Shoo.Corner(pip, free, new Area(0, 30, 1440, 570), at), (8.0, 651.0));
        Check.Same(Shoo.Corner(pip, free, free, at), (8.0, 38.0)); // full size: farthest
        Check.Same(Shoo.Corner(pip, free, null, at), (8.0, 38.0));
        // The same on a screen with twice the pixels.
        Check.Same(Shoo.Corner(new(2500, 1278, 300, 342), new(0, 60, 2880, 1600), new Area(0, 60, 2880, 1140), (2640, 1500), 2), (16.0, 1302.0));
        Area right = new(1440, 0, 1920, 1080), left = new(-1920, 0, 1920, 1080);
        Check.Same(Shoo.Side(pip, screen, free, []), Edge.Right);
        Check.Same(Shoo.Side(pip, screen, free, [right]), Edge.Left);
        Check.Same(Shoo.Side(pip, screen, new(0, 30, 1360, 870), []), Edge.Left); // the taskbar is on the right
        Check.Same(Shoo.Side(pip, screen, free, [right, left]), null);
    }

    void Walking()
    {
        foreach (var (a, b) in new[] { ((1300.0, 80.0), (8.0, 690.0)), ((0.0, 0.0), (30.0, 0.0)), ((5.0, 700.0), (5.0, 10.0)) })
        {
            var w = new Walk(a, b);
            var all = Enumerable.Range(0, (int)(w.Seconds * 60) + 1).Select(i => w.At(i / 60.0)).ToList();
            Check.Same(w.At(0), new Stance(a.Item1, a.Item2));
            var end = w.At(w.Seconds); Check.Same((end.X, end.Y), b); Check.Near(end.Tall, 1);
            Check.Yes(w.Seconds < 2.8);
            // No jumps in place or shape between two pictures.
            foreach (var (p, q) in all.Zip(all.Skip(1)))
                Check.Yes(Math.Sqrt(Math.Pow(p.X - q.X, 2) + Math.Pow(p.Y - q.Y, 2)) < 32 && Math.Abs(p.Tall - q.Tall) < 0.06 && Math.Abs(p.Turn - q.Turn) < 5);
            // It hops up, and up is less.
            Check.Yes(all.Min(p => p.Y) < Math.Min(a.Item2, b.Item2));
        }
        Check.Near(Walk.Springy(0), 0); Check.Near(Walk.Springy(1), 1);
    }

    void Pushed()
    {
        Area screen = new(0, 0, 1440, 900), free = new(0, 30, 1440, 800);
        Check.SameAll(new[] { 10, 31, 40, 700, 1400, 1420, 1500 }.Select(x => Shoo.Pushed(x, screen, free, [])), [Edge.Left, Edge.Left, null, null, null, Edge.Right, Edge.Right]);
        Check.Same(Shoo.Pushed(1430, screen, free, [new(1440, 0, 1920, 1080)]), null);
    }

    void TidingsOnce()
    {
        var t = new Tidings();
        static Tidings.News Done(string s) => new(s);
        static Tidings.News Low(string s) => new(null, s);
        Check.Same(t.Next(["old"], null), null); // finished before Blobkin looked
        Check.Same(t.Next(["old", "a", "b"], "few"), Done("a"));
        Check.Same(t.Next(["old", "a", "b"], "few"), Done("b"));
        Check.Same(t.Next(["old", "a", "b"], "few"), Low("few"));
        Check.Same(t.Next(["old", "a", "b"], "few"), null);
        Check.Same(t.Next([], "out"), Low("out"));
        Check.Same(t.Next([], null), null); // refilled
        Check.Same(t.Next([], "few"), Low("few"));
        t.Know(["c"], "out");
        Check.Same(t.Next(["c"], "out"), null);
    }

    void AwayAndBack()
    {
        const double t = 1_800_000_000_000;
        var a = new Absence();
        double? Look(double idle, double after) => a.Look(idle * 1000, t + after * 1000);
        Check.Same(Look(3, 0), null); Check.Same(Look(200, 0), null); Check.Same(Look(2, 5), null);
        Check.Same(Look(400, 400), null); Check.Same(Look(800, 800), null);
        Check.Same(Look(1, 900), t); // since the last key, and only once
        Check.Same(Look(1, 901), null);
        a.Leave(t); a.Leave(t + 50_000); Check.Same(Look(5, 3600), t); // slept
        a.Leave(t); Check.Same(Look(5, 60), null); Check.Same(a.Since, null); // only a nap
        Check.SameAll(new[] { (1, 0), (0, 1), (0, 0), (2, 1), (1, 1), (3, 0), (0, 2) }.Select(x => Absence.Words(x.Item1, x.Item2)),
            [null, null, null, "2 are finished, 1 has a question.", "1 is finished, 1 has a question.", "3 are finished.", "2 have questions."]);
    }

    void Doors()
    {
        const string id = "f4571f99-c594-44ae-a616-4ec8dcad6ae2";
        static string? Link(string id, Place? p) => Doorway.Link(new(id, Provider.Claude, "p", State.Finished, "", T0, T0) { Place = p });
        Check.Same(Link(id, Place.CodexApp), "codex://threads/" + id);
        Check.Same(Link("/some/log.jsonl", Place.CodexApp), null); Check.Same(Link(id, Place.Terminal), null); Check.Same(Link(id, null), null);
        // How the Claude app keeps its sessions on Windows is not known, so there is no link.
        Check.Same(Link(id, Place.ClaudeApp), null);
    }

    // MARK: The gym

    void CoachPicks()
    {
        const double t = 1_800_000_000_000;
        static Session S(string id, string detail, State state = State.Working, double last = T0) => new(id, Provider.Claude, id, state, detail, T0, last);
        static Workout? Pick(string d) => new Coach().Pick([S("a", d)], t);
        Check.SameAll(new[] { "Running commands", "Editing files", "Searching", "Searching the web", "Reading files", "Thinking" }.Select(Pick), [Workout.Run, Workout.Lift, Workout.Bike, Workout.Bike, null, null]);
        var c = new Coach();
        Workout? After(double seconds, params Session[] all) => c.Pick(all, t + seconds * 1000);
        Check.Same(After(0), null); Check.Same(After(0, S("a", "Editing files", State.Finished)), null);
        Check.Same(After(0, S("a", "Editing files")), Workout.Lift);
        Check.Same(After(29, S("a", "Running commands")), Workout.Lift); Check.Same(After(31, S("a", "Running commands")), Workout.Run);
        Check.Same(After(40, S("a", "Reading files")), Workout.Run); Check.Same(After(70, S("a", "Reading files")), null); Check.Same(After(80, S("a", "Editing files")), null);
        // The session that moved last decides, and a pause starts afresh.
        c = new(); Check.Same(After(0, S("a", "Editing files"), S("b", "Searching", last: T0 + 1)), Workout.Bike);
        Check.Same(After(1), null); Check.Same(After(2, S("a", "Editing files")), Workout.Lift);
        // Codex only says "Working": all three come up over time, one for five minutes.
        Check.Same(Enumerable.Range(0, 3).Select(i => new Coach().Pick([S("x", "Working")], t + i * 300_000.0)).Distinct().Count(), 3);
    }

    static Session Long(string id, double end, double? took = 10 * Minute, State state = State.Finished) => new(id, Provider.Codex, id, state, "", end, end) { Took = took };
    static double Noon => StartOfDay(T0) + 12 * Hour;

    void MuscleGrowsAndGoes()
    {
        var noon = Noon;
        var m = new Muscle();
        m.Train([Long("a", noon, 9 * Minute), Long("b", noon, null), Long("c", noon, state: State.Working), Long("d", noon - Hour)], noon - Minute, noon);
        Check.Same((m.Workouts, m.Missing), (0, 3));
        m.Train([Long("a", noon)], 0, noon); m.Train([Long("a", noon)], 0, noon + 1); m.Train([Long("a", noon + 900)], 0, noon + 1000);
        Check.Same(m.Workouts, 1); // the same end, told twice
        m.Train([Long("a", noon + 11 * Minute)], 0, noon + 12 * Minute); Check.Same((m.Workouts, m.News), (2, null));
        // Three a day. The ones after that do not come back tomorrow.
        var many = new[] { "e", "f", "g" }.Select(x => Long(x, noon + Hour)).ToList();
        m.Train(many, 0, noon + 2 * Hour);
        Check.Same((m.Workouts, m.Today(noon + 2 * Hour), m.Build, m.News), (3, 3, Build.Toned, Build.Toned));
        m.Show(); Check.Same(m.News, null);
        Check.Same(m.Today(noon + Day), 0); m.Train(many, 0, noon + Day); Check.Same(m.Workouts, 3);
        m.Train([Long("h", noon + Day)], 0, noon + Day); Check.Same((m.Workouts, m.Today(noon + Day)), (4, 1));
        // It survives a restart.
        Check.Same(Muscle.Load(m.Save()).Save(), m.Save()); Check.Same(Muscle.Load(m.Save()).Workouts, 4);
        // Today and the day after a workout are free. Then every whole day off costs one, once.
        foreach (var (after, left) in new[] { (1.0, 4), (1.4, 4), (2, 4), (3, 3), (3.4, 3), (5, 1), (40, 0) }) { m.Train([], 0, noon + after * Day); Check.Same((after, m.Workouts), (after, left)); }
        Check.Same((m.Build, m.Shown), (Build.Soft, Build.Soft));
        // A long break before a workout is paid first, and the build it reaches again is news again.
        var b = new Muscle(4);
        b.Train([Long("p", noon)], 0, noon); Check.Same(b.Workouts, 5);
        b.Train([Long("q", noon + 4 * Day)], 0, noon + 4 * Day); Check.Same((b.Workouts, b.News), (3, Build.Toned));
        // Finished yesterday, heard of today: yesterday was no day off.
        b.Train([Long("r", noon + 5 * Day)], 0, noon + 6 * Day); Check.Same((b.Workouts, b.Today(noon + 6 * Day)), (4, 0));
        // Without some fields, or damaged.
        Check.Same(Muscle.Load("""{"day":1,"shown":0,"count":1,"seen":{},"workouts":1}""").Workouts, 1);
        foreach (var bad in new[] { null, "", "[]", "{", """{"workouts":-5,"shown":99}""" }) Check.Same(Muscle.Load(bad).Workouts, 0);
        Check.SameAll(new[] { 0, 2, 3, 9, 10, 24, 25, 900 }.Select(Builds.After), [Build.Soft, Build.Soft, Build.Toned, Build.Toned, Build.Strong, Build.Strong, Build.Mighty, Build.Mighty]);
        Check.Same(new Muscle(25).Missing, null);
    }

    void MuscleAtStake()
    {
        var noon = Noon;
        var m = new Muscle(2);
        Check.Same(m.Risk(noon), null); // two or one, still soft
        m.Train([Long("a", noon)], 0, noon); m.Show(); Check.Same(m.Build, Build.Toned);
        Check.Same((m.Risk(noon + Hour), m.Risk(noon + Day), m.Loss), (null, Build.Soft, null));
        m.Train([], 0, noon + 2 * Day);
        Check.Same((m.Build, m.Loss), (Build.Soft, Build.Soft));
        // It survives a restart and is told once.
        m = Muscle.Load(m.Save()); Check.Same(m.Loss, Build.Soft);
        m.Show(); Check.Same(m.Loss, null);
        m.Train([], 0, noon + 3 * Day); Check.Same(m.Loss, null); // weaker, but the same build
        // Back again before Pip could complain: only the good news.
        var b = new Muscle(2);
        b.Train([Long("a", noon)], 0, noon); b.Show(); b.Train([], 0, noon + 2 * Day); Check.Yes(b.Loss is not null);
        b.Train([Long("b", noon + 2 * Day)], 0, noon + 2 * Day); Check.Same((b.Loss, b.News), (null, Build.Toned)); b.Show(); Check.Same(b.Loss, null);
        Check.Same((new Muscle(10).Risk(noon), new Muscle(11).Risk(noon), new Muscle().Risk(noon)), (Build.Toned, null, null));
    }

    // MARK: The album

    void StickersFromLookingAround()
    {
        Check.Same((Stickers.All.Length, Stickers.Groups.Length * 8), (32, 32));
        Check.Same(Stickers.All.Select(s => s.Title()).Distinct().Count(), 32);
        Check.Same((Sticker.Boop.Title(), Sticker.DayOff.Title(), Sticker.Year.Title(), Sticker.DayOff.Id()), ("Boop!", "Day off", "One year", "dayOff"));
        static Session S(string id, State state, double at = T0 + Hour, double? took = null) => new(id, Provider.Claude, id, state, "", at, at) { Took = took };
        (double, double) one = (1, 0), other = (0, 1), none = (0, 0);
        void Look(Sticker[] want, Session[]? all = null, (double, double)[]? week = null, int days = 1, Func<Stickers.Look, Stickers.Look>? change = null, [System.Runtime.CompilerServices.CallerLineNumber] int line = 0)
        {
            var w = (week ?? [.. Enumerable.Repeat(one, 7)]).Select(d => new DayTokens(0, d.Item1, d.Item2)).ToList();
            var x = new Stickers.Look(new(T0 + 2 * Hour, all ?? [], [], w, [], []), days, T0);
            Check.SameAll(Stickers.Seen(change is null ? x : change(x)).Where(s => s != Sticker.Hello).Order(), [.. want.Order()], line);
        }
        Look([]); Look([], week: []);
        // Work from before the first day does not count.
        Look([], [S("a", State.Finished, T0 - 1, 2 * Hour)]);
        Look([Sticker.Done], [S("a", State.Finished, took: 59 * Minute)]); Look([Sticker.Done, Sticker.Long], [S("a", State.Finished, took: Hour)]);
        Look([], [S("a", State.Working), S("b", State.Working), S("c", State.Needs)]); Look([Sticker.Trio], [S("a", State.Working), S("b", State.Working), S("c", State.Working)]);
        // Both today, not one today and one yesterday.
        Look([], week: [one, one, one, one, one, other, one]); Look([Sticker.Both], week: [one, one, one, one, one, one, (1, 1)]);
        // A day off is yesterday, between days of work, and after we met. Today is not over yet.
        Look([Sticker.DayOff], week: [one, one, one, one, one, none, none], days: 3); Look([], week: [one, one, one, one, one, one, none], days: 3);
        Look([], week: [one, one, one, one, one, none, one], days: 2); Look([], week: [.. Enumerable.Repeat(none, 7)], days: 5);
        Look([], days: 6); Look([Sticker.Week], days: 7); Look([Sticker.Week, Sticker.Month, Sticker.Hundred], days: 100); Look([Sticker.Week, Sticker.Month, Sticker.Hundred, Sticker.Year], days: 366);
        Look([Sticker.Focus], change: x => x with { Focused = 25 }); Look([Sticker.Focus, Sticker.Deep], change: x => x with { Focused = 50 });
        foreach (var (w, s) in new[] { (Workout.Run, Sticker.Run), (Workout.Lift, Sticker.Lift), (Workout.Bike, Sticker.Bike) }) Look([s], change: x => x with { Training = w });
        Look([Sticker.Sweat], change: x => x with { Muscle = new(1) }); Look([Sticker.Sweat, Sticker.Toned, Sticker.Strong], change: x => x with { Muscle = new(10) });
        Look([Sticker.Sweat, Sticker.Toned, Sticker.Strong, Sticker.Mighty], change: x => x with { Muscle = new(25) });
        var three = new Muscle(); three.Train(new[] { "x", "y", "z" }.Select(i => S(i, State.Finished, took: Hour)), 0, T0 + 2 * Hour);
        Look([Sticker.Sweat, Sticker.Three, Sticker.Toned], change: x => x with { Muscle = three });
        Look([], change: x => x with { Friends = 2 }); Look([Sticker.Friends, Sticker.Rain, Sticker.Hat, Sticker.Holiday], change: x => x with { Friends = 3, Wet = true, Hat = true, Holiday = true });
    }

    void AnsweredQuestions()
    {
        var q = new Questions();
        static Session S(string id, State state, bool limit = false) => new(id, Provider.Claude, id, state, "", T0, T0) { LimitReached = limit };
        bool A(params Session[] all) => q.Answered(all);
        Check.No(A(S("a", State.Working))); Check.No(A(S("a", State.Needs))); Check.No(A(S("a", State.Needs), S("b", State.Working)));
        Check.Yes(A(S("a", State.Working))); Check.No(A(S("a", State.Working)));
        Check.No(A(S("a", State.Needs))); Check.No(A(S("a", State.Idle))); // interrupted
        Check.No(A(S("a", State.Needs, true))); Check.No(A(S("a", State.Working))); // a refill, not an answer
        Check.No(A(S("a", State.Needs))); Check.No(A()); // closed
    }

    void Album()
    {
        const double t = 1_800_000_000_000;
        var c = new Collection();
        Check.Same((c.News, c.Latest), (null, null));
        Check.Yes(c.Add([Sticker.Hello, Sticker.Hat], t)); Check.No(c.Add([Sticker.Hello], t + 9)); Check.Same(c.Date(Sticker.Hello), t); // the first time counts
        Check.Same(c.News, ("I made a sticker album!", "2 stickers are in it already."));
        c.Tell(); Check.Same(c.News, null); Check.SameAll(c.New, [Sticker.Hat, Sticker.Hello]);
        c.Add([Sticker.Boop], t + 5); Check.Same((c.News?.Text, c.Latest), ("“Boop!” is in our album.", Sticker.Boop));
        c.Add([Sticker.Dizzy], t + 6); Check.Same(c.News?.Title, "2 new stickers!");
        // Seen in the album before Pip could tell.
        c.Look(); Check.Same((c.News, c.New.Count, c.Count), (null, 0, 4));
        // A sticker from a newer Blobkin stays, but is not counted here.
        var later = Collection.Load(c.Save().Replace("dizzy", "moonwalk"));
        Check.Same((later.Count, later.Knows("moonwalk"), later.News), (3, true, null));
        Check.Same(Collection.Load(later.Save()).Save(), later.Save());
        foreach (var bad in new[] { null, "", "[]", """{"got":[1],"told":5,"looked":[7]}""" }) Check.Same(Collection.Load(bad).Count, 0);
    }

    // MARK: Free time

    void FreeTime()
    {
        const double t = 1_800_000_000_000;
        var l = new Leisure();
        Pastime? After(double seconds, bool calm = true) => l.Pick(calm, t + seconds * 1000, 12);
        // Nothing at first, then something for three minutes, then a break, then something else.
        Check.Same(After(0), null); Check.Same(After(59), null);
        var one = After(60); Check.Yes(one is not null);
        Check.Same(After(239), one); Check.Same(After(241), null); Check.Same(After(329), null);
        var two = After(331); Check.Yes(two is not null && two != one);
        // Work ends it at once, and the next calm starts afresh.
        Check.Same(After(340, false), null); Check.Same(After(350), null); Check.Yes(After(411) is not null);
        // All of them come up, dozing only at night and never the towel.
        static HashSet<Pastime> All(int hour) { var l = new Leisure(); l.Pick(true, t, hour); return [.. Enumerable.Range(0, 8).Select(i => l.Pick(true, t + (61 + i * 270) * 1000.0, hour)).OfType<Pastime>()]; }
        Check.SameAll(All(12).Order(), [Pastime.Read, Pastime.Water, Pastime.Yoyo, Pastime.Dance]);
        Check.Yes(All(23).Contains(Pastime.Doze)); Check.Yes(All(2).Contains(Pastime.Doze)); Check.Yes(All(23).Count > 1); Check.No(All(21).Contains(Pastime.Doze));
    }

    void AfterTheGym()
    {
        static Session S(State state = State.Finished, double took = 12 * Minute) => new($"a{state}", Provider.Claude, "a", state, "", T0, T0) { Took = took };
        static bool Rests(Session[] all, double after, bool cheering = false) => Leisure.Rests(all, T0 + after, cheering);
        Check.Yes(Rests([S()], Minute)); Check.No(Rests([S()], 5 * Minute)); Check.No(Rests([], 0)); Check.No(Rests([S(took: 9 * Minute)], Minute)); Check.No(Rests([S(), S(State.Working)], Minute));
        // First the muscles, then the towel for as long as the cheer.
        Check.No(Rests([S()], 30_000, true)); Check.Yes(Rests([S()], Minute, true)); Check.Yes(Rests([S()], 9 * Minute, true)); Check.No(Rests([S()], 10 * Minute, true));
    }
}
