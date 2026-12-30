import Foundation

public struct City: Codable, Equatable, Identifiable, Sendable {
    public var name: String, region: String, lat: Double, lon: Double
    /// Found by the Mac instead of typed, so it follows when the Mac travels.
    public var here: Bool?
    public var id: String { "\(name) \(region) \(lat) \(lon)" }
    public init(name: String, region: String, lat: Double, lon: Double) { self.name = name; self.region = region; self.lat = lat; self.lon = lon }

    /// Where the Mac is: the first name there is, and the position rounded to about 10 km, which is plenty for the weather.
    public init(here names: [String?], region: [String?], lat: Double, lon: Double) {
        func real(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
        let name = names.lazy.compactMap(real).first
        self.init(name: name ?? Self.nameless, region: region.compactMap(real).filter { $0 != name }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", "),
                  lat: lat.rounded(to: 10), lon: lon.rounded(to: 10))
        here = true
    }
    /// When the position is known but not its name.
    public static let nameless = "Where you are"
    /// Whether a new look found the same place, so the weather can stay. A place without a name is compared by position.
    public func same(as new: City) -> Bool { new.name == Self.nameless || name == Self.nameless ? lat == new.lat && lon == new.lon : name == new.name && region == new.region }
}

extension Double {
    /// To steps of 1/n.
    public func rounded(to n: Double) -> Double { (self * n).rounded() / n }
}

public struct Weather: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case sun, cloud, fog, rain, storm, snow }
    public var kind: Kind, celsius: Double, day: Bool, at: Date
    /// Felt temperature, today's low and high, and today's chance of rain in percent.
    public var feels: Double?, low: Double?, high: Double?, rain: Int?
    /// Humidity and cloud cover in percent, wind in km/h.
    public var humidity: Double?, cover: Double?, wind: Double?
    /// How hard it rains or snows, 0 to 1.
    public var strength = 0.6
    public var air: Air?
    public init(kind: Kind, celsius: Double, day: Bool, at: Date, feels: Double? = nil, low: Double? = nil, high: Double? = nil, rain: Int? = nil,
                humidity: Double? = nil, cover: Double? = nil, wind: Double? = nil, strength: Double = 0.6, air: Air? = nil) {
        self.kind = kind; self.celsius = celsius; self.day = day; self.at = at
        self.feels = feels; self.low = low; self.high = high; self.rain = rain
        self.humidity = humidity; self.cover = cover; self.wind = wind; self.strength = strength; self.air = air
    }

    public var wet: Bool { kind == .rain || kind == .storm }
    public var partly: Bool { kind == .cloud && (cover ?? 100) < 70 }
    public var windy: Bool { (wind ?? 0) >= 35 }
    /// Time for a scarf.
    public var chilly: Bool { kind == .snow || (feels ?? celsius) <= 5 }

    /// "14°, bring an umbrella". The most useful thing wins.
    public func words(fahrenheit f: Bool) -> String {
        let felt = feels ?? celsius
        let say = air?.mask == true ? "wear a mask" : kind == .storm ? "thunderstorm" : kind == .rain ? "bring an umbrella" : kind == .snow ? "scarf weather"
            : kind == .fog ? "foggy" : windy ? "hold your hat" : felt >= 35 ? "very hot" : chilly ? "scarf weather"
            : kind == .sun ? (day ? "sunny" : "clear night") : partly ? "partly cloudy" : (humidity ?? 0) >= 90 ? "gray and damp" : "cloudy"
        return "\(Self.degrees(celsius, f)), " + say
    }
    /// "Humidity 72%, wind 4 km/h"
    public func air(miles: Bool) -> String {
        var out: [String] = []
        if let humidity { out.append("humidity \(Int(humidity.rounded()))%") }
        if let wind { out.append("wind \(Int((miles ? wind / 1.609 : wind).rounded())) \(miles ? "mph" : "km/h")") }
        let s = out.joined(separator: ", ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    /// "Feels like 21°, today 15° to 21°, rain 4%"
    public func more(fahrenheit f: Bool) -> String {
        var out: [String] = []
        if let feels { out.append("feels like \(Self.degrees(feels, f))") }
        if let low, let high { out.append("today \(Self.degrees(low, f)) to \(Self.degrees(high, f))") }
        if let rain { out.append("rain \(rain)%") }
        let s = out.joined(separator: ", ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    private static func degrees(_ c: Double, _ f: Bool) -> String { "\(Int((f ? c * 9 / 5 + 32 : c).rounded()))°" }
}

/// What the sky looks like, each from 0 to 1. Everything the picture shows comes from here.
public struct Scenery: Equatable, Sendable {
    /// Closed gray clouds, mist, heat, cold, dirty air and wind.
    public var gray = 0.0, mist = 0.0, heat = 0.0, cold = 0.0, smog = 0.0, wind = 0.0

    public init(_ w: Weather) {
        func ramp(_ x: Double, _ from: Double, _ to: Double) -> Double { min(1, max(0, (x - from) / (to - from))) }
        let felt = w.feels ?? w.celsius, damp = w.humidity ?? 50
        gray = ramp(w.cover ?? (w.kind == .sun ? 0 : 100), 30, 95)
        if w.kind != .sun, w.kind != .cloud { gray = max(gray, 0.8) }
        // Damp air under closed clouds looks misty long before it counts as fog.
        mist = w.kind == .fog ? 1 : gray > 0.5 ? 0.6 * ramp(damp, 75, 100) : 0.3 * ramp(damp, 85, 100)
        heat = ramp(felt, 28, 38); cold = w.kind == .snow ? 1 : ramp(-felt, -8, 5)
        smog = ramp(Double(w.air?.aqi ?? 0), 80, 250); wind = ramp(w.wind ?? 0, 12, 60)
    }
}

/// Air quality on the US scale (AQI): 0 to 50 is good, above 300 is hazardous.
public struct Air: Equatable, Sendable {
    public enum Level: Int, CaseIterable, Sendable { case good, moderate, sensitive, unhealthy, veryUnhealthy, hazardous }
    public var aqi: Int, at: Date
    public init(aqi: Int, at: Date) { self.aqi = aqi; self.at = at }

    public var level: Level { Level(rawValue: [50, 100, 150, 200, 300].firstIndex { aqi <= $0 } ?? 5)! }
    public var mask: Bool { level.rawValue >= Level.unhealthy.rawValue }
    public var title: String { ["good", "moderate", "not great", "unhealthy", "very unhealthy", "hazardous"][level.rawValue] }
    public var advice: String {
        ["Fresh air! Open a window", "Fine for most people", "Take it easy outside if you’re sensitive", "Wear a mask outside, like me", "Better stay inside today", "Please stay inside"][level.rawValue]
    }
}

/// The only part of Blobkin that goes online, and only after someone picks a city or lets macOS tell where the Mac is.
/// open-meteo.com needs no account. It gets a typed name once, then the city's position rounded to about 1 km, or the Mac's to about 10 km.
public enum OpenMeteo {
    public static func searchURL(_ name: String) -> URL {
        url("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "4", "language": "en", "format": "json"])
    }
    public static func weatherURL(_ c: City) -> URL {
        url("https://api.open-meteo.com/v1/forecast", ["latitude": "\(c.lat)", "longitude": "\(c.lon)", "current": "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,cloud_cover,wind_speed_10m,is_day",
             "daily": "temperature_2m_min,temperature_2m_max,precipitation_probability_max", "forecast_days": "1", "timezone": "auto"])
    }
    public static func airURL(_ c: City) -> URL {
        url("https://air-quality-api.open-meteo.com/v1/air-quality", ["latitude": "\(c.lat)", "longitude": "\(c.lon)", "current": "us_aqi"])
    }
    private static func url(_ base: String, _ query: [String: String]) -> URL {
        var c = URLComponents(string: base)!
        c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return c.url!
    }

    /// Nil when the answer makes no sense, empty when there is no such city.
    public static func cities(_ data: Data) -> [City]? {
        guard let d = (try? JSONSerialization.jsonObject(with: data)) as? JSON, d["error"] == nil else { return nil }
        func short(_ n: Double) -> Double { (n * 100).rounded() / 100 }
        var seen = Set<String>() // some cities are listed twice
        return (d["results"] as? [JSON] ?? []).compactMap { r in
            guard let name = r.text("name"), r["latitude"] is NSNumber, r["longitude"] is NSNumber else { return nil }
            let region = [r.text("admin1"), r.text("country")].compactMap { $0 }.filter { $0 != name }.joined(separator: ", ")
            guard seen.insert(name + "|" + region).inserted else { return nil }
            return City(name: name, region: region, lat: short(r.number("latitude")), lon: short(r.number("longitude")))
        }
    }

    public static func weather(_ data: Data, at: Date) -> Weather? {
        guard let d = (try? JSONSerialization.jsonObject(with: data)) as? JSON, let c = d.object("current"),
              let t = c["temperature_2m"] as? NSNumber, let code = c["weather_code"] as? NSNumber else { return nil }
        func now(_ key: String) -> Double? { (c[key] as? NSNumber)?.doubleValue }
        func today(_ key: String) -> Double? { ((d.object("daily")?[key] as? [Any])?.first as? NSNumber)?.doubleValue }
        return Weather(kind: kind(code.intValue), celsius: t.doubleValue, day: c.number("is_day") != 0, at: at, feels: now("apparent_temperature"),
                       low: today("temperature_2m_min"), high: today("temperature_2m_max"), rain: today("precipitation_probability_max").map { Int($0) },
                       humidity: now("relative_humidity_2m"), cover: now("cloud_cover"), wind: now("wind_speed_10m"), strength: strength(code.intValue))
    }

    public static func air(_ data: Data, at: Date) -> Air? {
        guard let d = (try? JSONSerialization.jsonObject(with: data)) as? JSON, let n = d.object("current")?["us_aqi"] as? NSNumber else { return nil }
        return Air(aqi: Int(n.doubleValue.rounded()), at: at)
    }

    /// WMO weather codes, as Open-Meteo lists them.
    static func kind(_ code: Int) -> Weather.Kind {
        switch code {
        case 0, 1: return .sun
        case 45, 48: return .fog
        case 51...67, 80...82: return .rain
        case 95...99: return .storm
        case 71...77, 85, 86: return .snow
        default: return .cloud
        }
    }
    static func strength(_ code: Int) -> Double {
        switch code {
        case 51, 53, 56, 61, 71, 77, 80, 85: return 0.3
        case 65, 67, 75, 82, 86, 96...99: return 1
        default: return 0.6
        }
    }
}
