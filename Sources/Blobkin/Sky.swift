import BlobkinCore
import SwiftUI

/// Keeps the weather and air quality of the chosen city. Without a city it does nothing at all.
@MainActor
final class Sky: ObservableObject {
    @Published private(set) var city: City?
    @Published private(set) var results: [City] = []
    @Published private(set) var message: String?
    @Published private var latest: Weather?
    @Published private var air: Air?
    private var tried = Date.distantPast, timer: Timer?
    private let fixed: Weather?
    private let web: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    /// `fixed` is made-up weather for pictures: --weather rain
    init(fixed: Weather? = nil) {
        self.fixed = fixed
        if fixed != nil { city = City(name: "London", region: "England", lat: 0, lon: 0) }
        else if let d = UserDefaults.standard.data(forKey: Key.city) { city = try? JSONDecoder().decode(City.self, from: d) }
    }

    /// Old weather is worse than none, for example after a day offline.
    var now: Weather? {
        if let fixed { return fixed }
        func fresh(_ at: Date) -> Bool { Date().timeIntervalSince(at) < 3 * 3600 }
        guard var w = latest, fresh(w.at) else { return nil }
        w.air = air.flatMap { fresh($0.at) ? $0 : nil }
        return w
    }
    var night: Bool { now.map { !$0.day } ?? !(6..<19).contains(Calendar.current.component(.hour, from: Date())) }

    func start() {
        guard fixed == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 20
        tick()
    }

    private func tick() {
        guard let city, fixed == nil, Date().timeIntervalSince(tried) > 55 else { return }
        // Every half hour, sooner after a failure. Each of the two still works when the other does not answer.
        func old(_ at: Date?) -> Bool { at.map { Date().timeIntervalSince($0) > 1800 } ?? true }
        let weather = old(latest?.at), air = old(self.air?.at)
        guard weather || air else { return }
        tried = Date()
        if weather { Task {
            if let w = await load(OpenMeteo.weatherURL(city)).flatMap({ OpenMeteo.weather($0, at: Date()) }), self.city == city { latest = w }
        } }
        if air { Task {
            if let a = await load(OpenMeteo.airURL(city)).flatMap({ OpenMeteo.air($0, at: Date()) }), self.city == city { self.air = a }
        } }
    }

    func search(_ text: String) {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count > 1 else { return }
        results = []; message = "Looking…"
        Task {
            let found = await load(OpenMeteo.searchURL(String(name.prefix(80)))).flatMap(OpenMeteo.cities)
            results = found ?? []
            message = found == nil ? "The weather service did not answer. Please try again" : found!.isEmpty ? "I can’t find that city" : nil
        }
    }

    func pick(_ c: City) {
        city = c; results = []; message = nil; latest = nil; air = nil; tried = .distantPast
        UserDefaults.standard.set(try? JSONEncoder().encode(c), forKey: Key.city)
        tick()
    }

    func forget() {
        city = nil; latest = nil; air = nil; results = []; message = nil
        UserDefaults.standard.removeObject(forKey: Key.city)
    }

    private func load(_ url: URL) async -> Data? {
        guard let (data, answer) = try? await web.data(from: url), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

extension Weather {
    var symbol: String {
        switch kind {
        case .sun: day ? "sun.max.fill" : "moon.fill"
        case .cloud: windy ? "wind" : partly ? (day ? "cloud.sun.fill" : "cloud.moon.fill") : "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .rain: "umbrella.fill"
        case .storm: "cloud.bolt.rain.fill"
        case .snow: "snowflake"
        }
    }
}

/// The city's weather and air on the Home page.
struct SkyCard: View {
    var city: City, weather: Weather
    private static let colors: [UInt32] = [0x3fae6b, 0xe8b82e, 0xf08a3c, 0xd9445c, 0x8f5bbd, 0x7a2e3e]

    var body: some View {
        let f = Locale.current.measurementSystem == .us, more = weather.more(fahrenheit: f), air = weather.air(miles: f)
        let dry = { var w = weather; w.air = nil; return w }() // the air has its own line below
        VStack(alignment: .leading, spacing: 7) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline) {
                    Text(city.name).font(.pip(14, .semibold)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(dry.words(fahrenheit: f)).font(.pip(12, .semibold)).layoutPriority(1)
                }
                if !more.isEmpty { Text(more).font(.pip(12)).foregroundStyle(Look.soft) }
                if !air.isEmpty { Text(air).font(.pip(12)).foregroundStyle(Look.soft) }
            }
            if let a = weather.air {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Air").font(.pip(12, .semibold))
                        HStack(spacing: 3) {
                            ForEach(0..<6, id: \.self) { i in Capsule().fill(Color(Self.colors[i]).opacity(i == a.level.rawValue ? 1 : 0.25)).frame(height: i == a.level.rawValue ? 9 : 5) }
                        }
                        .accessibilityHidden(true)
                        Text("\(a.aqi), \(a.title)").font(.pip(12, .semibold)).fixedSize()
                    }
                    Text(a.advice).font(.pip(12)).foregroundStyle(Look.soft)
                }
                .help("US air quality index. Up to 50 is good, above 150 is unhealthy")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 9)
        .background(Look.tile, in: RoundedRectangle(cornerRadius: 16)).accessibilityElement(children: .combine)
    }
}

/// Type a city, pick it from the list, or forget it again.
struct CityPicker: View {
    @ObservedObject var sky: Sky
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Weather and air").font(.pip(13, .semibold))
                    Text(sky.city.map { "In \($0.name)" + ($0.region.isEmpty ? "" : ", \($0.region)") } ?? "Looked up at open-meteo.com")
                        .font(.pip(12)).foregroundStyle(Look.soft).lineLimit(1)
                }
                Spacer(minLength: 8)
                if sky.city != nil { Pill("Forget") { sky.forget() } }
                else {
                    TextField("City", text: $text).textFieldStyle(.plain).font(.pip(13)).padding(.horizontal, 10).frame(width: 92, height: 28)
                        .background(Look.tile, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Look.line))
                        .onSubmit { sky.search(text) }
                }
            }
            if let m = sky.message { Text(m).font(.pip(12)).foregroundStyle(Look.soft) }
            ForEach(sky.results) { c in
                Button { sky.pick(c); text = "" } label: {
                    HStack(spacing: 4) { Text(c.name).font(.pip(12, .semibold)); Text(c.region).font(.pip(12)).foregroundStyle(Look.soft); Spacer(minLength: 0) }
                        .lineLimit(1).padding(.horizontal, 10).frame(minHeight: 26).background(Look.tile, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
