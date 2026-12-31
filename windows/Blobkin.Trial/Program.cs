using System.Reflection;
using System.Text.Json.Nodes;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Input;
using Avalonia.Input.Raw;
using Avalonia.Media.Imaging;
using Avalonia.Rendering.Composition;
using Avalonia.Styling;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Blobkin;
using Blobkin.Core;
using App = Blobkin.App;
using Page = Blobkin.Page;
using Pointer = Avalonia.Input.Pointer;

// Plays through the real app with made-up data, on a screen nobody sees, and saves pictures of it:
// dotnet run --project Blobkin.Trial -- <folder for the pictures>
var pictures = Directory.CreateDirectory(args.FirstOrDefault() ?? "artifacts/trial").FullName;
var home = Directory.CreateTempSubdirectory("blobkin-trial-").FullName;
string At(params string[] p) => Path.Combine([home, .. p]);
foreach (var (name, folder) in new[] { ("CLAUDE_CONFIG_DIR", "claude"), ("CODEX_HOME", "codex"), ("BLOBKIN_HOME", "own"), ("COCKPIT_HOME", "cockpit") }) Environment.SetEnvironmentVariable(name, At(folder));
if (!work) Floating.Stage = new PixelRect(-9600, 200, 1200, 800);

var failed = 0;
void Check(string what, bool ok, object? got = null) { if (!ok) failed++; Console.WriteLine($"{(ok ? "ok      " : "FAILED  ")}{what}{(ok ? "" : $": {got}")}"); }

List<Session> shown = [];
if (Environment.GetEnvironmentVariable("BLOBKIN_HELPER") is { Length: > 0 } program) Store.HelperProgram = program;
var settings = new Settings(At("own", "settings.json"));
// The clock of the test runs ahead when it has to, and nobody goes online.
double ahead = 0;
var asked = new List<string>();
var sky = "61";
double idle = 0;
Area? inUse = null;
Console.WriteLine($"This computer: animations {(Here.Calm ? "off" : "on")}, {(Here.Fahrenheit ? "Fahrenheit" : "Celsius")}, times like {Here.TimeFormat}, {TimeZoneInfo.Local.Id}");
Here.Pretended = (false, false);
Pet.Idle = () => idle; Pet.Locked = () => false; Pet.WindowInUse = () => inUse; Store.HourNow = () => 12;
Task<byte[]?> Load(string url)
{
    asked.Add(url);
    return Task.FromResult<byte[]?>(System.Text.Encoding.UTF8.GetBytes(url.Contains("geocoding") ? """{"results":[{"name":"London","latitude":51.5,"longitude":-0.1,"country":"United Kingdom","admin1":"England"},{"name":"London","latitude":42.9,"longitude":-81.2,"country":"Canada","admin1":"Ontario"}]}"""
        : url.Contains("air-quality") ? """{"current":{"us_aqi":62}}""" : $$"""{"current":{"temperature_2m":11.3,"apparent_temperature":9.6,"relative_humidity_2m":81,"weather_code":{{sky}},"cloud_cover":100,"wind_speed_10m":14,"is_day":1},"daily":{"temperature_2m_max":[13.5],"temperature_2m_min":[7.1],"precipitation_probability_max":[84]} }"""));
}
App.NewStore = () => new Store(settings, live ? null : Demo.Of(Mood.Happy, Time.Now), Load) { Greets = true, Clock = () => Time.Now + ahead, CanShow = s => s.Place is Place.ClaudeApp or Place.CodexApp, Bring = shown.Add };

App TheApp() => (App)Application.Current!;
Task Wait(double seconds) => Task.Delay(TimeSpan.FromSeconds(seconds));

// Real mouse events, handed to the window the way Windows or macOS would.
const BindingFlags hidden = BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public;
var pointer = typeof(Pointer).GetConstructors(hidden)[0].Invoke([Pointer.GetNextFreeId(), PointerType.Mouse, true]);
var mouse = typeof(MouseDevice).GetConstructors(hidden)[0].Invoke([pointer]);
void Mouse(TopLevel w, RawPointerEventType type, Point at, RawInputModifiers held = 0)
{
    var impl = typeof(TopLevel).GetProperty("PlatformImpl", hidden)!.GetValue(w)!;
    object? root = null;
    for (var t = impl.GetType(); t is not null && root is null; t = t.BaseType)
        root = t.GetFields(hidden).FirstOrDefault(f => f.FieldType.Name == "IInputRoot")?.GetValue(impl);
    ((Action<RawInputEventArgs>)impl.GetType().GetProperty("Input", hidden)!.GetValue(impl)!)(
        (RawInputEventArgs)Activator.CreateInstance(typeof(RawPointerEventArgs), hidden, null, [mouse, (ulong)Environment.TickCount64, root, type, at, held], null)!);
}
async Task Click(TopLevel w, Point at, bool right = false, int times = 1)
{
    Mouse(w, RawPointerEventType.Move, at);
    for (var i = 0; i < times; i++)
    {
        Mouse(w, right ? RawPointerEventType.RightButtonDown : RawPointerEventType.LeftButtonDown, at, right ? RawInputModifiers.RightMouseButton : RawInputModifiers.LeftMouseButton);
        Mouse(w, right ? RawPointerEventType.RightButtonUp : RawPointerEventType.LeftButtonUp, at);
    }
    await Wait(0.25);
}
Control? Find(TopLevel? w, string name) => w?.GetVisualDescendants().OfType<Control>().FirstOrDefault(c => c is Button or PipView && AutomationProperties.GetName(c) == name);
async Task Press(TopLevel? w, string name)
{
    if (w is null || Find(w, name) is not { } c) { Check($"there is a button “{name}”", false, w is null ? "no window" : "no button"); return; }
    c.BringIntoView();
    await Wait(0.05);
    await Click(w, c.TranslatePoint(new(c.Bounds.Width / 2, c.Bounds.Height / 2), w)!.Value);
}
bool Has(TopLevel? w, string text) => w?.GetVisualDescendants().OfType<TextBlock>().Any(t => t.Text?.Contains(text) == true) == true;
async Task Picture(TopLevel? w, string name)
{
    if (w is null || w.ClientSize.Width < 1) { Check($"picture of {name}", false, w is null ? "no window" : $"{w.ClientSize} {w.Bounds} {w.IsVisible} {w.Width}"); return; }
    // From the renderer that also draws the window on the screen.
    var visual = ElementComposition.GetElementVisual(w)!;
    using var b = await visual.Compositor.CreateCompositionVisualSnapshot(visual, 2);
    b.Save(Path.Combine(pictures, name + ".png"), PngBitmapEncoderOptions.Default);
}

// A pointer that goes left and right over Pip.
async Task Shake(bool slow = false)
{
    var (p, t) = (TheApp().Pet, Time.Now + ahead);
    var mid = new Point(p.Body!.Position.X + 92, p.Body.Position.Y + 115);
    for (var i = 0; i < 24; i++) p.Aim(new PixelPoint((int)(mid.X + 45 * Math.Sin(i * 0.9)), (int)mid.Y), t + i * (slow ? 400 : 30));
    await Wait(0.01);
}

async Task Play()
{
    var (app, face) = (TheApp(), new Point(92, 110));
    Pet pet() => app.Pet;
    void Now(Mood m) => app.Store.Pretend(Demo.Of(m, app.Store.Now));

    using (var tray = new RenderTargetBitmap(new PixelSize(6 * 34, 4 * 34)))
    {
        using (var g = tray.CreateDrawingContext())
            foreach (var (y, size) in new[] { 16, 20, 24, 32 }.Index())
                foreach (var m in Enum.GetValues<Mood>())
                {
                    using var icon = Blobkin.App.Icon(new Blob { Mood = m, Tiny = true }, m == Mood.Wave, size);
                    g.DrawImage(icon, new Rect(icon.Size), new Rect((int)m * 34 + 1, y * 34 + 1, size, size));
                }
        tray.Save(Path.Combine(pictures, "tray.png"), PngBitmapEncoderOptions.Default);
    }
    // The window, first run
    app.OpenAtTray(); await Wait(0.5);
    var at = app.Window!.Position;
    Check("the window opens in the corner of the tray", at.X + 14 + 340 == -9600 + 1200 - 12 && at.Y + 14 + 560 == 1000 - 12, at);
    // The first run
    await Picture(app.Window, "welcome-1");
    Check("the first run says hello", Has(app.Window, "Hi! I’m new here."));
    await Press(app.Window, "Nice to meet you"); Check("then it peeks", Has(app.Window, "May I peek?")); await Picture(app.Window, "welcome-2");
    app.Close(); app.OpenAtTray(); await Wait(0.3); Check("closing it keeps the place", Has(app.Window, "May I peek?"));
    await Press(app.Window, "Next"); await Picture(app.Window, "welcome-3");
    Check("Pip stays inside at first", pet().Body is null);
    await Press(app.Window, "Come out!");
    Check("Pip comes out", pet().Body is not null && settings.Pet);
    var door = pet().Body!.Position; await Wait(3.2);
    Check("it hops from the window to its place", pet().Body!.Position == new PixelPoint(-9600 + 1200 - 230, 1000 - 191) && door != pet().Body!.Position, (door, pet().Body!.Position));
    Check("and says how to send it away", pet().Said is { Title: "Here I am!", Text: "Now shake the pointer over me." }, pet().Said); await Picture(app.Window, "welcome-3-out");
    await Shake(); await Wait(3);
    Check("shaken, it hops to another corner", settings.Drags == Settings.KnowsShaking && Math.Abs(pet().Body!.Position.X - (-9600 + 1200 - 230)) + Math.Abs(pet().Body!.Position.Y - 809) > 200, pet().Body!.Position);
    Check("and the window knows", Has(app.Window, "You’ve got it!")); await Picture(app.Window, "welcome-3-shaken");
    await Press(app.Window, "Next"); await Picture(app.Window, "welcome-4");
    Check("nobody went online so far", asked.Count == 0);
    await Press(app.Window, "Notifications"); Check("notifications are on", settings.Notify);
    await Press(app.Window, "Let’s go"); await Wait(0.2);
    Check("the first run is over", settings.Welcomed && Has(app.Window, "All calm!")); await Picture(app.Window, "home");
    pet().MoveOver(); await Wait(3);

    // Pages
    foreach (var p in Enum.GetValues<Page>()) { await Press(app.Window, p.ToString()); Check($"the page {p} opens", app.Window!.Page == p); await Picture(app.Window, p.ToString().ToLowerInvariant()); }
    await Press(app.Window, "Quiet mode"); Check("quiet mode on", settings.Quiet);
    await Press(app.Window, "Quiet mode"); Check("quiet mode off", !settings.Quiet);
    await Press(app.Window, "Outfits");
    await Press(app.Window, "Cat"); await Press(app.Window, "Pink");
    await Press(app.Window, "Flower");
    Check("a pink cat with a flower", (settings.Friend, settings.Coat, settings.Hat) == (Friend.Cat, Coat.Pink, Hat.Flower), (settings.Friend, settings.Coat, settings.Hat));
    await Press(app.Window, "Crown, In 13 days"); Check("a hat of later days stays locked", settings.Hat == Hat.Flower);
    app.Window!.GetVisualDescendants().OfType<TextBox>().First().Text = "Mochi"; await Wait(0.1);
    Check("Pip gets a name", settings.Name == "Mochi");
    Check("everything is saved", File.ReadAllText(At("own", "settings.json")).Contains("Mochi"));
    foreach (var m in new[] { Mood.Focus, Mood.Wave, Mood.Cheer, Mood.Hungry, Mood.Nap })
    {
        Now(m); await Press(app.Window, "Home"); await Wait(0.15);
        await Picture(app.Window, "home-" + m.ToString().ToLowerInvariant());
    }
    Now(Mood.Focus); await Wait(0.2);
    await Press(app.Window, "Mute docs-site"); Check("a project gets muted", Has(app.Window, "docs-site is muted"));
    await Press(app.Window, "Unmute docs-site"); Check("and is heard again", settings.Muted.Count == 0 && Has(app.Window, "Editing files"));
    app.RequestedThemeVariant = ThemeVariant.Dark; await Wait(0.2);
    app.OpenAtTray(); Now(Mood.Wave); await Wait(0.4); await Picture(app.Window, "dark");
    app.RequestedThemeVariant = ThemeVariant.Light; await Wait(0.2);
    Check("the window is closed", app.Window is null);

    // The weather
    app.OpenAtTray(); await Wait(0.3); await Press(app.Window, "Settings");
    var city = app.Window!.GetVisualDescendants().OfType<TextBox>().First();
    city.Text = "London";
    city.RaiseEvent(new KeyEventArgs { RoutedEvent = InputElement.KeyDownEvent, Key = Key.Enter }); await Wait(0.2);
    Check("a city is looked up", asked.Count == 1 && Has(app.Window, "England, United Kingdom")); await Picture(app.Window, "settings-cities");
    await Press(app.Window, "London, England, United Kingdom"); await Wait(0.2);
    Check("and its weather comes", app.Store.Sky.Now?.Kind == WeatherKind.Rain && Has(app.Window, "In London, England") && Has(app.Window, "Only weather and air are online"), app.Store.Sky.Now); await Picture(app.Window, "settings-weather");
    await Press(app.Window, "Home"); Check("it is on the first page", Has(app.Window, "Feels like 10°, today 7° to 14°, rain 84%") && Has(app.Window, "62, moderate")); await Picture(app.Window, "home-rain");
    Here.Pretended.Fahrenheit = true; await Press(app.Window, "Settings"); await Press(app.Window, "Home");
    Check("and in Fahrenheit where people use it", Has(app.Window, "Feels like 49°, today 45° to 56°, rain 84%")); Here.Pretended.Fahrenheit = false;
    await Press(app.Window, "Settings"); await Press(app.Window, "Forget"); Check("forgotten, Blobkin is offline again", settings.City is null && Has(app.Window, "Blobkin never goes online.")); app.Close();

    // The gym
    app.Store.Gym.Pretend(new Muscle(12));
    Now(Mood.Focus); app.OpenAtTray(); await Wait(0.3);
    Check("Pip trains while a session works", Has(app.Window, "One more rep!") || Has(app.Window, "Shh, we’re working") || Has(app.Window, "Pedal, pedal!") || Has(app.Window, "On the run!")); await Picture(app.Window, "home-gym");
    await Press(app.Window, "Outfits"); Check("the builds are there", Has(app.Window, "25 workouts") && Has(app.Window, "That’s me")); await Picture(app.Window, "outfits-builds");
    await Press(app.Window, "Soft"); Check("a smaller build can be worn", settings.Build == Build.Soft);
    await Press(app.Window, "Strong"); Check("and the strongest grows along", settings.Build is null, settings.Build);
    // Free time
    Now(Mood.Happy); app.Store.Try(Pastime.Dance); await Press(app.Window, "Home"); Check("Pip has free time", Has(app.Window, "Dance break!")); await Picture(app.Window, "home-dance");
    app.Store.Desk.Free.Stop(); Now(Mood.Happy);
    // A holiday
    app.Store.Pretended = new DateTimeOffset(2026, 10, 31, 12, 0, 0, TimeSpan.Zero).ToUnixTimeMilliseconds(); Now(Mood.Happy); await Wait(0.2);
    Check("Pip dresses up", app.Store.Hat == Hat.Witch && Has(app.Window, "Trick or cookie?") && pet().Said?.Text == "Trick or cookie?", pet().Said); await Picture(app.Window, "home-halloween");
    app.Store.Pretended = null; Now(Mood.Happy);
    // Dizzy in the window
    await Press(app.Window, "Home"); for (var i = 0; i < 8; i++) Mouse(app.Window!, RawPointerEventType.LeftButtonDown, new(80, 110), RawInputModifiers.LeftMouseButton);
    await Wait(0.2); Check("too many clicks make Pip dizzy", Has(app.Window, "Everything is spinning!")); await Picture(app.Window, "home-dizzy");
    app.Close();
    // The album
    app.Store.Album.Still = false; app.Store.Remember(Sticker.Cookie); app.Store.Remember(Sticker.Shoo); await Wait(0.2);
    app.OpenAtTray(); await Wait(0.3); await Picture(app.Window, "home-new-stickers");
    var fresh = app.Store.Album.Stickers.New.Count;
    await Press(app.Window, $"Stickers, {fresh} new"); await Wait(1);
    Check("the album opens", Has(app.Window, "of 32 so far") && app.Store.Album.Stickers.New.Count == 0, fresh); await Picture(app.Window, "stickers");
    await Press(app.Window, "Mighty, still missing"); Check("a missing sticker says how to get it", Has(app.Window, "Train me until I’m mighty.") && Has(app.Window, "Still missing")); await Picture(app.Window, "stickers-missing");
    app.Close(); app.Store.Album.Still = true; app.Store.Gym.Pretend(new Muscle()); settings.Build = null;
    ahead += 20_000; Now(Mood.Happy); await Wait(5);
    pet().Repaint();

    // Pip on the desktop
    settings.Hat = Hat.None; settings.Friend = Friend.Blob; settings.Coat = Coat.Mint;
    Now(Mood.Happy); await Wait(0.3);
    var body = pet().Body!;
    var start = body.Position;
    Check("Pip has nothing to say", pet().Said is null, pet().Said);
    await Click(body, new(140, 8)); Check("a click next to Pip does nothing", pet().Said is null, pet().Said);
    await Click(body, face); Check("a click makes Pip talk", pet().Said?.Title == "Boop!" || pet().Said?.Text.Length > 0, pet().Said);
    Check("the bubble is over Pip’s head", pet().Bubble is { } b0 && b0.Position.Y + b0.ClientSize.Height is var end && end > start.Y && end < start.Y + 70, pet().Bubble?.Position);
    await Picture(body, "pet"); await Picture(pet().Bubble, "bubble");
    var said = pet().Said; await Wait(0.6); await Click(body, face); Check("another click tells something else", pet().Said != said, pet().Said);
    await Wait(0.6); await Click(body, face, times: 2); await Wait(0.3);
    Check("a double click opens the window next to Pip", app.Window is { } w && w.Position.X + 14 + 340 <= body.Position.X, app.Window?.Position);
    app.Close();
    Now(Mood.Wave); await Wait(0.3);
    Check("a question speaks up", pet().Said is { Title: "storefront", Button: "Show me" }, pet().Said);
    await Picture(pet().Bubble, "bubble-question");
    await Press(pet().Bubble, "Show me"); Check("“Show me” asks for the right app", shown is [{ Name: "storefront" }]);
    Now(Mood.Cheer); await Wait(0.3); await Picture(pet().Bubble, "bubble-finished");
    await Press(pet().Bubble, "Got it"); Check("“Got it” puts finished work away", pet().Said is null && app.Store.Visible.Count == 1, pet().Said);
    Now(Mood.Happy); await Wait(0.2);

    // Carried around
    Mouse(body, RawPointerEventType.Move, face);
    Mouse(body, RawPointerEventType.LeftButtonDown, face, RawInputModifiers.LeftMouseButton);
    for (var i = 1; i <= 30; i++)
    {
        // The window moves along, so the mouse stays at the same spot in it.
        Mouse(body, RawPointerEventType.Move, new(face.X - 14, face.Y - 6), RawInputModifiers.LeftMouseButton);
        await Wait(0.016);
        if (i == 25) await Picture(body, "carried");
    }
    var dropped = body.Position;
    Mouse(body, RawPointerEventType.LeftButtonUp, face);
    await Wait(0.7);
    Check("Pip can be carried", dropped.X < start.X - 300 && Math.Abs(body.Position.X - dropped.X) < 3, (start, dropped, body.Position));
    Check("and its place is saved", settings.PetAt == (body.Position.X, body.Position.Y), settings.PetAt);
    dropped = body.Position; settings.Pet = false; await Wait(0.2); Check("Pip can be put away", pet().Body is null);
    settings.Pet = true; await Wait(0.3); body = pet().Body!; Check("and comes back to the same place", body.Position == dropped, (dropped, body.Position));
    // With animations switched off in Windows
    Here.Pretended.Calm = true; pet().MoveOver(); await Wait(0.1);
    Check("without animations Pip is there at once", body.Position == new PixelPoint(-8400 - 198, 208) || body.Position == new PixelPoint(-9592, 208) || body.Position == new PixelPoint(-9592, 821) || body.Position == new PixelPoint(-8598, 821), body.Position);
    Here.Pretended.Calm = false; await Wait(2.5);
    Mouse(body, RawPointerEventType.LeftButtonDown, face, RawInputModifiers.LeftMouseButton);
    for (var i = 0; i < 80; i++) Mouse(body, RawPointerEventType.Move, new(face.X - 30, face.Y - 30), RawInputModifiers.LeftMouseButton);
    Mouse(body, RawPointerEventType.LeftButtonUp, face);
    await Wait(0.7);
    Check("dropped at the side, Pip hides there", body.Position == new PixelPoint(-9600 - 78, 200) && settings.Edge == Edge.Left, body.Position);

    // Out of the way
    Now(Mood.Happy); pet().MoveOver(); await Wait(5); ahead += 20_000;
    inUse = new Area(-9600, 200, 600, 800);
    await Shake(slow: true); await Wait(0.3); Check("moving slowly is no shaking", pet().Said is null, pet().Said);
    await Shake(); await Wait(0.12); await Picture(body, "hop"); await Wait(2.5);
    Check("shaken, Pip leaves the window in use alone", body.Position.X > -9000 && !pet().Peeks, body.Position);
    await Shake(); await Wait(3);
    Check("shaken again, it hides behind the edge", pet().Peeks && settings.Edge == Edge.Right && body.Position.X == -8400 - 106, (body.Position, settings.Edge)); await Picture(body, "peek");
    var cheer = Demo.Of(Mood.Cheer, app.Store.Now);
    app.Store.Pretend(cheer with { Sessions = [cheer.Sessions[0], cheer.Sessions[1] with { Since = cheer.At - 1000 }] }); await Wait(0.4); Check("there it tells what is finished", pet().Peeks && pet().Said is { Title: "mobile-app", Also: "Got it" }, pet().Said);
    await Press(pet().Bubble, "Got it"); await Wait(0.3);
    idle = 600_000; Now(Mood.Hungry); await Wait(0.3); Check("but not when nobody is there", pet().Said is null, pet().Said);
    var many = Demo.Of(Mood.Wave, app.Store.Now);
    app.Store.Pretend(many with { Sessions = [.. many.Sessions, .. new[] { "docs", "api" }.Select(n => new Session(n, Provider.Codex, n, State.Finished, "Finished", app.Store.Now + ahead, app.Store.Now) { Took = 12 * Time.Minute })] }); await Wait(2);
    Check("a question calls Pip out", !pet().Peeks && pet().Said?.Title == "storefront" && settings.Edge == Edge.Right, pet().Said); await Picture(pet().Bubble, "bubble-back-question");
    idle = 0; ahead += 1000; app.Store.Pretend(app.Store.Desk.Snapshot!); await Wait(0.3);
    Check("back again, one sentence tells everything", pet().Said is { Title: "Welcome back!", Text: "2 are finished, 1 has a question." }, pet().Said); await Picture(pet().Bubble, "bubble-back");
    await Press(pet().Bubble, "Open Blobkin"); Check("and opens Blobkin", app.Window is not null); app.Close();
    Now(Mood.Happy); await Wait(3.5); Check("answered, it hides again", pet().Peeks, body.Position);
    await Click(body, new(80, 110)); await Wait(1); Check("a click calls it out", !pet().Peeks && settings.Edge is null && pet().Said?.Text == "Here I am!", pet().Said);
    // Pushed against the edge by hand
    Mouse(body, RawPointerEventType.LeftButtonDown, face, RawInputModifiers.LeftMouseButton);
    for (var i = 0; i < 20; i++) { Mouse(body, RawPointerEventType.Move, new(face.X + 14, face.Y), RawInputModifiers.LeftMouseButton); await Wait(0.016); }
    await Picture(body, "pushed"); Mouse(body, RawPointerEventType.LeftButtonUp, face); await Wait(1.2);
    Check("pushed against the edge, it stays behind it", pet().Peeks && settings.Edge == Edge.Right, body.Position);
    settings.Quiet = true; await Click(body, new(80, 110)); Check("in quiet mode it comes out without a hop", !pet().Peeks); settings.Quiet = false;
    pet().MoveOver(); await Wait(3); inUse = null;

    // Cookies
    async Task<string?> Feed(Func<Task> give) { pet().Cookie(); await Wait(0.2); await give(); await Wait(0.2); return pet().Said?.Text; }
    (double X, double Y) lips() => (body.Position.X + 92, body.Position.Y + 127);
    async Task Carry(double x, double y, bool drop = true)
    {
        var t = pet().Treat!;
        Mouse(t, RawPointerEventType.LeftButtonDown, new(24, 24), RawInputModifiers.LeftMouseButton);
        for (var i = 0; i < 3; i++) Mouse(t, RawPointerEventType.Move, new(x - t.Position.X, y - t.Position.Y), RawInputModifiers.LeftMouseButton);
        await Wait(0.1);
        if (drop) Mouse(t, RawPointerEventType.LeftButtonUp, new(24, 24));
    }
    pet().Cookie(); await Wait(0.2); await Picture(pet().Treat, "cookie"); await Carry(lips().X, lips().Y, false); Check("Pip opens its mouth for a cookie", pet().View!.Look.Mouth == Mouth.Open); await Picture(body, "mouth-open");
    Mouse(pet().Treat!, RawPointerEventType.LeftButtonUp, new(24, 24)); await Wait(0.4); Check("and eats it", pet().Treat is null && pet().Said?.Text == "Nom nom nom…", pet().Said); await Picture(body, "munch");
    await Wait(2.2); Check("it says thank you", pet().Said?.Text == "Yum, thank you!", pet().Said);
    await Feed(() => Carry(lips().X - 300, lips().Y)); Check("missed, the cookie stays", pet().Treat is not null && pet().View!.Look.Mouth is null);
    await Click(pet().Treat!, new(24, 24)); await Wait(0.6); Check("a click is enough, too", pet().Treat is null && pet().Said?.Text == "Nom nom nom…", pet().Said); await Wait(2.3);
    pet().Cookie(); await Wait(0.1); await Click(pet().Treat!, new(24, 24)); await Wait(3);
    pet().Cookie(); await Wait(0.1); await Click(pet().Treat!, new(24, 24)); await Wait(0.4); Check("after three it is full", pet().Said?.Title == "I’m so full!", pet().Said);
    await Wait(3.6); ahead += 5000;
    await Click(body, face, times: 8); Check("quick clicks make it dizzy", pet().View!.Look.Dizzy && pet().Said?.Title == "Whoa…", pet().Said); await Picture(body, "dizzy"); app.Close(); await Wait(4.2);

    // The focus timer, from the menu
    await Click(body, face, right: true); await Wait(0.2); await Press(pet().Menu, "Focus…"); await Wait(0.2); await Picture(pet().Menu, "menu-focus"); await Press(pet().Menu, "25 Minutes"); await Wait(0.2);
    Check("the glasses are on", app.Store.Mood == Mood.Focus && pet().Said?.Title == "Glasses on!", pet().Said);
    Check("the tray says how long", app.Tray.ToolTipText == "Blobkin, focusing, 25 minutes left", app.Tray.ToolTipText);
    app.OpenAtTray(); await Wait(0.3); Check("so does the window", Has(app.Window, "25 min left. Only questions get through.")); await Picture(app.Window, "home-timer"); app.Close();
    await Wait(5); Now(Mood.Cheer); await Wait(0.2); Check("finished work has to wait", pet().Said is null, pet().Said);
    ahead += 25 * Time.Minute; Now(Mood.Happy); app.Store.Start(); await Wait(0.3);
    Check("time’s up", app.Store.Mood == Mood.Cheer && pet().Said is { Title: "Time’s up!", Button: "Got it" }, pet().Said); await Picture(pet().Bubble, "bubble-timer");
    await Press(pet().Bubble, "Got it"); Check("and put away", app.Store.Mood == Mood.Happy, app.Store.Mood);

    // The muscles
    app.Store.Gym.Pretend(Muscle.Load("""{"workouts":3,"shown":0}""")); Now(Mood.Happy); await Wait(0.2);
    Check("a new build is shown once", pet().Said?.Title == "Look at me!" && pet().View!.Look.Flex, pet().Said); await Picture(body, "flex"); await Wait(7.2);
    Store.HourNow = () => 17; Now(Mood.Happy); await Wait(0.2); Check("in the evening Pip warns", pet().Said?.Title == "No workout today?", pet().Said); await Wait(8.2); Now(Mood.Happy); Check("only once a day", pet().Said is null, pet().Said);
    Store.HourNow = () => 12; app.Store.Gym.Pretend(new Muscle());

    // The menu
    await Click(body, face, right: true); await Wait(0.2);
    await Picture(pet().Menu, "menu");
    await Press(pet().Menu, "Hide from the Desktop"); Check("the menu hides Pip", pet().Body is null && pet().Bubble is null && !settings.Pet);

    // Without Pip, a question comes as a card.
    var ask = Demo.Of(Mood.Wave, app.Store.Now);
    ask = ask with { Sessions = [ask.Sessions[0] with { Since = app.Store.Now + 1 }, ask.Sessions[1]] };
    app.Store.Pretend(ask); await Wait(0.2);
    Check("not before three seconds are over", app.Shoulder.Card is null);
}

/// Pip has to be on the real screen for this, or nothing gets drawn.
async Task Work()
{
    await Wait(0.5); TheApp().Close(); // a first run opens the window
    settings.Welcome = 5; settings.AskedPet = settings.Pet = true;
    foreach (var (what, set) in new (string, Action)[]
    {
        ("standing still", () => settings.Quiet = true), ("breathing", () => settings.Quiet = false),
        ("cheering", () => TheApp().Store.Pretend(Demo.Of(Mood.Cheer, TheApp().Store.Now))), ("training", () => { TheApp().Store.Pretend(Demo.Of(Mood.Focus, TheApp().Store.Now)); TheApp().Store.Try(Workout.Run); }), ("sleeping", () => TheApp().Store.Pretend(Demo.Of(Mood.Nap, TheApp().Store.Now))),
    })
    {
        set(); await Wait(2);
        using var me = System.Diagnostics.Process.GetCurrentProcess();
        var before = me.TotalProcessorTime;
        await Wait(8);
        me.Refresh();
        Console.WriteLine($"{what}: {(me.TotalProcessorTime - before).TotalSeconds / 8:P1} of one core, {me.WorkingSet64 / 1e6:0} MB, {GC.GetTotalMemory(true) / 1e6:0.0} MB of it in use by Pip");
    }
    // Pip runs all day, so nothing may pile up.
    for (var i = 0; i < 6; i++)
    {
        for (var k = 0; k < 10; k++) { TheApp().Store.Try((Workout)(k % 3)); await Wait(0.5); TheApp().Store.Try((Pastime)(k % 6)); await Wait(0.5); }
        using var me = System.Diagnostics.Process.GetCurrentProcess();
        Console.WriteLine($"after {(i + 1) * 20} changes: {me.WorkingSet64 / 1e6:0} MB, {GC.GetTotalMemory(true) / 1e6:0.0} MB in use");
    }
}

async Task Live()
{
    // Made-up logs, written while Blobkin runs.
    var log = At("claude", "projects", "a", "s1.jsonl");
    static string Stamp() => DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'");
    void Write(string type, JsonObject message) => File.AppendAllText(log, new JsonObject { ["type"] = type, ["sessionId"] = "s1", ["timestamp"] = Stamp(), ["cwd"] = "/work/shop", ["entrypoint"] = "cli", ["message"] = message }.ToJsonString() + "\n");
JsonNode Read(string path) => path.Split('/').Aggregate(JsonNode.Parse(File.ReadAllText(At("claude", "settings.json")))!, (n, k) => (int.TryParse(k, out var i) ? n[i] : n[k])!);
    // Starts whatever Claude Code would start.
    void Start(string program, string[] arguments, JsonObject input)
    {
        using var p = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(program, arguments) { RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true })!;
        p.StandardInput.Write(input.ToJsonString()); p.StandardInput.Close();
        var (text, errors) = (p.StandardOutput.ReadToEndAsync(), p.StandardError.ReadToEndAsync());
        p.WaitForExit();
        if (p.ExitCode != 0) Check($"{program} {string.Join(' ', arguments)} works", false, $"{p.ExitCode} {text.Result} {errors.Result}");
    }
    void Event(string e, string tool = "") => Start((string)Read($"hooks/{e}/0/hooks/0/command")!, ["hook"], new JsonObject { ["hook_event_name"] = e, ["session_id"] = "s1", ["cwd"] = "/work/shop", ["tool_name"] = tool });
    async Task<double> Until(string what, Func<bool> ok, double seconds)
    {
        var t = System.Diagnostics.Stopwatch.StartNew();
        while (!ok() && t.Elapsed.TotalSeconds < seconds) await Wait(0.05);
        Check($"{what} ({t.Elapsed.TotalSeconds:0.0} s)", ok());
        return t.Elapsed.TotalSeconds;
    }
    var s = TheApp().Store;
    settings.Welcome = 5; settings.Notify = settings.AskedPet = true;
    await Until("empty folders are fine", () => s.Desk.Snapshot is { Sessions.Count: 0 }, 5);
    Check("without Claude Code nobody mentions a helper", s.HelperOn is null);
    Directory.CreateDirectory(At("claude", "projects", "a"));
    File.WriteAllText(At("claude", "settings.json"), "{ oops");
    Write("user", new JsonObject { ["role"] = "user", ["content"] = "hi" });
    await Until("a folder that appears later is found with the slow tick", () => s.Mood == Mood.Focus, 25);
    // The helper: first with settings it cannot read, then with good ones.
    var app = TheApp();
    app.OpenAtTray(); await Wait(0.4);
    Check("Pip asks for its helper", Has(app.Window, "May I listen to Claude Code?")); await Picture(app.Window, "helper-question");
    await Press(app.Window, "Yes, please");
    Check("broken settings are left alone", Has(app.Window, "so I left them alone.") && File.ReadAllText(At("claude", "settings.json")) == "{ oops"); await Picture(app.Window, "helper-trouble");
    const string mine = "{\n  \"model\": \"opus\",\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \"cat\"\n  }\n}\n";
    File.WriteAllText(At("claude", "settings.json"), mine);
    await Press(app.Window, "Yes, please"); await Wait(0.2);
    Check("the helper is in Claude's settings", s.HelperOn == true && (string)Read("statusLine/command")! is var c && c.EndsWith("pass | cat"));
    Check("and Pip says how the cookies come", Has(app.Window, "start claude and say hi")); await Picture(app.Window, "helper-hint");
    await Press(app.Window, "Settings"); Check("it waits for Claude", Has(app.Window, "Claude’s next message wakes it up")); await Picture(app.Window, "helper-ready");
    Event("UserPromptSubmit");
    await Until("the switch says that it hears", () => Has(app.Window, "Hears questions and sees Claude’s limits"), 8); await Picture(app.Window, "settings-helper");
    Start(Environment.GetEnvironmentVariable("BLOBKIN_BASH") ?? "bash", ["-c", (string)Read("statusLine/command")!], new JsonObject { ["session_id"] = "s1", ["rate_limits"] = new JsonObject { ["five_hour"] = new JsonObject { ["used_percentage"] = 42, ["resets_at"] = 4000000000 } } });
    await Until("Claude's cookies arrive", () => s.Desk.Snapshot?.Limits is [{ Used: 42 }, ..], 8);
    app.Close();
    await Until("then changes show quickly", () => s.Visible is [{ Project: "shop", State: State.Working }], 8);
    Event("PermissionRequest", "Bash");
    await Until("a question shows quickly", () => s.Mood == Mood.Wave, 8);
    await Until("and the card comes", () => TheApp().Shoulder.Card is not null, 8);
    await Wait(0.3); await Picture(TheApp().Shoulder.Card, "card");
    Check("the tray says so", TheApp().Tray.ToolTipText == "Blobkin, 1 waiting", TheApp().Tray.ToolTipText);
    Event("PostToolUse", "Bash");
    await Until("answered, the card goes away by itself", () => TheApp().Shoulder.Card is null && s.Mood == Mood.Focus, 8);
    Event("Stop");
    await Until("finished work is celebrated", () => s.Mood == Mood.Cheer, 8);
    app.OpenAtTray(); await Wait(0.3); await Press(app.Window, "Settings"); await Press(app.Window, "Claude helper"); await Wait(0.2);
    Check("switched off, Claude's settings are as before", s.HelperOn == false && File.ReadAllText(At("claude", "settings.json")) == mine);
    await Press(app.Window, "Home"); Check("and Pip does not ask again", !Has(app.Window, "May I listen"));
}

AppBuilder.Configure<App>().UsePlatformDetect().With(new MacOSPlatformOptions { ShowInDock = false })
    .AfterSetup(_ => Dispatcher.UIThread.Post(async () =>
    {
        try { if (work) await Work(); else if (live) await Live(); else await Play(); }
        catch (Exception e) { failed++; Console.WriteLine($"FAILED  {e}"); }
        (Application.Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime)?.Shutdown();
    }, DispatcherPriority.Background))
    .StartWithClassicDesktopLifetime([], ShutdownMode.OnExplicitShutdown);
Directory.Delete(home, true);
Console.WriteLine(failed == 0 ? "The trial went well" : $"{failed} checks failed");
return failed == 0 ? 0 : 1;

partial class Program
{
    static readonly bool work = Environment.GetCommandLineArgs().Contains("--work"), live = Environment.GetCommandLineArgs().Contains("--live");
}
