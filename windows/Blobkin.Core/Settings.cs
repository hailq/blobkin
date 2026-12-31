using System.Text.Json;

namespace Blobkin.Core;

public enum Coat { Mint, Pink, Lilac, Butter, Sky }

/// <summary>Who Pip is. They share the moods, colors and hats.</summary>
public enum Friend { Blob, Cat, Robot }

/// <summary>The wardrobe. The last five are costumes, which only come out on special days.</summary>
public enum Hat { None, Flower, Beanie, Party, Crown, Wizard, Santa, Topper, Blossom, Hearts, Witch }

/// <summary>What the person chose. Every change is saved at once, and a damaged file only means starting fresh.</summary>
public sealed class Settings
{
    readonly string? file;
    readonly bool loading;

    public event Action? Changed;

    public string Name { get; set => Set(ref field, value.Length > 14 ? value[..14] : value); } = "";
    public Friend Friend { get; set => Set(ref field, value); }
    public Coat Coat { get; set => Set(ref field, value); }
    public Hat Hat { get; set => Set(ref field, value); }
    public bool Details { get; set => Set(ref field, value); }
    public bool Quiet { get; set => Set(ref field, value); }
    public bool Notify { get; set => Set(ref field, value); }
    public bool AskedNotify { get; set => Set(ref field, value); }
    public bool Pet { get; set => Set(ref field, value); }
    public bool AskedPet { get; set => Set(ref field, value); }
    public bool AskedHelper { get; set => Set(ref field, value); }
    /// <summary>Put away with "Got it": the hint about that provider's cookies.</summary>
    public bool HidClaudeHint { get; set => Set(ref field, value); }
    public bool HidCodexHint { get; set => Set(ref field, value); }
    /// <summary>The top left corner of the desktop pet, in the pixels of the screen.</summary>
    public (int X, int Y)? PetAt { get; set => Keep(ref field, value); }
    /// <summary>Projects someone does not want to hear about.</summary>
    public IReadOnlyList<string> Muted { get; set => Set(ref field, value); } = [];
    /// <summary>The build someone picked in Outfits. Null grows along.</summary>
    public Build? Build { get; set => Set(ref field, value); }
    /// <summary>Costumes on holidays and birthdays.</summary>
    public bool DressUp { get; set => Set(ref field, value); } = true;
    public City? City { get; set => Set(ref field, value); }
    /// <summary>The focus timer that runs.</summary>
    public FocusTimer? Timer { get; set => Set(ref field, value); }
    /// <summary>The side of the screen Pip hides behind.</summary>
    public Edge? Edge { get; set => Keep(ref field, value); }
    /// <summary>How often Pip was dragged away, up to 3. <see cref="KnowsShaking"/> once someone knows the quick way.</summary>
    public int Drags { get; set => Set(ref field, value); }
    public const int KnowsShaking = 9;
    /// <summary>The step of the first run, past the last one when it is over.</summary>
    public int Welcome { get; set => Set(ref field, value); } = 1;
    public const int Steps = 4;
    public bool Welcomed => Welcome > Steps;

    // What Pip remembers by itself. Saved without telling anyone, because nothing on screen follows from it.

    /// <summary>The muscles and the sticker album, as they write themselves.</summary>
    public string? Muscle { get; set => Keep(ref field, value); }
    public string? Album { get; set => Keep(ref field, value); }
    public IReadOnlyList<Friend> FriendsMet { get; set => Keep(ref field, value); } = [];
    /// <summary>The special day Pip has wished well for, like "Christmas 2026".</summary>
    public string? Greeted { get; set => Keep(ref field, value); }
    /// <summary>The day Pip last warned about its muscles.</summary>
    public double Hinted { get; set => Keep(ref field, value); }

    /// <summary>When Pip moved in.</summary>
    public double Born { get; private set; }
    /// <summary>Nothing was saved before.</summary>
    public bool Fresh { get; }

    /// <param name="file">Null keeps nothing, for tests and pictures.</param>
    public Settings(string? file = null, double? now = null)
    {
        loading = true;
        this.file = file;
        Born = now ?? Time.Now;
        Fresh = file is null || !File.Exists(file);
        var data = file is null || Fresh ? null : Files.Contents(file);
        // In use by someone else right now: better not to save over what could not be read.
        if (!Fresh && data is null) this.file = null;
        using (var parsed = data is null ? null : Json.Parse(data))
            if (parsed is not null) Read(parsed.RootElement);
        loading = false;
        if (Fresh || data is not null) Save();
    }

    void Read(JsonElement? d)
    {
        T Of<T>(string key) where T : struct, Enum => Enum.TryParse<T>(d.Text(key), true, out var v) && Enum.IsDefined(v) ? v : default;
        T? Any<T>(string key) where T : struct, Enum => Enum.TryParse<T>(d.Text(key), true, out var v) && Enum.IsDefined(v) ? v : null;
        Name = d.Text("name") ?? "";
        Friend = Of<Friend>("friend"); Coat = Of<Coat>("coat"); Hat = Wardrobe.Contains(Of<Hat>("hat")) ? Of<Hat>("hat") : Hat.None;
        Details = d.IsTrue("details"); Quiet = d.IsTrue("quiet");
        Notify = d.IsTrue("notify"); AskedNotify = d.IsTrue("askedNotify");
        Pet = d.IsTrue("pet"); AskedPet = d.IsTrue("askedPet"); AskedHelper = d.IsTrue("askedHelper");
        HidClaudeHint = d.IsTrue("hidClaudeHint"); HidCodexHint = d.IsTrue("hidCodexHint");
        if (d?.TryGetProperty("petX", out _) == true && d?.TryGetProperty("petY", out _) == true) PetAt = ((int)Math.Clamp(d.Number("petX"), -1e6, 1e6), (int)Math.Clamp(d.Number("petY"), -1e6, 1e6));
        if (d?.TryGetProperty("muted", out var m) == true && m.ValueKind == JsonValueKind.Array)
            Muted = [.. m.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!)];
        Build = Any<Build>("build"); Edge = Any<Edge>("edge");
        DressUp = d.Text("dressUp") != "no"; // on unless someone said no
        City = d.Text("city") is { } city ? Core.City.Load(city) : null;
        if (d.Maybe("focusMinutes") is >= 1 and <= 600 and var minutes && d.Maybe("focusEnd") is { } end) Timer = new((int)minutes, end);
        Drags = (int)Math.Clamp(d.Number("drags"), 0, KnowsShaking);
        Welcome = (int)Math.Clamp(d.Maybe("welcome") ?? 1, 1, Steps + 1);
        Muscle = d.Text("muscle"); Album = d.Text("album"); Greeted = d.Text("greeted"); Hinted = d.Number("hinted");
        FriendsMet = [.. d.Texts("friendsMet").Select(x => Enum.TryParse<Friend>(x, true, out var f) && Enum.IsDefined(f) ? f : (Friend?)null).OfType<Friend>().Distinct()];
        if (d.Number("born") is > 0 and var b && b < Born) Born = b;
    }

    void Set<T>(ref T field, T value)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return;
        field = value;
        if (loading) return;
        Save();
        Changed?.Invoke();
    }

    void Keep<T>(ref T field, T value)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return;
        field = value;
        if (!loading) Save();
    }

    void Save()
    {
        if (file is null) return;
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            // A new file first, so a crash in the middle never leaves half of one.
            using (var stream = File.Create(file + ".new"))
            using (var w = new Utf8JsonWriter(stream, new JsonWriterOptions { Indented = true }))
            {
                w.WriteStartObject();
                w.WriteString("name", Name);
                w.WriteString("friend", Friend.ToString()); w.WriteString("coat", Coat.ToString()); w.WriteString("hat", Hat.ToString());
                w.WriteBoolean("details", Details); w.WriteBoolean("quiet", Quiet);
                w.WriteBoolean("notify", Notify); w.WriteBoolean("askedNotify", AskedNotify);
                w.WriteBoolean("pet", Pet); w.WriteBoolean("askedPet", AskedPet); w.WriteBoolean("askedHelper", AskedHelper);
                w.WriteBoolean("hidClaudeHint", HidClaudeHint); w.WriteBoolean("hidCodexHint", HidCodexHint);
                if (PetAt is { } at) { w.WriteNumber("petX", at.X); w.WriteNumber("petY", at.Y); }
                w.WriteStartArray("muted"); foreach (var m in Muted) w.WriteStringValue(m); w.WriteEndArray();
                if (Build is { } build) w.WriteString("build", build.ToString());
                if (Edge is { } edge) w.WriteString("edge", edge.ToString());
                w.WriteString("dressUp", DressUp ? "yes" : "no");
                if (City is { } city) w.WriteString("city", city.Save());
                if (Timer is { } timer) { w.WriteNumber("focusMinutes", timer.Minutes); w.WriteNumber("focusEnd", timer.End); }
                w.WriteNumber("drags", Drags); w.WriteNumber("welcome", Welcome);
                if (Muscle is not null) w.WriteString("muscle", Muscle);
                if (Album is not null) w.WriteString("album", Album);
                if (Greeted is not null) w.WriteString("greeted", Greeted);
                w.WriteNumber("hinted", Hinted);
                w.WriteStartArray("friendsMet"); foreach (var f in FriendsMet) w.WriteStringValue(f.ToString()); w.WriteEndArray();
                w.WriteNumber("born", Born);
                w.WriteEndObject();
            }
            File.Move(file + ".new", file, true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } // it still counts until Blobkin quits
    }

    /// <summary>How many days Pip has lived here, counting today.</summary>
    public int Days(double now) => Math.Max(0, (int)Math.Round((Time.StartOfDay(now) - Time.StartOfDay(Born)) / Time.Day)) + 1;

    /// <summary>What can be chosen. The rest are costumes.</summary>
    public static readonly Hat[] Wardrobe = [Hat.None, Hat.Flower, Hat.Beanie, Hat.Party, Hat.Crown, Hat.Wizard];
    /// <summary>The day together on which a hat arrives. Never bought with tokens.</summary>
    public static int Day(Hat h) => h switch { Hat.Flower => 1, Hat.Beanie => 3, Hat.Party => 7, Hat.Crown => 14, Hat.Wizard => 30, _ => 0 };
}
