import AppKit
import BlobkinCore
import UserNotifications

/// The focus timer: Pip puts on its glasses, lets only questions through, and cheers at the end.
@MainActor
final class Focus: NSObject {
    /// Running now. Nil when nobody is focusing.
    private(set) var timer: FocusTimer?
    /// Just finished, until the cheer is over or put away.
    private(set) var finished: FocusTimer?
    var onChange: () -> Void = {}, onStart: () -> Void = {}
    private let keep: Bool
    private var tick: Timer?

    /// `keep` remembers a running timer for the next start. Tests and the demo leave no trace.
    init(keep: Bool) {
        self.keep = keep
        super.init()
        if keep, let d = UserDefaults.standard.data(forKey: Key.focus) { timer = try? JSONDecoder().decode(FocusTimer.self, from: d) }
        if let m = number("--focus") { timer = FocusTimer(minutes: 25, end: Date() + m * 60) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(check), name: NSWorkspace.didWakeNotification, object: nil)
    }

    var left: Int? { timer.map { $0.left(at: Date()) } }
    var leftWords: String { left.map { "\($0) min left" } ?? "" }

    func start(_ minutes: Int) { finished = nil; set(FocusTimer(minutes: minutes, from: Date())); onStart(); check() }
    @objc func stop() { set(nil); check() }
    func putAway() { finished = nil; onChange() }

    private func set(_ t: FocusTimer?) {
        timer = t
        guard keep else { return }
        if let t, let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: Key.focus) } else { UserDefaults.standard.removeObject(forKey: Key.focus) }
    }

    /// Looks at the clock, then sleeps until the next minute.
    @objc func check() {
        tick?.invalidate(); tick = nil
        if let t = timer, t.phase(at: Date()) != .running {
            set(nil)
            if t.phase(at: Date()) == .finished { cheer(t) }
        }
        if let t = timer {
            let next = Timer(timeInterval: t.nextChange(at: Date()) + 0.02, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
            RunLoop.main.add(next, forMode: .common)
            tick = next
        }
        onChange()
    }

    private func cheer(_ t: FocusTimer) {
        finished = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in if self?.finished == t { self?.putAway() } }
        let u = UserDefaults.standard, quiet = u.bool(forKey: Key.quiet)
        guard keep else { return }
        if u.bool(forKey: Key.pet) { if !quiet { NSSound(named: "Glass")?.play() } }
        else if u.bool(forKey: Key.notify), Bundle.main.bundleIdentifier != nil {
            // Without the pet there is no bubble, so say it in a notification.
            let c = UNMutableNotificationContent()
            c.title = Self.doneTitle; c.body = Self.done(t)
            if !quiet { c.sound = .default }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus", content: c, trigger: nil))
        } else if !quiet { NSSound(named: "Glass")?.play() }
    }
    static let doneTitle = "Time’s up!"
    static func done(_ t: FocusTimer) -> String { "\(t.minutes) minutes of focus done. Stretch a little!" }

    /// For the pet's menu and the menu bar icon's.
    func addItems(to m: NSMenu) {
        if left != nil { m.addItem(withTitle: "Stop Focusing (\(leftWords))", action: #selector(stop), keyEquivalent: "").target = self; return }
        let sub = NSMenu()
        for n in FocusTimer.choices {
            let i = sub.addItem(withTitle: "\(n) Minutes", action: #selector(choose), keyEquivalent: "")
            i.target = self; i.tag = n
        }
        m.addItem(withTitle: "Focus", action: nil, keyEquivalent: "").submenu = sub
    }
    @objc private func choose(_ i: NSMenuItem) { start(i.tag) }
}
