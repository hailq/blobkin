namespace Blobkin.Core;

/// <summary>Keeps the weather and air quality of the chosen city. Without a city it never goes online.</summary>
/// <param name="load">Gets an address, or null when there is no good answer.</param>
/// <param name="clock">The time on the wall.</param>
public sealed class Sky(Settings settings, Func<string, Task<byte[]?>> load, Func<double> clock)
{
    Weather? latest;
    Air? air;
    double tried = double.NegativeInfinity;

    public City? City => settings.City;
    public IReadOnlyList<City> Results { get; private set; } = [];
    public string? Message { get; private set; }
    /// <summary>Made-up weather, for pictures.</summary>
    public Weather? Fixed { get; set; }
    public event Action? Changed;

    /// <summary>Old weather is worse than none, for example after a day offline.</summary>
    public Weather? Now
    {
        get
        {
            bool Fresh(double at) => clock() - at < 3 * Time.Hour;
            return Fixed ?? (City is not null && latest is { } w && Fresh(w.At) ? w with { Air = air is { } a && Fresh(a.At) ? a : null } : null);
        }
    }

    /// <summary>Looks whether something is old. Every half hour, sooner after a failure. Weather and air both work without the other.</summary>
    public async Task Tick()
    {
        if (City is not { } city || Fixed is not null || clock() - tried < 55_000) return;
        bool Old(double? at) => at is not { } t || clock() - t > 30 * Time.Minute;
        var (w, a) = (Old(latest?.At), Old(air?.At));
        if (!w && !a) return;
        tried = clock();
        async Task Get(string url, Action<byte[]> use)
        {
            // Another city was picked in the meantime: that answer is not wanted any more.
            if (await load(url) is { } data && City == city) { use(data); Changed?.Invoke(); }
        }
        await Task.WhenAll(w ? Get(OpenMeteo.WeatherUrl(city), d => latest = OpenMeteo.Weather(d, clock()) ?? latest) : Task.CompletedTask,
            a ? Get(OpenMeteo.AirUrl(city), d => air = OpenMeteo.Air(d, clock()) ?? air) : Task.CompletedTask);
    }

    public async Task Search(string text)
    {
        var name = text.Trim();
        if (name.Length < 2) return;
        Results = []; Message = "Looking…"; Changed?.Invoke();
        var found = await load(OpenMeteo.SearchUrl(name.Length > 80 ? name[..80] : name)) is { } d ? OpenMeteo.Cities(d) : null;
        Results = found ?? [];
        Message = found is null ? "The weather service did not answer. Please try again" : found.Count == 0 ? "I can’t find that city" : null;
        Changed?.Invoke();
    }

    public Task Pick(City c)
    {
        Clear();
        settings.City = c;
        return Tick();
    }
    public void Forget() { Clear(); settings.City = null; }
    void Clear() { Results = []; Message = null; latest = null; air = null; tried = double.NegativeInfinity; }
}
