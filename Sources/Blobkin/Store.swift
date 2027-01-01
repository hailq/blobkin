import AppKit
import CoreServices
import BlobkinCore
import SwiftUI
import UserNotifications

enum Key {
    static let coat = "coat", exact = "exact", quiet = "quiet", notify = "notify", name = "name"
    static let focus = "focus", askedNotify = "askedNotify", helperNo = "helperNo", helperNoAt = "helperNoAt", wantsUpdates = "wantsUpdates", updatesDecided = "updatesDecided"
    static let friend = "friend", hat = "hat", dressUp = "dressUp", greeted = "greeted", confetti = "confetti", born = "born", city = "city", askedPlace = "askedPlace", pet = "pet", petX = "petX", petY = "petY", petEdge = "petEdge", drags = "drags", askedPet = "askedPet", muscle = "muscle", build = "build", muted = "muted", hinted = "hinted", longTasks = "longTasks", album = "album", friendsMet = "friendsMet"
    static let tricks = "tricks", present = "present", presentOffered = "presentOffered", version = "version", opinion = "opinion"
    /// `drags` once someone knows how to shoo Pip.
    static let knowsShaking = 9
    /// The step of the first run, past the last one when it is over.
    static let welcome = "welcome"
    /// Put away with "Got it": the hint on how to see that provider's cookies.
    static func hint(_ p: Provider) -> String { "hint-\(p.rawValue)" }
}

/// A test flag with a number, like --wind 45.
func number(_ flag: String) -> Double? { option(flag).flatMap(Double.init) }

/// Watches the files, keeps the latest snapshot, and tells you when a session needs you.
@MainActor
final class Store: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var dismissed: Set<String> = []
    @Published var notificationsBlocked = false
    var onChange: () -> Void = {}

    let sky: Sky, focus: Focus, updates: Updates, gym: Gym, album: Album, free: FreeTime, tricks: Tricks, post: Post
    /// Projects someone does not want to hear about.
    @Published private(set) var muted: [String]
    private var runs = LongRuns(), pretended = 0.0
    private var demo: Snapshot?
    private let queue = DispatchQueue(label: "pip.engine", qos: .utility)
    private var engine: Engine?
    private let places = Engine.Places()
    /// Whether Blobkin's helper is part of Claude Code's settings. Nil without Claude Code, and in the demo.
    @Published private(set) var helperOn: Bool?
    @Published private(set) var helperProblem: String?
    private var stream: FSEventStreamRef?, timer: Timer?
    private var scanning = false, again = false
    private var announced = Set<String>(), started = Date().timeIntervalSince1970 * 1000
    private var lastTerminal: String?

    init(demo: Snapshot? = nil, stickers: [Sticker]? = nil) {
        self.demo = demo
        let night = option("--weather")?.hasSuffix("-night") == true
        let kind = option("--weather").flatMap { Weather.Kind(rawValue: $0.replacingOccurrences(of: "-night", with: "")) }
        sky = Sky(fixed: kind.map {
            let feels = number("--feels") ?? ($0 == .snow ? -3 : 13)
            return Weather(kind: $0, celsius: feels + 1, day: !night, at: Date(), feels: feels, low: feels - 4, high: feels + 3, rain: $0 == .sun ? 5 : 80, humidity: number("--humidity") ?? 60,
                           cover: number("--cover"), wind: number("--wind") ?? 8, strength: number("--strength") ?? 0.6, air: number("--air").map { Air(aqi: Int($0), at: Date()) })
        })
        focus = Focus(keep: demo == nil)
        updates = Updates(demo: demo != nil, fixed: option("--update"))
        gym = Gym(keep: demo == nil)
        album = Album(keep: demo == nil, some: stickers)
        free = FreeTime()
        tricks = Tricks(keep: demo == nil)
        post = Post(keep: demo == nil)
        muted = option("--muted").map { [$0] } ?? (demo == nil ? UserDefaults.standard.stringArray(forKey: Key.muted) ?? [] : [])
        super.init()
        snapshot = demo
        if demo != nil, let h = option("--helper") { helperOn = h == "on" } // on, off, or other: off but not needed
        gym.onTry = { [weak self] in self?.free.stop() }
        free.onTry = { [weak self] in self?.gym.stop() }
        updates.onChange = { [weak self] in self?.objectWillChange.send(); self?.onChange() }
        updates.onWindow = { [weak self] in self?.onShow() }
        focus.onChange = { [weak self] in self?.objectWillChange.send(); self?.onChange() }
    }

    func start() {
        // Notifications need a real app bundle. The bare program (used for tests) goes without.
        if Bundle.main.bundleIdentifier != nil { UNUserNotificationCenter.current().delegate = self }
        focus.check()
        guard demo == nil else { return }
        sky.start()
        if let program = Self.helperProgram { Helper(places).update(from: program) }
        checkHelper()
        engine = Engine(places)
        watch(places.watched)
        // A slow tick for everything that changes with time alone: minutes, refills, midnight.
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        timer?.tolerance = 5
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if let id, Self.terminals.contains(id) { self?.lastTerminal = id } }
        }
        refresh()
    }

    func refresh() {
        guard let engine else { return }
        if scanning { again = true; return }
        scanning = true
        queue.async {
            let s = engine.collect()
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self.scanning = false
                var s = s
                // This clock stands still while the Mac sleeps.
                self.runs.look(&s.sessions, now: s.at, awake: ProcessInfo.processInfo.systemUptime * 1000)
                self.snapshot = s
                self.announce(s)
                // Back to work on time, not only with the next slow tick.
                if self.mood == .cheer, let last = self.visible.filter({ $0.state == .finished }).map(\.since).max(), case let rest = Mood.quickCheer - (s.at - last), rest > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + rest / 1000 + 0.2) { [weak self] in self?.refresh() }
                }
                self.onChange()
                if self.again { self.again = false; self.refresh() }
            } }
        }
    }

    private func watch(_ folders: [String]) {
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            let store = Unmanaged<Store>.fromOpaque(info!).takeUnretainedValue()
            MainActor.assumeIsolated { store.refresh() }
        }
        stream = FSEventStreamCreate(nil, callback, &context, folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        if let stream { FSEventStreamSetDispatchQueue(stream, .main); FSEventStreamStart(stream) }
    }

    // MARK: Blobkin's helper in Claude Code

    /// The copy that ships inside the app, or next to the bare program when testing.
    private static var helperProgram: String? {
        [Bundle.main.bundlePath + "/Contents/Helpers/blobkin-helper", (Bundle.main.executablePath! as NSString).deletingLastPathComponent + "/blobkin-helper"]
            .first(where: FileManager.default.isExecutableFile)
    }
    /// Tests change what the demo shows.
    func pretend(_ s: Snapshot) {
        var s = s
        if args.contains("--long") { pretended += 6 * minute; runs.look(&s.sessions, now: s.at, awake: pretended) }
        demo = s; snapshot = s; onChange()
    }
    /// After how many minutes Pip mentions a long task. 0 is never.
    static var longTasks: Int { UserDefaults.standard.object(forKey: Key.longTasks) == nil ? 10 : UserDefaults.standard.integer(forKey: Key.longTasks) }
    /// A task that takes long or went silent, if it is time to say so. Asking counts as saying.
    func longNews() -> LongRuns.News? { runs.news(heard, first: Double(Self.longTasks) * minute) }
    var isDemo: Bool { demo != nil }
    var hasCodex: Bool { FileManager.default.fileExists(atPath: (places.codex as NSString).deletingLastPathComponent) }
    /// Whether Pip may ask now if it does a good job: only in a calm moment, and not while someone is just starting or unpacking.
    var asksOpinion: Bool {
        guard [.happy, .cheer].contains(mood), waiting == 0, focus.timer == nil, focus.finished == nil, tricks.present.isEmpty, Welcome.over(UserDefaults.standard.integer(forKey: Key.welcome)) || isDemo else { return false }
        return post.asks && (isDemo || post.rehearsed || Date().timeIntervalSince1970 * 1000 - started > 30 * minute)
    }
    /// Without any notes Pip cannot hear questions, so it offers its helper.
    var offerHelper: Bool { helperOn == false && !(isDemo ? option("--helper") == "other" : places.hasCockpit) }
    /// "Only a few Claude cookies left."
    var lowWords: String? { snapshot?.hungriest(at: now) == nil ? nil : hungryWords }
    var hungryWords: String {
        guard let h = snapshot?.hungriest(at: now) else { return "Only a few cookies left." }
        return h.left < 1 ? "\(h.provider.name) is out of cookies." : "Only a few \(h.provider.name) cookies left."
    }
    /// What to do when a provider is here but its limits are not. Nil when it is not on this Mac.
    func hint(_ p: Provider) -> (title: String, text: String)? {
        let active = snapshot?.active.contains(p) == true
        switch p {
        case .claude:
            guard active || helperOn != nil else { return nil }
            if offerHelper { return ("I can’t see Claude’s cookies yet", "My helper would show me. Right-click my icon in the menu bar to add it.") }
            return ("I can’t see Claude’s cookies yet", "Open a new terminal window, start claude and say hi. The desktop app doesn’t tell me, so I need this now and then.")
        case .codex:
            guard active || hasCodex else { return nil }
            return ("I can’t see Codex’s cookies yet", active ? "They should come with its next answer." : "Give Codex a task on this Mac, and they’ll show up. There’s nothing to set up.")
        }
    }
    /// Whether to ask now. The helper belongs to Blobkin, so a first no is asked again after a week, and a second one counts for good.
    var asksForHelper: Bool {
        guard offerHelper else { return false }
        let u = UserDefaults.standard, n = u.integer(forKey: Key.helperNo)
        return n == 0 || n == 1 && Date().timeIntervalSince1970 - u.double(forKey: Key.helperNoAt) > 7 * 86400
    }
    func declineHelper(forGood: Bool = false) {
        let u = UserDefaults.standard
        u.set(forGood ? 2 : u.integer(forKey: Key.helperNo) + 1, forKey: Key.helperNo)
        u.set(Date().timeIntervalSince1970, forKey: Key.helperNoAt)
        objectWillChange.send()
    }

    /// For the menu of the menu bar icon: only here can it be removed, and asked for again.
    func addHelperItem(to m: NSMenu) {
        if helperOn == true { m.addItem(withTitle: "Remove Claude Helper…", action: #selector(removeHelper), keyEquivalent: "").target = self }
        else if offerHelper { m.addItem(withTitle: "Add Claude Helper…", action: #selector(askAgain), keyEquivalent: "").target = self }
    }
    var onAsk: () -> Void = {}
    /// The question in the window explains what the helper does.
    @objc func askAgain() { UserDefaults.standard.removeObject(forKey: Key.helperNo); objectWillChange.send(); onAsk() }
    @objc private func removeHelper() {
        let a = NSAlert()
        a.messageText = "Remove the Claude helper?"
        a.informativeText = "Pip won’t hear Claude’s questions or see its cookies any more. Everything else in Claude Code’s settings stays as it is."
        a.addButton(withTitle: "Remove"); a.addButton(withTitle: "Keep It")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        takeOutHelper()
        guard let p = helperProblem else { return }
        let b = NSAlert(); b.messageText = "The helper is still there"; b.informativeText = p + "."; b.runModal()
    }
    func takeOutHelper() { setHelper(false); if helperOn != true { declineHelper(forGood: true) } }

    /// The settings can also change outside Blobkin.
    func checkHelper() {
        guard demo == nil else { return }
        let h = Helper(places), on = h.possible ? h.isOn : nil
        guard on != helperOn else { return }
        helperOn = on
        if engine != nil { engine = Engine(places); refresh() } // the notes now come from another folder
    }

    func setHelper(_ on: Bool) {
        helperProblem = nil
        if isDemo { helperOn = on; return } // made up, so nothing real changes
        do {
            if on { try Helper(places).add(from: Self.helperProgram ?? "") } else { try Helper(places).remove() }
        } catch Helper.Problem.missing { helperProblem = "Part of Blobkin is missing. Please install it again"
        } catch Helper.Problem.changed { helperProblem = "Claude’s settings just changed. Please try again"
        } catch { helperProblem = "I can’t read or save Claude’s settings, so I left them alone" }
        checkHelper()
    }

    // MARK: What the window shows

    var now: Millis { demo?.at ?? Date().timeIntervalSince1970 * 1000 }

    /// Everything except the muted projects. For Pip, those do not exist.
    var heard: [Session] { (snapshot?.sessions ?? []).filter { !muted.contains($0.project) } }
    func mute(_ project: String, _ on: Bool) {
        muted.removeAll { $0 == project }
        if on { muted.append(project) }
        if !isDemo { UserDefaults.standard.set(muted, forKey: Key.muted) }
        if let s = snapshot { announce(s) } // takes back a notification that is still there
        onChange()
    }

    /// Sessions worth a line: waiting, working, or finished within the last hour and not put away.
    var visible: [Session] {
        heard.filter { s in
            switch s.state {
            case .needs, .working: return !dismissed.contains(Self.key(s))
            case .finished: return now - s.since < hour && !dismissed.contains(Self.key(s))
            case .idle: return false
            }
        }
    }
    var waiting: Int { visible.filter { $0.state == .needs && !$0.limitReached }.count }

    var mood: Mood {
        guard var s = snapshot else { return .nap }
        s.sessions = visible
        let mood = Mood(s, now: now)
        if gym.trying, mood != .wave, focus.timer == nil { return .focus }
        if free.trying, mood != .wave, focus.timer == nil { return .happy }
        // Questions always win. Everything else waits until the focus timer is done.
        if mood == .wave { return mood }
        return focus.timer != nil ? .focus : focus.finished != nil ? .cheer : mood
    }

    /// What Pip trains right now. While someone focuses with the timer it stays at the desk, too.
    var workout: Workout? { mood == .focus && focus.timer == nil ? gym.workout : nil }
    /// A long piece of work was finished: time to show some muscle.
    var victory: Bool { mood == .cheer && focus.finished == nil && visible.contains { Muscle.counts($0) && now - $0.since < Leisure.flex } }
    /// What Pip does with its free time right now.
    var pastime: Pastime? {
        guard [.happy, .cheer].contains(mood), focus.timer == nil, focus.finished == nil, !victory, let p = free.pastime else { return nil }
        // On Lunar New Year the hands are full: Pip holds an envelope for you.
        if Together.special == .lunarNewYear, !free.trying, ![.rest, .doze].contains(p) { return nil }
        return p
    }

    static func key(_ s: Session) -> String { "\(s.id)@\(Int(s.since))" }
    func dismiss(_ s: Session) { dismissed.insert(Self.key(s)); onChange() }

    // MARK: Bringing the right app forward

    private static let terminals = ["com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "net.kovidgoyal.kitty",
                                    "com.github.wez.wezterm", "org.alacritty", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed"]

    /// The app a session runs in. For terminals, the one used last, because the logs do not say which.
    func app(for s: Session) -> URL? {
        let id: String?
        switch s.place {
        case .claudeApp: id = "com.anthropic.claudefordesktop"
        case .codexApp: id = "com.openai.codex"
        case .terminal:
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            id = lastTerminal.flatMap { running.contains($0) ? $0 : nil } ?? Self.terminals.first(where: running.contains)
        case nil: id = nil
        }
        return id.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    }

    /// Closes the window after "Show me", so it does not cover the app it opens.
    var onShow: () -> Void = {}

    func show(_ s: Session) {
        if s.state == .finished { dismiss(s) }
        guard let url = app(for: s) else { return }
        album.add(.door)
        onShow()
        func open() { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
        guard let link = Doorway.link(s) else { open(); return }
        NSWorkspace.shared.open([link], withApplicationAt: url, configuration: .init()) { _, problem in
            if problem != nil { DispatchQueue.main.async { MainActor.assumeIsolated { open() } } }
        }
    }

    // MARK: Notifications

    private func announce(_ s: Snapshot) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current(), on = UserDefaults.standard.bool(forKey: Key.notify)
        let waiting = s.sessions.filter { !muted.contains($0.project) && $0.state == .needs && !$0.limitReached }
        let keys = Set(waiting.map(Self.key)), answered = announced.subtracting(keys)
        if !answered.isEmpty { center.removeDeliveredNotifications(withIdentifiers: Array(answered)) }
        announced.formIntersection(keys)
        guard on else { return }
        for q in waiting where q.since > started && !announced.contains(Self.key(q)) {
            // Questions answered within a few seconds are not worth a tap on the shoulder.
            let age = s.at - q.since
            if age < 3000 { DispatchQueue.main.asyncAfter(deadline: .now() + (3100 - age) / 1000) { [weak self] in self?.refresh() }; continue }
            announced.insert(Self.key(q))
            let c = UNMutableNotificationContent()
            c.title = "\(q.name) needs you"
            c.body = q.detail
            c.userInfo = ["session": q.id]
            if !UserDefaults.standard.bool(forKey: Key.quiet) { c.sound = .default }
            center.add(UNNotificationRequest(identifier: Self.key(q), content: c, trigger: nil))
        }
    }

    /// Asks macOS for permission. Only ever called from the button or switch in the window.
    func enableNotifications() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                UserDefaults.standard.set(ok, forKey: Key.notify)
                self.notificationsBlocked = !ok
            } }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.content.userInfo["session"] as? String
        await MainActor.run { if let s = snapshot?.sessions.first(where: { $0.id == id }) { show(s) } }
    }
}
