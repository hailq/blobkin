using System.Globalization;
using System.Text;
using System.Text.Json;

namespace Blobkin.Core;

public sealed record City(string Name, string Region, double Lat, double Lon)
{
    public string Save() => Json.Write(w => { w.WriteString("name", Name); w.WriteString("region", Region); w.WriteNumber("lat", Lat); w.WriteNumber("lon", Lon); });
    public static City? Load(string? text)
    {
        using var parsed = text is null ? null : Json.Parse(Encoding.UTF8.GetBytes(text));
        JsonElement? d = parsed?.RootElement;
        return d.Text("name") is { Length: > 0 } name && d.Maybe("lat") is >= -90 and <= 90 and var lat && d.Maybe("lon") is >= -180 and <= 180 and var lon ? new(name, d.Text("region") ?? "", lat, lon) : null;
    }
}

public enum WeatherKind { Sun, Cloud, Fog, Rain, Storm, Snow }

/// <param name="At">When it was asked, in milliseconds.</param>
public sealed record Weather(WeatherKind Kind, double Celsius, bool Day, double At)
{
    /// <summary>Felt temperature, today's low and high, and today's chance of rain in percent.</summary>
    public double? Feels { get; init; }
    public double? Low { get; init; }
    public double? High { get; init; }
    public int? Rain { get; init; }
    /// <summary>Humidity and cloud cover in percent, wind in km/h.</summary>
    public double? Humidity { get; init; }
    public double? Cover { get; init; }
    public double? Wind { get; init; }
    /// <summary>How hard it rains or snows, 0 to 1.</summary>
    public double Strength { get; init; } = 0.6;
    public Air? Air { get; init; }

    public bool Wet => Kind is WeatherKind.Rain or WeatherKind.Storm;
    public bool Partly => Kind == WeatherKind.Cloud && (Cover ?? 100) < 70;
    public bool Windy => (Wind ?? 0) >= 35;
    /// <summary>Time for a scarf.</summary>
    public bool Chilly => Kind == WeatherKind.Snow || (Feels ?? Celsius) <= 5;

    /// <summary>"14°, bring an umbrella". The most useful thing wins.</summary>
    public string Words(bool fahrenheit)
    {
        var felt = Feels ?? Celsius;
        var say = Air?.Mask == true ? "wear a mask" : Kind == WeatherKind.Storm ? "thunderstorm" : Kind == WeatherKind.Rain ? "bring an umbrella" : Kind == WeatherKind.Snow ? "scarf weather"
            : Kind == WeatherKind.Fog ? "foggy" : Windy ? "hold your hat" : felt >= 35 ? "very hot" : Chilly ? "scarf weather"
            : Kind == WeatherKind.Sun ? Day ? "sunny" : "clear night" : Partly ? "partly cloudy" : (Humidity ?? 0) >= 90 ? "gray and damp" : "cloudy";
        return $"{Degrees(Celsius, fahrenheit)}, {say}";
    }
    /// <summary>"Humidity 72%, wind 4 km/h"</summary>
    public string AirWords(bool miles) => Sentence(
        Humidity is { } h ? $"humidity {Smalltalk.Round(h)}%" : null,
        Wind is { } w ? $"wind {Smalltalk.Round(miles ? w / 1.609 : w)} {(miles ? "mph" : "km/h")}" : null);
    /// <summary>"Feels like 21°, today 15° to 21°, rain 4%"</summary>
    public string More(bool f) => Sentence(
        Feels is { } felt ? $"feels like {Degrees(felt, f)}" : null,
        Low is { } low && High is { } high ? $"today {Degrees(low, f)} to {Degrees(high, f)}" : null,
        Rain is { } rain ? $"rain {rain}%" : null);

    static string Sentence(params string?[] parts) => string.Join(", ", parts.OfType<string>()) is { Length: > 0 } s ? char.ToUpperInvariant(s[0]) + s[1..] : "";
    static string Degrees(double c, bool f) => $"{Smalltalk.Round(f ? c * 9 / 5 + 32 : c)}°";
}

/// <summary>What the sky looks like, each from 0 to 1. Everything the picture shows comes from here.</summary>
public readonly record struct Scenery(double Gray, double Mist, double Heat, double Cold, double Smog, double Wind)
{
    public static Scenery Of(Weather w)
    {
        static double Ramp(double x, double from, double to) => Math.Clamp((x - from) / (to - from), 0, 1);
        double felt = w.Feels ?? w.Celsius, damp = w.Humidity ?? 50;
        var gray = Ramp(w.Cover ?? (w.Kind == WeatherKind.Sun ? 0 : 100), 30, 95);
        if (w.Kind is not (WeatherKind.Sun or WeatherKind.Cloud)) gray = Math.Max(gray, 0.8);
        return new(gray,
            // Damp air under closed clouds looks misty long before it counts as fog.
            w.Kind == WeatherKind.Fog ? 1 : gray > 0.5 ? 0.6 * Ramp(damp, 75, 100) : 0.3 * Ramp(damp, 85, 100),
            Ramp(felt, 28, 38), w.Kind == WeatherKind.Snow ? 1 : Ramp(-felt, -8, 5), Ramp(w.Air?.Aqi ?? 0, 80, 250), Ramp(w.Wind ?? 0, 12, 60));
    }
}

/// <summary>Air quality on the US scale (AQI): 0 to 50 is good, above 300 is hazardous.</summary>
public sealed record Air(int Aqi, double At)
{
    /// <summary>From 0, good, to 5, hazardous.</summary>
    public int Level => Aqi <= 50 ? 0 : Aqi <= 100 ? 1 : Aqi <= 150 ? 2 : Aqi <= 200 ? 3 : Aqi <= 300 ? 4 : 5;
    public bool Mask => Level >= 3;
    public string Title => Level switch { 0 => "good", 1 => "moderate", 2 => "not great", 3 => "unhealthy", 4 => "very unhealthy", _ => "hazardous" };
    public string Advice => Level switch
    {
        0 => "Fresh air! Open a window", 1 => "Fine for most people", 2 => "Take it easy outside if you’re sensitive",
        3 => "Wear a mask outside, like me", 4 => "Better stay inside today", _ => "Please stay inside",
    };
}

/// <summary>What Pip puts on because of the weather.</summary>
public sealed record Clothes(bool Scarf, bool Umbrella, bool Shades, bool Mask)
{
    public static Clothes? For(Weather? w) => w is null ? null : new(w.Chilly, w.Wet, w.Day && w.Kind == WeatherKind.Sun && Scenery.Of(w).Gray < 0.4, w.Air?.Mask == true);
}

/// <summary>The addresses and answers of open-meteo.com, the only part of Blobkin that goes online, and only after someone picks a city.
/// It needs no account. It gets the typed name once, then the city's position rounded to about 1 km.</summary>
public static class OpenMeteo
{
    static string N(double x) => x.ToString(CultureInfo.InvariantCulture);
    public static string SearchUrl(string name) => $"https://geocoding-api.open-meteo.com/v1/search?count=4&format=json&language=en&name={Uri.EscapeDataString(name)}";
    public static string WeatherUrl(City c) => $"https://api.open-meteo.com/v1/forecast?current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,cloud_cover,wind_speed_10m,is_day" +
        $"&daily=temperature_2m_min,temperature_2m_max,precipitation_probability_max&forecast_days=1&latitude={N(c.Lat)}&longitude={N(c.Lon)}&timezone=auto";
    public static string AirUrl(City c) => $"https://air-quality-api.open-meteo.com/v1/air-quality?current=us_aqi&latitude={N(c.Lat)}&longitude={N(c.Lon)}";

    /// <summary>Null when the answer makes no sense, empty when there is no such city.</summary>
    public static List<City>? Cities(ReadOnlyMemory<byte> data)
    {
        using var parsed = Json.Parse(data);
        if (parsed is null || parsed.RootElement.TryGetProperty("error", out _)) return null;
        static double Short(double n) => Math.Round(n * 100, MidpointRounding.AwayFromZero) / 100;
        var found = new List<City>();
        if (!parsed.RootElement.TryGetProperty("results", out var all) || all.ValueKind != JsonValueKind.Array) return found;
        foreach (JsonElement? r in all.EnumerateArray())
        {
            if (r.Text("name") is not { } name || r.Maybe("latitude") is not { } lat || r.Maybe("longitude") is not { } lon) continue;
            var region = string.Join(", ", new[] { r.Text("admin1"), r.Text("country") }.Where(x => x is not null && x != name));
            if (!found.Exists(c => c.Name == name && c.Region == region)) found.Add(new(name, region, Short(lat), Short(lon))); // some cities are listed twice
        }
        return found;
    }

    public static Weather? Weather(ReadOnlyMemory<byte> data, double at)
    {
        using var parsed = Json.Parse(data);
        JsonElement? d = parsed?.RootElement, c = d.Object("current"), daily = d.Object("daily");
        if (c.Maybe("temperature_2m") is not { } t || c.Maybe("weather_code") is not { } code) return null;
        double? Today(string key) => daily is { } x && x.TryGetProperty(key, out var a) && a.ValueKind == JsonValueKind.Array && a.GetArrayLength() > 0 && a[0].ValueKind == JsonValueKind.Number ? a[0].GetDouble() : null;
        return new(Kind((int)code), t, c.Number("is_day") != 0, at)
        {
            Feels = c.Maybe("apparent_temperature"), Low = Today("temperature_2m_min"), High = Today("temperature_2m_max"), Rain = (int?)Today("precipitation_probability_max"),
            Humidity = c.Maybe("relative_humidity_2m"), Cover = c.Maybe("cloud_cover"), Wind = c.Maybe("wind_speed_10m"), Strength = Strength((int)code),
        };
    }

    public static Air? Air(ReadOnlyMemory<byte> data, double at)
    {
        using var parsed = Json.Parse(data);
        JsonElement? d = parsed?.RootElement;
        return d.Object("current").Maybe("us_aqi") is { } n ? new((int)Smalltalk.Round(n), at) : null;
    }

    /// <summary>WMO weather codes, as Open-Meteo lists them.</summary>
    public static WeatherKind Kind(int code) => code switch
    {
        0 or 1 => WeatherKind.Sun,
        45 or 48 => WeatherKind.Fog,
        >= 51 and <= 67 or >= 80 and <= 82 => WeatherKind.Rain,
        >= 95 and <= 99 => WeatherKind.Storm,
        >= 71 and <= 77 or 85 or 86 => WeatherKind.Snow,
        _ => WeatherKind.Cloud,
    };
    static double Strength(int code) => code switch
    {
        51 or 53 or 56 or 61 or 71 or 77 or 80 or 85 => 0.3,
        65 or 67 or 75 or 82 or 86 or >= 96 and <= 99 => 1,
        _ => 0.6,
    };
}
