import Foundation

public struct City: Codable, Equatable, Identifiable, Sendable {
    public var name: String, region: String, lat: Double, lon: Double
    public var id: String { "\(name) \(region) \(lat) \(lon)" }
    public init(name: String, region: String, lat: Double, lon: Double) { self.name = name; self.region = region; self.lat = lat; self.lon = lon }
}

public struct Weather: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case sun, cloud, rain, snow }
    public var kind: Kind, celsius: Double, day: Bool, at: Date
    public init(kind: Kind, celsius: Double, day: Bool, at: Date) { self.kind = kind; self.celsius = celsius; self.day = day; self.at = at }

    /// "14°, bring an umbrella"
    public func words(fahrenheit: Bool) -> String {
        let t = Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded())
        return "\(t)°, " + [.sun: day ? "sunny" : "clear night", .cloud: "cloudy", .rain: "bring an umbrella", .snow: "scarf weather"][kind]!
    }
}

/// The only part of Blobkin that goes online, and only after someone picks a city.
/// open-meteo.com needs no account. It gets the typed name once, then the city's position rounded to about 1 km.
public enum OpenMeteo {
    public static func searchURL(_ name: String) -> URL {
        url("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "4", "language": "en", "format": "json"])
    }
    public static func weatherURL(_ c: City) -> URL {
        url("https://api.open-meteo.com/v1/forecast", ["latitude": "\(c.lat)", "longitude": "\(c.lon)", "current": "temperature_2m,weather_code,is_day"])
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
        return Weather(kind: kind(code.intValue), celsius: t.doubleValue, day: c.number("is_day") != 0, at: at)
    }

    /// WMO weather codes, as Open-Meteo lists them.
    static func kind(_ code: Int) -> Weather.Kind {
        switch code {
        case 0, 1: return .sun
        case 51...67, 80...82, 95...99: return .rain
        case 71...77, 85, 86: return .snow
        default: return .cloud
        }
    }
}
