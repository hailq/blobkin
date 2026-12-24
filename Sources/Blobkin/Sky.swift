import BlobkinCore
import SwiftUI

/// Keeps the weather of the chosen city. Without a city it does nothing at all.
@MainActor
final class Sky: ObservableObject {
    @Published private(set) var city: City?
    @Published private(set) var results: [City] = []
    @Published private(set) var message: String?
    @Published private var latest: Weather?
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
    var now: Weather? { fixed ?? latest.flatMap { Date().timeIntervalSince($0.at) < 3 * 3600 ? $0 : nil } }
    var night: Bool { now.map { !$0.day } ?? !(6..<19).contains(Calendar.current.component(.hour, from: Date())) }

    func start() {
        guard fixed == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 20
        tick()
    }

    private func tick() {
        guard let city, fixed == nil else { return }
        // Every half hour, sooner after a failure.
        let fresh = latest.map { Date().timeIntervalSince($0.at) < 1800 } ?? false
        guard !fresh, Date().timeIntervalSince(tried) > 55 else { return }
        tried = Date()
        Task {
            let data = await load(OpenMeteo.weatherURL(city))
            guard self.city == city, let data, let w = OpenMeteo.weather(data, at: Date()) else { return }
            latest = w
        }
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
        city = c; results = []; message = nil; latest = nil; tried = .distantPast
        UserDefaults.standard.set(try? JSONEncoder().encode(c), forKey: Key.city)
        tick()
    }

    func forget() {
        city = nil; latest = nil; results = []; message = nil
        UserDefaults.standard.removeObject(forKey: Key.city)
    }

    private func load(_ url: URL) async -> Data? {
        guard let (data, answer) = try? await web.data(from: url), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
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
                    Text("Weather").font(.pip(13, .semibold))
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
