import AppKit
import BlobkinCore
import SwiftUI

/// Made-up data for pictures and for trying each mood: Blobkin --demo wave
enum Demo {
    static func snapshot(_ m: Mood, now: Millis = Date().timeIntervalSince1970 * 1000) -> Snapshot {
        func s(_ name: String, _ state: Session.State, _ detail: String, _ min: Double, _ p: Provider = .claude) -> Session {
            Session(id: name, provider: p, project: name, state: state, detail: detail, since: now - min * minute, last: now, place: p == .claude ? .claudeApp : .codexApp)
        }
        let work = s("docs-site", .working, "Editing files", 6)
        let sessions: [Session]
        switch m {
        case .happy, .nap: sessions = []
        case .focus, .hungry: sessions = [work, s("billing-api", .working, "Working", 21, .codex)]
        case .wave: sessions = [s("storefront", .needs, "Wants to run a command", 3), work]
        case .cheer:
            var done = s("mobile-app", .finished, "Finished", 0.2, .codex)
            done.took = 12 * minute
            sessions = [work, done]
        }
        let used: Double = [.happy: 8, .hungry: 86, .nap: 100][m] ?? 42
        let week = [[210, 90], [340, 120], [180, 260], [60, 20], [30, 0], [420, 150], [290, 110]].enumerated().map { DayTokens(start: startOfDay(now, back: 6 - $0), claude: Double($1[0]) * 1000, codex: Double($1[1]) * 1000) }
        return Snapshot(at: now, sessions: sessions, limits: [
            Limit(provider: .claude, label: "5 hours", used: used, resetsAt: now + 140 * minute, window: 5 * hour, at: now, estimated: true),
            Limit(provider: .claude, label: "Week", used: 31, resetsAt: now + 3 * day, window: 7 * day, at: now),
            Limit(provider: .codex, label: "5 hours", used: m == .nap ? 100 : 35, resetsAt: now + 205 * minute, window: 5 * hour, at: now),
        ], week: week, projects: [("billing-api", 620_000), ("docs-site", 540_000), ("mobile-app", 430_000)].map { ProjectTokens(name: $0.0, output: $0.1) }, active: [.claude, .codex])
    }

    /// Finished a minute ago, and another session goes on.
    static func after() -> Snapshot {
        var s = snapshot(.cheer)
        for i in s.sessions.indices where s.sessions[i].state == .finished { s.sessions[i].since -= minute }
        return s
    }
    /// A long session ended two minutes ago, and nothing else runs.
    static func rested() -> Snapshot {
        var s = snapshot(.cheer)
        s.sessions.removeAll { $0.state == .working }
        for i in s.sessions.indices { s.sessions[i].since -= 2 * minute }
        return s
    }
    /// Work that takes long: one task, one that went silent, or three.
    static func long(_ kind: String, now: Millis = Date().timeIntervalSince1970 * 1000) -> Snapshot {
        var s = snapshot(.happy, now: now)
        s.sessions = (kind == "many" ? [("storefront", 42.0), ("billing-api", 21), ("docs-site", 12)] : [(kind == "silent" ? "billing-api" : "storefront", kind == "silent" ? 26 : 12)]).map {
            var x = Session(id: kind + $0.0, provider: $0.0 == "billing-api" ? .codex : .claude, project: $0.0, state: .working, detail: "Running commands", since: now - 2 * minute, last: kind == "silent" ? now - 11 * minute : now, place: $0.0 == "billing-api" ? .codexApp : .claudeApp)
            x.began = now - $0.1 * minute
            return x
        }
        return s
    }
    /// What happened while nobody was there.
    static func busy(now: Millis = Date().timeIntervalSince1970 * 1000) -> Snapshot {
        var s = snapshot(.wave, now: now)
        s.sessions += [("mobile-app", 1.0), ("docs", 2)].map { Session(id: $0.0, provider: .codex, project: $0.0, state: .finished, detail: "Finished", since: now - $0.1 * minute, last: now, place: .codexApp, took: 12 * minute) }
        return s
    }

    /// Saves pictures of the icon, every mood and every page. Used to check the drawings and to build the app icon.
    @available(macOS 13, *) @MainActor static func pictures(to folder: String) {
        func save(_ image: NSBitmapImageRep, _ name: String) { try? image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + "/" + name + ".png")) }
        func rep(_ image: NSImage) -> NSBitmapImageRep { NSBitmapImageRep(data: image.tiffRepresentation!)! }
        let icon = ImageRenderer(content: AppIcon()); save(rep(icon.nsImage!), "icon")
        for f in Friend.allCases { for m in Mood.allCases { save(rep(Blob(friend: f, mood: m, coat: .mint, tiny: true).image(CGSize(width: 24, height: 19), scale: 2)), "bar-\(f)-\(m)") } }
        // Everyone in every mood, hat and kind of weather on one sheet.
        let sheet = ImageRenderer(content: Canvas { g, _ in
            for (row, f) in Friend.allCases.enumerated() {
                func put(_ y: Int, _ x: Int, _ b: Blob, bar: Bool = false) { b.draw(g, in: CGRect(x: x * 150 + (bar ? 50 : 5), y: (row * 3 + y) * 140 + (bar ? 60 : 5), width: bar ? 24 : 140, height: bar ? 19 : 130)) }
                for (x, m) in Mood.allCases.enumerated() { put(0, x, Blob(friend: f, mood: m, coat: .mint, time: 0.6, blink: false)); put(0, x + 6, Blob(friend: f, mood: m, coat: .mint, tiny: true), bar: true) }
                for (x, h) in Hat.allCases.enumerated() { put(1, x, Blob(friend: f, mood: .happy, coat: .pink, hat: h)); put(1, x + 6, Blob(friend: f, mood: .focus, coat: .butter, hat: h)) }
                for (x, k) in Weather.Kind.allCases.enumerated() { for (i, aqi) in [40, 170].enumerated() { put(2, x * 2 + i, Blob(friend: f, mood: i == 0 ? .happy : .wave, coat: .sky, weather: Weather(kind: k, celsius: 9, day: true, at: Date(), air: Air(aqi: aqi, at: Date())))) } }
            }
        }.frame(width: 1800, height: 1260).background(Color(0xe9e4f0)))
        save(rep(sheet.nsImage!), "friends")
        // Every build, workout and friend.
        let gym = ImageRenderer(content: Canvas { g, _ in
            for (row, f) in Friend.allCases.enumerated() { for (y, b) in Build.allCases.enumerated() {
                func put(_ x: Int, _ m: Mood, _ change: (inout Blob) -> Void = { _ in }) {
                    var p = Blob(friend: f, mood: m, coat: [.mint, .pink, .lilac, .sky][y], build: b); change(&p)
                    p.draw(g, in: CGRect(x: x * 150 + 5, y: (row * 4 + y) * 145 + 5, width: 140, height: 135))
                }
                put(0, .happy); put(1, .focus); put(2, .focus) { $0.workout = .run }; put(3, .focus) { $0.workout = .lift }; put(4, .focus) { $0.workout = .bike }; put(5, .happy) { $0.flex = true }
                put(6, .cheer); put(7, .wave); put(8, .nap); put(9, .focus) { $0.workout = Workout.allCases[y % 3]; $0.hat = [.wizard, .crown, .party, .beanie][y] }
                put(10, .happy) { $0.hat = .beanie; $0.weather = Weather(kind: .snow, celsius: -2, day: true, at: Date()) }; put(11, .focus) { $0.workout = .lift; $0.time = 0.1 }
            } }
        }.frame(width: 1800, height: 1740).background(Color(0xe9e4f0)))
        save(rep(gym.nsImage!), "gym")
        // The motion, twelve moments of each round, and how long the pictures for the desktop take.
        let film = ImageRenderer(content: Canvas { g, _ in
            for (y, w) in Workout.allCases.enumerated() { for x in 0..<12 {
                Blob(mood: .focus, coat: .mint, time: Double(x) / 12 * w.seconds, blink: false, build: .strong, workout: w).draw(g, in: CGRect(x: x * 150, y: y * 145 + 5, width: 150, height: 140))
            } }
        }.frame(width: 1800, height: 440).background(Color(0xe9e4f0)))
        save(rep(film.nsImage!), "film")
        for w in Workout.allCases {
            let t = Date()
            for i in 0..<w.frames { _ = Blob(mood: .focus, coat: .mint, time: Double(i) / Double(w.frames) * w.seconds, blink: false, build: .strong, workout: w).image(Pet.size, scale: 2, headroom: Pet.headroom) }
            print("\(w.rawValue): \(w.frames) pictures in \(Int(Date().timeIntervalSince(t) * 1000)) ms, \(Int(Double(w.frames) / w.seconds)) a second")
        }
        // Free time: everyone, and twelve moments of each round.
        let free = ImageRenderer(content: Canvas { g, _ in
            for (y, r) in Pastime.allCases.enumerated() {
                for x in 0..<12 { Blob(mood: .happy, coat: .mint, time: Double(x) / 12 * r.seconds, blink: false, pastime: r).draw(g, in: CGRect(x: x * 150, y: y * 145 + 5, width: 150, height: 140)) }
                for (x, b) in [Blob(friend: .cat, mood: .happy, coat: .pink, pastime: r), Blob(friend: .robot, mood: .happy, coat: .sky, pastime: r), Blob(mood: .happy, coat: .lilac, build: .mighty, pastime: r), Blob(friend: .cat, mood: .happy, coat: .butter, hat: .wizard, build: .strong, pastime: r),
                    Blob(friend: .robot, mood: .happy, coat: .lilac, hat: .beanie, weather: Weather(kind: .snow, celsius: -2, day: true, at: Date()), pastime: r), Blob(mood: .happy, coat: .pink, weather: Weather(kind: .sun, celsius: 25, day: true, at: Date(), air: Air(aqi: 170, at: Date())), pastime: r)].enumerated() {
                    b.draw(g, in: CGRect(x: x * 150, y: (y + 6) * 145 + 5, width: 150, height: 140))
                }
            }
        }.frame(width: 1800, height: 1750).background(Color(0xe9e4f0)))
        save(rep(free.nsImage!), "free")
        for r in Pastime.allCases {
            let t = Date()
            for i in 0..<r.frames { _ = Blob(mood: .happy, coat: .mint, time: Double(i) / Double(r.frames) * r.seconds, blink: false, pastime: r).image(Pet.size, scale: 2, headroom: Pet.headroom) }
            print("\(r.rawValue): \(r.frames) pictures in \(Int(Date().timeIntervalSince(t) * 1000)) ms, \(Int(Double(r.frames) / r.seconds)) a second")
        }
        let watch = ImageRenderer(content: Canvas { g, _ in
            for (y, f) in Friend.allCases.enumerated() { for (x, b) in Build.allCases.enumerated() {
                Blob(friend: f, mood: .happy, coat: Coat.allCases[x], hat: [.none, .crown, .none, .wizard][x], weather: x == 2 ? Weather(kind: .rain, celsius: 9, day: true, at: Date()) : nil, build: b, watch: true).draw(g, in: CGRect(x: x * 230, y: y * 215 + 5, width: 225, height: 210))
            } }
        }.frame(width: 920, height: 650).background(Color(0xe9e4f0)))
        save(rep(watch.nsImage!), "watch")
        for dark in [false, true] {
            let album = ImageRenderer(content: LazyVGrid(columns: Array(repeating: GridItem(.fixed(150)), count: 8), spacing: 6) {
                ForEach(Sticker.allCases) { s in VStack(spacing: 2) { StickerPicture(sticker: s, got: true).frame(width: 140, height: 140); Text(s.title) } }
            }.frame(width: 1300).padding(10).foregroundStyle(dark ? .white : .black).background(Color(dark ? 0x33203f : 0xfff8f3)))
            save(rep(album.nsImage!), "stickers" + (dark ? "-dark" : ""))
        }
        // Many kinds of weather, by day and by night.
        func w(_ k: Weather.Kind, _ feels: Double, _ humidity: Double, _ cover: Double, _ wind: Double, _ strength: Double = 0.6, aqi: Int = 40) -> Weather {
            Weather(kind: k, celsius: feels, day: true, at: Date(), feels: feels, humidity: humidity, cover: cover, wind: wind, strength: strength, air: Air(aqi: aqi, at: Date()))
        }
        let skies: [(String, Weather)] = [("clear", w(.sun, 20, 50, 5, 5)), ("hot", w(.sun, 38, 50, 5, 5)), ("cold, clear", w(.sun, -4, 50, 5, 5)), ("partly cloudy", w(.cloud, 20, 60, 50, 10)),
            ("Hanoi now", w(.cloud, 21.7, 72, 100, 4, aqi: 96)), ("gray, damp", w(.cloud, 16, 97, 100, 5)), ("fog", w(.fog, 12, 99, 100, 3)), ("windy", w(.cloud, 15, 60, 70, 50)),
            ("drizzle", w(.rain, 16, 90, 100, 5, 0.3)), ("heavy rain, wind", w(.rain, 16, 95, 100, 45, 1)), ("storm", w(.storm, 26, 90, 100, 30, 1)), ("snow", w(.snow, -2, 85, 100, 8)),
            ("blizzard", w(.snow, -12, 90, 100, 55, 1)), ("clear, bad air", w(.sun, 20, 50, 5, 5, aqi: 220)), ("gray, bad air", w(.cloud, 18, 80, 100, 5, aqi: 180)), ("hot, humid", w(.cloud, 36, 88, 60, 5))]
        let many = ImageRenderer(content: LazyVGrid(columns: Array(repeating: GridItem(.fixed(300)), count: 4), spacing: 6) {
            ForEach(0..<skies.count * 2, id: \.self) { i in
                let night = i >= skies.count, (title, day) = skies[i % skies.count]
                let now = { var x = day; x.day = !night; return x }()
                Canvas { g, s in Scene(night: night, weather: now).draw(g, s); Blob(mood: .happy, coat: .mint, weather: now).draw(g, in: CGRect(x: 0, y: 16, width: 142, height: 136)) }
                    .frame(width: 300, height: 152).clipped()
                    .overlay(alignment: .bottomTrailing) { Text("\(title): \(now.words(fahrenheit: false))").font(.pip(11)).padding(4).background(Look.card) }
            }
        }.frame(width: 1240))
        save(rep(many.nsImage!), "skies")
        for (m, page, dark) in Mood.allCases.map({ ($0, Page.home, false) }) + [(.focus, .tokens, false), (.focus, .settings, false), (.happy, .outfits, false), (.happy, .stickers, false), (.happy, .stickers, true), (.wave, .home, true), (.focus, .tokens, true)] {
            let host = NSHostingView(rootView: BlobkinWindow(store: Store(demo: snapshot(m), stickers: [.hello, .hat, .cookie, .peek, .done, .both, .focus, .week, .rain, .boop]), page: page, still: true))
            let w = NSWindow(contentRect: CGRect(origin: CGPoint(x: -5000, y: -5000), size: BlobkinWindow.size), styleMask: .borderless, backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            w.contentView = host
            w.orderBack(nil)
            RunLoop.main.run(until: Date() + 0.4)
            let r = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: r)
            save(r, "\(m)-\(page.rawValue)\(dark ? "-dark" : "")")
            w.orderOut(nil)
        }
    }
}
