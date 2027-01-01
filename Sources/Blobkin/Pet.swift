import AppKit
import Combine
import BlobkinCore
import SwiftUI

/// Pip as it is right now: mood, color, hat and weather, moving unless told to be quiet.
struct LivePip: View {
    @ObservedObject var store: Store
    @ObservedObject var sky: Sky
    @ObservedObject var gym: Gym
    var booped: Date?, dizzy = false, moving = true, fps = 30.0, wished = false
    /// Free space above, so a hat is not cut off in a jump.
    var headroom: CGFloat = 0
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint
    @AppStorage(Key.hat) private var hat = Hat.none
    @AppStorage(Key.quiet) private var quiet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = moving && !quiet && !reduceMotion, hat = Together.hat(hat)
        let day = Together.special, year = Together.year
        TimelineView(.animation(minimumInterval: 1 / fps, paused: !moving)) { time in
            Canvas { g, s in
                // On New Year's Eve the horn sounds now and then. Four breaths, so the body moves on smoothly.
                let beat = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Blob.toot * 4)
                let blows = day == .newYearsEve && moving && !dizzy && [.happy, .cheer].contains(store.mood) && beat < Blob.toot
                let hop = booped.map { min(1, time.date.timeIntervalSince($0) / 0.5) } ?? 1
                Blob(friend: friend, mood: dizzy || (hop < 1 && store.workout != nil) ? .happy : store.mood, coat: coat, time: moving ? blows ? beat : time.date.timeIntervalSinceReferenceDate : nil, hop: moving && hop < 1 ? max(0, hop) : 0, hat: hat, weather: sky.now, dizzy: dizzy, mouth: blows ? .blow : nil, year: day == .newYear ? year : nil, envelope: day == .lunarNewYear ? (wished ? .open : .closed) : nil, build: gym.build, workout: hop > 0 && hop < 1 ? nil : store.workout, flex: store.victory || (hop < 1 && gym.build > .soft), pastime: dizzy ? nil : store.pastime)
                    .draw(g, in: CGRect(x: 0, y: headroom, width: s.width, height: s.height - headroom))
            }
        }
    }

    @MainActor static func giggle(_ n: Int, asleep: Bool = false) -> String {
        let name = UserDefaults.standard.string(forKey: Key.name) ?? ""
        return asleep ? "Five more minutes…" : ["Boop!", "Hee hee!", "I’m \(name.isEmpty ? "Pip" : name)!", "Again, again!"][n % 4]
    }
}

/// Pip on the desktop: drag to move, click to boop, right-click for the menu. It never takes the keyboard.
@MainActor
final class Pet: NSObject {
    static let headroom: CGFloat = 28, size = CGSize(width: 150, height: 143 + headroom)

    /// Someone can see it. A covered or hidden pet stands still.
    private var seen = true, view: PetView?, skyWatch: AnyCancellable?
    private let store: Store, open: (CGRect, Page) -> Void
    private(set) var body: NSPanel?, bubble: NSPanel?
    private var said: Say?, wasHungry = false
    /// What Pip says for a moment, and the question that was already known then. A new question interrupts.
    private var talk: (say: Say, known: String?)?
    /// Which fact comes next while someone keeps clicking.
    private var turn = 0, boops = 0, chatting = false
    private var spin = Spin(), dizzy = false, flexing = false, flexes = 0, machine: String?
    private var tummy = Tummy(), mouth: Blob.Mouth?
    private(set) var treat: Treat?
    private var shake = Shake(), lastPoint: CGPoint?, shooed = Date.distantPast, travelling = false
    /// Where Pip hides. It looks out unless something needs you, and `peeks` is how it stands right now.
    private(set) var edge = Shoo.Edge(rawValue: UserDefaults.standard.string(forKey: Key.petEdge) ?? "") { didSet { UserDefaults.standard.set(edge?.rawValue, forKey: Key.petEdge) } }
    /// The trick Pip shows right now, and what comes when it has hopped out for that.
    private var act: Trick?, acts = 0, visiting = false, debut: (() -> Void)?, staged = false
    private var box: Treat?
    /// New Year: the horn, when it sounds next, and how many wishes were read.
    private var blowing = false, nextToot = Date.distantPast, wishes = Int.random(in: 0..<8), confetti: NSPanel?
    private var tidings = Tidings(), absence = Absence(), told = Set<String>()
    /// Where the window is, so Pip can hop out of it when it is let out.
    var doorway: () -> CGRect? = { nil }
    private(set) var peeks = false
    /// Which way Pip leans in the picture: behind the edge, or held against it.
    private var tilt: Shoo.Edge?
    private var clock: Timer?, swing = Swing(), carried = false, lastX: CGFloat = 0, twist = 0.0, plop = false
    /// On the way, in the hand or just landing. One picture is enough then, and quick to draw.
    private var onTheMove: Bool { travelling || carried || plop }
    private var wantsPeek: Bool { edge != nil && question == nil && store.focus.finished == nil }

    init(store: Store, open: @escaping (CGRect, Page) -> Void) {
        self.store = store; self.open = open
        super.init()
        store.focus.onStart = { [weak self] in
            guard let self, body != nil else { return }
            chatting = false
            say(Say(title: "Glasses on!", text: "\(store.focus.timer?.minutes ?? 0) minutes of focus. I’ll only speak up for questions."), for: 5)
        }
        skyWatch = store.sky.objectWillChange.sink { [weak self] in self?.changed() }
        let c = NotificationCenter.default
        c.addObserver(self, selector: #selector(changed), name: .NSProcessInfoPowerStateDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(slept), name: NSWorkspace.willSleepNotification, object: nil)
        c.addObserver(self, selector: #selector(changed), name: UserDefaults.didChangeNotification, object: nil)
        c.addObserver(self, selector: #selector(screens), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }
    /// Which picture is on screen this moment, for tests.
    var frame: String { "\(seen ? "seen" : "covered") \(view?.current ?? -1)/\(view?.pictures.count ?? 0)" }
    var saying: String? { bubble?.isVisible == true ? said.map { [$0.title, $0.text, $0.button.map { "[\($0)]" }, $0.also.map { "[\($0)]" }].compactMap { $0 }.joined(separator: " | ") } : nil }
    var twoButtons: Bool { said?.also != nil }
    /// The picture itself, for tests.
    var portrait: CGImage? { blowing ? view.flatMap { $0.pictures.isEmpty ? nil : $0.pictures[$0.pictures.count / 2] } : view?.pictures.last }
    var live: CGImage? { view?.live }

    @objc nonisolated private func changed() { DispatchQueue.main.async { MainActor.assumeIsolated { self.update() } } }
    @objc private func screens() {
        guard let b = body else { return }
        let s = stage(b)
        // The edge may be gone, or be between two screens now.
        if let e = edge, Shoo.edge(b.frame, screen: s.screen, area: s.area, others: s.others) != e { edge = nil }
        halt()
        if peeks, let e = edge { b.setFrameOrigin(hideout(e, b.frame, s)) } else { b.setFrameOrigin(Self.onScreen(b.frame.origin)) }
        update()
    }

    func update() {
        guard UserDefaults.standard.bool(forKey: Key.pet) || visiting else {
            if body != nil { halt(); carried = false; act = nil; putAway(); takeBox(); mouse.forEach(NSEvent.removeMonitor); mouse = []; bubble?.orderOut(nil); body?.orderOut(nil); body?.contentView = nil; view = nil; bubble = nil; body = nil; said = nil }
            return
        }
        if body == nil { show() }
        welcomeBack()
        tell()
        if wantsPeek != peeks { settle() } else { paint() }
        let hungry = store.mood == .hungry
        if hungry, !wasHungry, edge == nil { say(Say(text: "Psst. \(store.hungryWords)"), for: 20) }
        wasHungry = hungry
        greet()
        toot()
        present()
        clockIn()
        grow()
        shrink()
        stick()
        wonder()
        speak()
    }

    /// Tells about new stickers when nothing else is going on and someone is there. Behind the edge it waits.
    private func stick() {
        guard let n = store.album.news, Welcome.over(UserDefaults.standard.integer(forKey: Key.welcome)) || store.isDemo, talk == nil, words == nil, !peeks, !travelling, !carried,
              treat == nil, store.focus.timer == nil, !UserDefaults.standard.bool(forKey: Key.quiet), Self.idle < Absence.back else { return }
        store.album.told()
        say(Say(title: n.title, text: n.text, button: "Open the album"), for: 10)
    }

    /// "Am I a good blob?" Once. Whoever does not answer finds the question in the window for the rest of the day.
    private func wonder() {
        guard store.post.opinion == .open, store.asksOpinion, question == nil, talk == nil, words == nil, !peeks, !travelling, !carried, treat == nil, act == nil, !visiting, !dizzy,
              !UserDefaults.standard.bool(forKey: Key.quiet), Self.idle < Absence.back else { return }
        store.post.asked()
        say(Say(title: Post.question, text: "You’ve known me for a while now.", button: Post.yes, also: Post.soSo), for: 20)
    }
    /// A preview's menu item.
    @objc private func rehearseQuestion() { store.post.rehearse(); if talk != nil { quiet() }; update() }

    /// Seconds since the last key or movement. Tests decide it themselves.
    static var pretendIdle = 0.0
    private static var idle: Double { testing ? pretendIdle : CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
    private static var locked: Bool { !testing && (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true }
    @objc private func slept() { absence.leave(at: Date()) }

    /// Back at the Mac after a while: everything in one sentence, not one bubble after another.
    private func welcomeBack() {
        if Self.locked { absence.leave(at: Date()); return }
        guard let left = absence.look(idle: Self.idle, at: Date()), !UserDefaults.standard.bool(forKey: Key.quiet), store.focus.timer == nil, store.focus.finished == nil else { return }
        let done = store.visible.filter { $0.state == .finished && $0.since > left.timeIntervalSince1970 * 1000 }
        guard let words = Absence.words(finished: done.count, asking: store.waiting) else { return }
        told.formUnion(done.map(Store.key))
        if edge != nil { tidings.know(finished: done.map(Store.key)) }
        say(Say(title: "Welcome back!", text: words, button: "Open Blobkin"), for: 12)
    }
    private func finished(_ d: Session) -> Say {
        let there = store.app(for: d) != nil
        return Say(title: d.name, text: d.doneWords, button: there ? "Show me" : "Got it", also: there ? "Got it" : nil, session: d)
    }

    /// While Pip hides, news shows up in a bubble next to it for a moment. Pip stays where it is.
    private func tell() {
        guard store.snapshot != nil else { return }
        let done = store.visible.filter { $0.state == .finished }, calm = store.focus.timer == nil && store.focus.finished == nil && question == nil
        let quiet = UserDefaults.standard.bool(forKey: Key.quiet)
        if edge == nil || quiet {
            // Out here everything is said the usual way, and in quiet mode nothing is.
            if calm || quiet { tidings.know(finished: done.map(Store.key), low: store.lowWords) }
            return
        }
        guard talk == nil, peeks, !travelling, !carried else { return }
        // Nobody is there to hear it: later, then.
        let here = Self.idle < Absence.back
        guard calm, here, let next = tidings.next(finished: done.map(Store.key), low: store.lowWords) else { return }
        switch next {
        case .finished(let k): guard let d = done.first(where: { Store.key($0) == k }) else { return }; say(finished(d), for: 8)
        case .low(let words): say(Say(text: "Psst. \(words)"), for: 8)
        }
    }

    /// Something takes long: Pip looks at its watch and says for how long. Also from behind the edge, where only the bubble shows.
    private func clockIn() {
        guard question == nil, talk == nil, !travelling, !carried, treat == nil, !dizzy, store.focus.timer == nil, store.focus.finished == nil, !UserDefaults.standard.bool(forKey: Key.quiet),
              Self.idle < Absence.back, Welcome.over(UserDefaults.standard.integer(forKey: Key.welcome)) || store.isDemo, let n = store.longNews() else { return }
        store.tricks.know(.watch)
        let there = n.session.map { store.app(for: $0) != nil }
        say(Say(title: n.title, text: n.text, button: there == nil ? "Open Blobkin" : there! ? "Show me" : "Got it", also: there == false ? nil : "Got it", session: n.session, watch: true), for: 12)
    }

    /// A new build: Pip shows it once, when someone is there and nothing else is going on.
    private func grow() {
        guard let b = store.gym.muscle.news, question == nil, talk == nil, words == nil, !peeks, !travelling, !carried, store.focus.timer == nil, !UserDefaults.standard.bool(forKey: Key.quiet),
              Self.idle < Absence.back else { return }
        store.gym.shown()
        guard store.gym.build == b else { return } // someone wants Pip to stay as it is
        flex(for: 6)
        say(Say(title: "Look at me!", text: b == .mighty ? "I’m mighty now. Thank you, coach!" : "All that training. I’m \(b.title.lowercased()) now!"), for: 7)
    }
    /// What days off do to the muscles, in time to change it and when it happened. Only when a build is at stake, so it is rare.
    private func shrink() {
        let m = store.gym.muscle, u = UserDefaults.standard
        guard m.workouts > 0 || m.loss != nil, question == nil, talk == nil, words == nil, !peeks, !travelling, !carried, treat == nil, store.focus.timer == nil, !u.bool(forKey: Key.quiet), Self.idle < Absence.back,
              Welcome.over(u.integer(forKey: Key.welcome)) || store.isDemo else { return }
        if let b = m.loss {
            store.gym.shown()
            if store.gym.build == b { say(Say(title: "I’ve been lazy", text: "All that rest! I’m \(b.title.lowercased()) again. One long session, and I’m back at it."), for: 8) }
            return
        }
        let today = startOfDay(store.now, back: 0)
        guard FreeTime.hour >= 16, let less = m.risk(at: store.now), store.gym.build == m.build, u.double(forKey: Key.hinted) != today else { return }
        u.set(today, forKey: Key.hinted)
        say(Say(title: "No workout today?", text: "That’s fine! I’ll just be \(less.title.lowercased()) again tomorrow."), for: 8)
    }
    private func flex(for seconds: Double) {
        flexing = true; flexes += 1
        let mine = flexes
        paint()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in guard let self, flexes == mine else { return }; flexing = false; paint() }
    }

    /// Once on a special day, when someone is at the Mac and nothing else is going on.
    private func greet() {
        let u = UserDefaults.standard
        guard let day = Together.special, store.snapshot != nil, question == nil, talk == nil, !peeks, store.focus.timer == nil, !u.bool(forKey: Key.quiet),
              Self.idle < Absence.back || option("--date") != nil else { return }
        if Together.tried != nil { guard party else { return }; party = false } else {
            let mark = "\(day) \(Calendar.current.component(.year, from: Together.today))"
            guard u.string(forKey: Key.greeted) != mark else { return }
            u.set(mark, forKey: Key.greeted)
        }
        let lunar = day == .lunarNewYear
        say(Say(title: day.title, text: lunar ? "Click my red envelope!" : day.text, envelope: lunar ? .closed : nil), for: lunar ? 12 : 8)
        nextToot = .distantPast
        if Party.due() { celebrate() }
    }

    // MARK: New Year

    private var party = false
    /// Someone picked a day in the preview's menu.
    func rehearse() {
        party = true; blowing = false; nextToot = .distantPast
        if talk != nil { quiet() }
        update()
    }
    /// On New Year's Eve Pip blows its horn every few minutes, and when someone clicks it.
    func toot(now asked: Bool = false) {
        guard Together.special == .newYearsEve, body != nil, lively, asked || nextToot <= Date(), !blowing, !dizzy, mouth == nil, tilt == nil, !peeks, !travelling, !carried, act == nil, talk?.say.watch != true,
              asked || [.happy, .cheer, .focus].contains(store.mood), ![.wave, .nap].contains(store.mood), store.focus.timer == nil, asked || Self.idle < Absence.back else { return }
        blowing = true; nextToot = Date() + 240
        paint()
        DispatchQueue.main.asyncAfter(deadline: .now() + Blob.toot) { [weak self] in self?.blowing = false; self?.paint() }
    }
    /// The envelope shows only when nothing keeps the hands busy.
    var holdsEnvelope: Bool { Together.special == .lunarNewYear && [.happy, .hungry].contains(store.mood) && !peeks && !dizzy && mouth == nil && act == nil && store.pastime == nil || talk?.say.envelope != nil }
    func wish() {
        guard Together.special == .lunarNewYear, !travelling, !dizzy, mouth == nil else { return }
        if lively { view?.play(Touch.move(Friend.chosen, .hat)) }
        chatting = false
        say(Say(title: "For you!", text: SpecialDay.wish(wishes), envelope: .open), for: 7)
        wishes += 1
    }
    private func celebrate() {
        guard let f = body?.frame, confetti == nil else { return }
        let size = CGSize(width: 380, height: 340), p = Self.panel(size)
        p.ignoresMouseEvents = true
        p.contentView = NSHostingView(rootView: Confetti().frame(width: size.width, height: size.height))
        p.setFrameOrigin(CGPoint(x: f.midX - size.width / 2, y: f.minY - 20))
        p.orderFrontRegardless()
        confetti = p
        DispatchQueue.main.asyncAfter(deadline: .now() + Confetti.seconds) { [weak self] in self?.confetti?.orderOut(nil); self?.confetti?.contentView = nil; self?.confetti = nil }
    }
    /// For tests.
    var confettiPanel: NSPanel? { confetti }

    private static func panel(_ size: CGSize) -> NSPanel {
        let p = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.level = .floating; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        return p
    }

    private func show() {
        let p = Self.panel(Self.size), v = PetView(frame: CGRect(origin: .zero, size: Self.size))
        v.pet = self
        p.contentView = v
        view = v
        let u = UserDefaults.standard, main = NSScreen.screens.first?.visibleFrame ?? .zero
        let saved = u.object(forKey: Key.petX) == nil ? CGPoint(x: main.maxX - Self.size.width - 40, y: main.minY + 20) : CGPoint(x: u.double(forKey: Key.petX), y: u.double(forKey: Key.petY))
        p.setFrameOrigin(Self.testing ? CGPoint(x: -9000, y: 200) : Self.onScreen(saved))
        if wantsPeek, let e = edge { peeks = true; tilt = e; p.setFrameOrigin(hideout(e, p.frame, stage(p))) }
        NotificationCenter.default.addObserver(self, selector: #selector(covered), name: NSWindow.didChangeOcclusionStateNotification, object: p)
        p.orderFrontRegardless()
        body = p
        if let door = doorway(), !peeks { comeOut(of: door) }
        // The mouse over other apps, and over Blobkin's own windows. Neither needs a permission.
        if !Self.testing { mouse = [NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in MainActor.assumeIsolated { self?.stir() } },
                 NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] e in MainActor.assumeIsolated { self?.stir() }; return e }].compactMap { $0 } }
        aim()
    }
    private var mouse: [Any] = []
    private func stir() { if absence.since != nil { changed() }; aim() }

    /// Let out for the first time: hops from the window to its place and tells how to get rid of it again.
    private func comeOut(of door: CGRect) {
        guard let b = body else { return }
        let home = b.frame.origin, area = stage(b).area, size = Self.size
        // From the side of the window that is nearer to its place.
        let start = Self.testing ? CGPoint(x: area.minX + 60, y: area.maxY - 300) : Self.onScreen(CGPoint(x: home.x > door.midX ? door.maxX - 20 : door.minX - size.width + 20, y: door.minY + 60), [area])
        let knows = UserDefaults.standard.integer(forKey: Key.drags) >= Key.knowsShaking
        if lively { b.setFrameOrigin(start) }
        go(home) { [weak self] in
            if let d = self?.debut { self?.debut = nil; d(); return }
            self?.say(knows ? Say(text: "Here I am!") : Say(title: "Here I am!", text: "Now shake the pointer over me."), for: knows ? 3 : 12)
        }
    }

    /// Only Pip itself takes clicks. Everything around it, like the room for hats, belongs to the window behind.
    func aim(_ given: CGPoint? = nil, now: Date = Date()) {
        // In tests only the pretend pointer counts. Together with the real one it would look like shaking.
        guard let at = given ?? (Self.testing ? lastPoint : NSEvent.mouseLocation) else { return }
        guard let body, let view, !view.held, !travelling else { return }
        func on(_ p: CGPoint) -> Bool { view.touches(CGPoint(x: p.x - body.frame.minX, y: p.y - body.frame.minY)) }
        let past = !on(at)
        if let l = lastPoint, l != at, !peeks {
            // A fast pointer jumps, so look at the way in between, too.
            let near = body.frame.insetBy(dx: -200, dy: -100).contains(at)
            let crossed = near && (0...8).contains { let k = CGFloat($0) / 8; return on(CGPoint(x: l.x + (at.x - l.x) * k, y: l.y + (at.y - l.y) * k)) }
            if shake.move(at.x, on: crossed, at: now) { lastPoint = at; shoo(now: now); return }
        }
        lastPoint = at
        if body.ignoresMouseEvents != past { body.ignoresMouseEvents = past }
    }
    @objc private func covered() { seen = body?.occlusionState.contains(.visible) == true; paint() }

    private var lively: Bool { !UserDefaults.standard.bool(forKey: Key.quiet) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func paint() {
        let u = UserDefaults.standard
        // Muscles come out at rest, and at the machines only for a proper boop.
        let busy = travelling || carried, watch = words?.watch == true && !dizzy && mouth == nil && tilt == nil && !busy
        let showing = busy ? nil : act, desk = showing == .focus || showing == .workout
        let day = Together.special, holds = busy || showing != nil || tilt != nil ? nil : talk?.say.envelope
        let mouth = mouth ?? (blowing && !busy && !watch && !dizzy && tilt == nil && showing == nil ? .blow : nil)
        let moment = flexing && !watch && !dizzy && mouth == nil && tilt == nil
        let blob = Blob(friend: .chosen, mood: dizzy || mouth != nil || tilt != nil || moment || watch || holds != nil ? .happy : desk ? .focus : showing != nil ? .happy : store.mood, coat: Coat(rawValue: u.string(forKey: Key.coat) ?? "") ?? .mint, hat: tilt != nil ? .none : Together.hat(Hat(rawValue: u.string(forKey: Key.hat) ?? "") ?? .none), weather: tilt != nil ? nil : store.sky.now, dizzy: dizzy, mouth: mouth, year: day == .newYear ? Together.year : nil, envelope: day == .lunarNewYear ? holds ?? .closed : nil, lean: tilt.map { $0 == .left ? 60 : -60 } ?? 0, aloft: busy, build: tilt != nil ? .soft : store.gym.build, workout: busy || watch || holds != nil ? nil : desk ? (showing == .workout ? .lift : nil) : store.workout, flex: moment || store.victory && !watch && showing == nil && holds == nil, watch: watch, pastime: showing == nil && holds == nil ? store.pastime : nil)
        let now = busy ? nil : blob.mood == .focus ? blob.workout?.rawValue : blob.rest?.rawValue
        view?.show(blob, moving: lively && seen && !onTheMove && !moment && !ProcessInfo.processInfo.isLowPowerModeEnabled, scale: body?.backingScaleFactor ?? 2)
        if now != machine, mouth != .blow { machine = now; if lively, seen, !onTheMove, !moment { view?.play(.swap) } }
        aim()
    }

    /// The nearest spot that is completely visible, for example after a monitor is unplugged.
    static func onScreen(_ o: CGPoint, _ screens: [CGRect] = NSScreen.screens.map(\.visibleFrame)) -> CGPoint {
        let spots = screens.map { CGPoint(x: min(max(o.x, $0.minX), $0.maxX - size.width), y: min(max(o.y, $0.minY), $0.maxY - size.height)) }
        return spots.min { hypot($0.x - o.x, $0.y - o.y) < hypot($1.x - o.x, $1.y - o.y) } ?? o
    }

    // MARK: Talking

    struct Say: Equatable {
        var title: String? = nil
        var text: String
        var button: String? = nil, also: String? = nil
        var session: Session? = nil
        /// Pip looks at its wristwatch while it says this.
        var watch = false
        /// The greeting on Lunar New Year, and a wish. Pip puts everything else down to hold the envelope.
        var envelope: Envelope? = nil
    }

    private var question: Session? { store.visible.first { $0.state == .needs && !$0.limitReached } }

    private var words: Say? {
        if let talk, question.map(Store.key) == nil || question.map(Store.key) == talk.known { return talk.say }
        if let q = question { return Say(title: q.name, text: q.detail, button: store.app(for: q) != nil ? "Show me" : "Got it", session: q) }
        if store.focus.timer != nil || peeks { return nil }
        if let t = store.focus.finished { return Say(title: Focus.doneTitle, text: Focus.done(t), button: "Got it") }
        // Quiet mode keeps only the questions.
        if !UserDefaults.standard.bool(forKey: Key.quiet), ![.wave, .nap].contains(store.mood), let d = store.visible.first(where: { $0.state == .finished && store.now - $0.since < Mood.celebration && !told.contains(Store.key($0)) }) { return finished(d) }
        if !UserDefaults.standard.bool(forKey: Key.quiet), let v = store.updates.ready, !store.updates.told { return Say(title: "I can learn new tricks!", text: "Blobkin \(v) is here.", button: "What’s new?") }
        return nil
    }

    private func speak() {
        guard body != nil else { return }
        guard !travelling, let w = words else { bubble?.orderOut(nil); bubble = nil; said = nil; return }
        if w != said || bubble == nil {
            let view = NSHostingView(rootView: Bubble(say: w) { [weak self] pressed in
                guard let self else { return }
                self.quiet()
                if pressed == Post.yes || pressed == Post.soSo { self.store.post.answer(good: pressed == Post.yes); self.goTo(.letter); return }
                if w.watch, pressed == "Got it" { return } // the work goes on, so its line stays
                guard let s = w.session else { if pressed == "Got it" { store.focus.putAway() } else if pressed == "What’s new?" { store.updates.check() } else { self.goTo(pressed == "Open the album" ? .stickers : pressed == "Open it" ? .present : .home) }; return }
                if pressed == "Show me" { store.show(s) } else { store.dismiss(s) }
            })
            let p = bubble ?? Self.panel(.zero)
            p.contentView = view; p.acceptsMouseMovedEvents = true
            p.setContentSize(view.fittingSize)
            bubble = p; said = w
        }
        place()
        if bubble?.isVisible != true { bubble?.orderFrontRegardless() }
    }

    /// Above Pip's head, or below when there is no room.
    private func place() {
        guard let body, let bubble else { return }
        let f = body.frame, s = bubble.frame.size, area = stage(body).area
        let above = f.minY + min((view?.top ?? Self.size.height) + 14, Self.size.height - 20) // near the head, or the hat
        bubble.setFrameOrigin(CGPoint(x: min(max(f.midX - s.width / 2, area.minX + 4), area.maxX - s.width - 4), y: above + s.height <= area.maxY ? above : f.minY - s.height + 4))
    }

    private func say(_ s: Say, for seconds: Double) {
        talks += 1
        let mine = talks
        talk = (s, question.map(Store.key))
        paint()
        speak()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if self?.talks == mine { self?.quiet() } }
    }
    private var talks = 0
    private func quiet() {
        talks += 1; talk = nil; chatting = false; paint(); speak()
        if edge != nil || store.album.news != nil || store.gym.muscle.news != nil || store.gym.muscle.loss != nil { changed() } // more news
    }

    // MARK: Hands

    /// A click: Pip reacts to where it was touched and tells the most useful thing. More clicks tell the rest.
    func boop(_ spot: Touch.Spot = .face) {
        if travelling { return }
        if peeks { comeOut(); return }
        let friend = Friend.chosen, asleep = store.mood == .nap
        if twirl() { return }
        earn(.boop)
        // Strong friends like to show it, every other time.
        let proud = !asleep && spot == .face && boops % 2 == 0 && store.mood != .wave && store.gym.build > .soft
        if proud { flex(for: 1.8) } else { toot(now: true) }
        if lively { view?.play(asleep ? .stir : proud ? .pump : Touch.move(friend, spot)) }
        var s = store.snapshot
        s?.sessions = store.visible
        let facts = s.map { Smalltalk.facts($0, now: store.now, weather: store.sky.now, fahrenheit: usesFahrenheit, focus: store.focus.left) { refill($0, now: store.now) } } ?? []
        turn = chatting ? turn + 1 : 0
        let word = asleep ? "Five more minutes…" : proud ? Build.brag(boops / 2) : store.pastime.flatMap { spot == .face ? $0.words : nil } ?? Touch.word(friend, spot, boops), i = turn % (facts.count + 1)
        boops += 1
        if i < facts.count {
            let f = facts[i], button = f.offer.map { $0 == .open ? "Open Blobkin" : f.session.flatMap(store.app) != nil ? "Show me" : "Got it" }
            say(Say(title: f.title ?? word, text: f.text, button: button, session: f.session), for: 7)
        } else { say(Say(text: word), for: 2.4) }
        chatting = true
    }
    /// Counts every click, also the quick ones that do nothing else. True while Pip is dizzy.
    @discardableResult func twirl() -> Bool {
        if dizzy || mouth == .munch { return true }
        guard spin.click(at: Date()), store.mood != .nap else { return false }
        dizzy = true; earn(.dizzy)
        paint()
        say(Say(title: "Whoa…", text: "Everything is spinning!"), for: 4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.dizzy = false; self?.paint() }
        return true
    }
    func moved(to o: CGPoint) {
        guard let b = body else { return }
        // A new picture and its turn have to show up together.
        CATransaction.begin(); defer { CATransaction.commit() }
        if !carried {
            // Picked up, maybe in the middle of a hop.
            halt(); takeBox(); carried = true; edge = nil; peeks = false; swing = Swing(); lastX = o.x; twist = 0
            let was = tilt
            tilt = nil; if was == nil { paint() } else { tilt = was }
            if lively { run(3600) { [weak self] _, dt in self?.dangle(dt) } }
        }
        b.setFrameOrigin(o)
        let s = stage(b), against = Shoo.pushed(o.x + Self.heart.x, screen: s.screen, area: s.area, others: s.others)
        if against != tilt {
            // Tips over softly: the new picture starts turned like the old one.
            twist += tilt == nil ? (against == .right ? -60 : 60) : tilt == .right ? 60 : -60
            tilt = against; paint()
            if lively { hang() }
        }
        place()
    }
    private func dangle(_ dt: Double) {
        guard let b = body else { return }
        swing.step(dx: b.frame.minX - lastX, dt: dt); lastX = b.frame.minX
        twist *= exp(-14 * dt)
        hang()
    }
    private func hang() {
        // Held at the head, so the feet stay behind. At the edge it turns around its middle.
        view?.pose(Stance(at: .zero, turn: twist + (tilt == nil ? -swing.angle : 0), wide: 0.98, tall: 1.03), around: CGPoint(x: Self.heart.x, y: tilt == nil && abs(twist) < 5 ? 100 : Self.heart.y))
    }
    func dropped() {
        guard let b = body else { return }
        CATransaction.begin(); defer { CATransaction.commit() }
        halt(); carried = false
        if let e = tilt { duck(behind: e); return }
        let to = Self.testing ? Self.onScreen(b.frame.origin, [stage(b).area]) : Self.onScreen(b.frame.origin), from = b.frame.origin
        if lively {
            // Plop.
            plop = true; paint()
            let hung = twist - swing.angle
            run(0.4) { [weak self] t, _ in
                let k = min(1, t / 0.4), w = cos(k * 3 * .pi) * pow(1 - k, 2), e = springy(k)
                b.setFrameOrigin(CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e))
                self?.view?.pose(Stance(at: .zero, turn: hung * cos(k * 2 * .pi) * pow(1 - k, 2), wide: 1 + 0.07 * w, tall: 1 - 0.11 * w), around: CGPoint(x: Self.heart.x, y: 100)); self?.place()
            } done: { [weak self] in b.setFrameOrigin(to); self?.paint() }
        } else { b.setFrameOrigin(to); paint() }
        place()
        if let t = treat, near(CGPoint(x: t.middle.x, y: t.middle.y)) { eat() } // Pip can come to the cookie, too
        UserDefaults.standard.set(to.x, forKey: Key.petX); UserDefaults.standard.set(to.y, forKey: Key.petY)
        // Someone who keeps dragging Pip away may like to know the quick way.
        let u = UserDefaults.standard, n = u.integer(forKey: Key.drags)
        if n < 3 { u.set(n + 1, forKey: Key.drags) }
        if n == 2, treat == nil, question == nil { say(Say(title: "In your way?", text: "Just shake the pointer on me, and I’ll move."), for: 7) }
    }

    // MARK: Out of the way

    static let testing = option("--selfie") != nil
    private typealias Stage = (screen: CGRect, area: CGRect, others: [CGRect])
    private func stage(_ b: NSPanel) -> Stage {
        // Tests play on a screen that nobody sees.
        if Self.testing { let r = CGRect(x: -9600, y: 200, width: 1200, height: 800); return (r, r, []) }
        let all = NSScreen.screens, mid = CGPoint(x: b.frame.midX, y: b.frame.midY)
        guard let s = all.first(where: { $0.frame.contains(mid) }) ?? b.screen ?? all.first else { return (b.frame, b.frame, []) }
        return (s.frame, s.visibleFrame, all.filter { $0 != s }.map(\.frame))
    }
    /// The frontmost window of the app in use. macOS tells where windows are without a permission, only not what they show.
    static var windowInUse: CGRect? {
        if testing { let v = (option("--window") ?? "").split(separator: ",").compactMap { Double($0) }; return v.count == 4 ? CGRect(x: v[0] - 9600, y: v[1] + 200, width: v[2], height: v[3]) : nil }
        guard let app = NSWorkspace.shared.frontmostApplication?.processIdentifier, let top = NSScreen.screens.first?.frame.maxY,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in list where w[kCGWindowOwnerPID as String] as? pid_t == app && w[kCGWindowLayer as String] as? Int == 0 {
            guard let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d), r.width > 100, r.height > 100 else { continue }
            return CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
        }
        return nil
    }

    /// Shaken: to a better corner first, and behind the edge when that was not enough.
    private func shoo(now: Date) {
        UserDefaults.standard.set(Key.knowsShaking, forKey: Key.drags) // knows the trick already
        defer { earn(.shoo) }
        if now.timeIntervalSince(shooed) < 15, tuck() { return }
        shooed = now
        moveOver()
    }
    @objc func moveOver() { hopAside(Say(text: "Oops, sorry!"), for: 2) }
    private func hopAside(_ words: Say, for seconds: Double) {
        guard let b = body, !travelling else { return }
        let s = stage(b), to = Shoo.corner(b.frame, in: s.area, window: Self.windowInUse, pointer: lastPoint ?? CGPoint(x: b.frame.midX, y: b.frame.midY))
        edge = nil; peeks = false; tilt = nil
        UserDefaults.standard.set(to.x, forKey: Key.petX); UserDefaults.standard.set(to.y, forKey: Key.petY)
        go(to) { [weak self] in self?.say(words, for: seconds) }
    }
    /// Behind the nearer edge.
    @discardableResult func tuck() -> Bool {
        guard let b = body, !travelling else { return false }
        let s = stage(b)
        guard let e = Shoo.edge(b.frame, screen: s.screen, area: s.area, others: s.others) else { return false }
        duck(behind: e)
        return true
    }
    private func duck(behind e: Shoo.Edge) {
        edge = e
        if treat != nil { putAway() }
        defer { earn(.peek) }
        talks += 1; talk = nil; chatting = false
        settle()
    }
    func comeOut() {
        edge = nil
        settle { [weak self] in self?.say(Say(text: "Here I am!"), for: 2) }
    }

    /// The middle of Pip's body, from the corner of its window.
    static let heart = CGPoint(x: 72, y: 56)
    /// The eyes stay visible, the rest is behind the edge.
    private func hideout(_ e: Shoo.Edge, _ f: CGRect, _ s: Stage) -> CGPoint {
        CGPoint(x: e == .right ? s.screen.maxX - 86 : s.screen.minX - 58, y: min(max(f.minY, s.area.minY), s.area.maxY - f.height))
    }
    /// Goes behind the edge or steps out from it.
    private func settle(_ done: (() -> Void)? = nil) {
        guard let b = body, !travelling, !carried else { return }
        let s = stage(b), was = tilt
        peeks = wantsPeek
        let side = peeks ? edge! : was ?? .right
        let beside = CGPoint(x: side == .left ? s.area.minX + 8 : s.area.maxX - b.frame.width - 8, y: hideout(side, b.frame, s).y)
        if peeks {
            let slip = { [weak self] in guard let self else { return }; slide(to: hideout(side, b.frame, s), side, leaning: true, done) }
            // Walks there first, unless it is at the edge already.
            if was == nil, lively, hypot(b.frame.minX - beside.x, b.frame.minY - beside.y) > 30 { go(beside, then: slip) } else { slip() }
        } else {
            UserDefaults.standard.set(beside.x, forKey: Key.petX); UserDefaults.standard.set(beside.y, forKey: Key.petY)
            slide(to: beside, side, leaning: false, done)
        }
    }
    /// Tips over behind the edge, or up again.
    private func slide(to: CGPoint, _ side: Shoo.Edge, leaning: Bool, _ done: (() -> Void)?) {
        guard let b = body else { return }
        let from = b.frame.origin, turned = (tilt != nil) != leaning
        CATransaction.begin(); defer { CATransaction.commit() }
        travelling = true; tilt = leaning ? side : nil
        paint(); speak()
        guard lively else { arrive(to, done); return }
        // The new picture starts turned like the old one.
        let start = !turned ? twist : (side == .right ? 60.0 : -60) * (leaning ? -1 : 1), seconds = 0.5
        run(seconds) { [weak self] t, _ in
            let k = springy(t / seconds)
            b.setFrameOrigin(CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k))
            self?.view?.pose(Stance(at: .zero, turn: start * (1 - k)), around: Self.heart)
        } done: { [weak self] in self?.arrive(to, done) }
    }
    /// Hops to a place on the screen.
    private func go(_ to: CGPoint, then done: (() -> Void)? = nil) {
        guard let b = body else { return }
        CATransaction.begin(); defer { CATransaction.commit() }
        travelling = true; takeBox()
        paint(); speak()
        guard lively else { arrive(to, done); return }
        let walk = Walk(from: b.frame.origin, to: to)
        run(walk.seconds) { [weak self] t, _ in let s = walk.stance(at: t); b.setFrameOrigin(s.at); self?.view?.pose(s) }
        done: { [weak self] in self?.arrive(to, done) }
    }
    private func arrive(_ to: CGPoint, _ done: (() -> Void)?) {
        travelling = false; twist = 0; shake = Shake(); lastPoint = nil
        body?.setFrameOrigin(to)
        if let done { done() }
        aim(); update()
    }

    /// Calls `step` for every picture, with the time since the start and since the last one.
    private func run(_ seconds: Double, _ step: @escaping (Double, Double) -> Void, done: @escaping () -> Void = {}) {
        clock?.invalidate()
        let start = CACurrentMediaTime()
        var last = start
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated {
            guard let self else { return }
            let now = CACurrentMediaTime()
            if now - start >= seconds { self.halt(); done(); return }
            step(now - start, min(0.05, now - last)); last = now
        } }
        RunLoop.main.add(t, forMode: .common)
        clock = t
        step(0, 0)
    }
    private func halt() { clock?.invalidate(); clock = nil; travelling = false; plop = false; view?.pose(nil) }

    var menu: NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "Open Blobkin", action: #selector(openWindow), keyEquivalent: "").target = self
        store.focus.addItems(to: m)
        store.gym.addItems(to: m)
        store.free.addItems(to: m)
        NewYearMenu.shared.addItems(to: m)
        if !peeks { m.addItem(withTitle: "Move Over", action: #selector(moveOver), keyEquivalent: "").target = self }
        if !peeks { m.addItem(withTitle: treat == nil ? "Give a Cookie" : "Put the Cookie Away", action: #selector(cookie), keyEquivalent: "").target = self }
        m.addItem(withTitle: "What Can You Do?", action: #selector(openBook), keyEquivalent: "").target = self
        m.addItem(withTitle: "Write a Letter…", action: #selector(write), keyEquivalent: "").target = self
        if Gym.preview { m.addItem(withTitle: "Ask “\(Post.question)” (Preview)", action: #selector(rehearseQuestion), keyEquivalent: "").target = self }
        m.addItem(withTitle: "Hide from the Desktop", action: #selector(hide), keyEquivalent: "").target = self
        return m
    }
    // MARK: Tricks

    /// Stickers are for what people do, not for what Pip shows by itself.
    private func earn(_ s: Sticker) { if !staged { store.album.add(s) } }
    @objc private func openBook() { goTo(.tricks) }
    @objc private func write() { goTo(.letter) }

    /// Shows a trick from the book. A Pip that lives inside comes out for it and goes back in, and a hidden one hides again.
    func perform(_ t: Trick) {
        store.tricks.know(t)
        guard !travelling, !carried, !dizzy, mouth != .munch else { return }
        acts += 1
        if act != nil { act = nil; quiet() }
        let hid = edge != nil && body != nil
        let start = { [weak self] in guard let self else { return }; self.show(t, hid: hid) }
        if body == nil {
            visiting = true; debut = start; edge = nil
            update()
            if !travelling, let d = debut { debut = nil; d() } // without a window to come from
        } else if hid { edge = nil; settle(start) } else { start() }
    }
    private func show(_ t: Trick, hid: Bool) {
        let mine = acts, line = Say(title: t.title, text: t.line, watch: t == .watch)
        var seconds = 7.0
        act = t
        switch t {
        case .boop: staged = true; chatting = false; boop(); staged = false
        case .shake: seconds = 10; hopAside(line, for: 8)
        case .edge:
            guard let b = body, case let s = stage(b), let e = Shoo.edge(b.frame, screen: s.screen, area: s.area, others: s.others) else { say(Say(title: t.title, text: "There’s no free side here. Try it on another screen."), for: 6); break }
            seconds = 8; edge = e
            settle { [weak self] in self?.say(line, for: 5) }
        case .cookie: seconds = 20; if treat == nil { cookie() }; say(line, for: 7)
        default: say(line, for: 6.5)
        }
        paint()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.bow(mine, t, hid: hid) }
    }
    /// The end of the show.
    private func bow(_ mine: Int, _ t: Trick, hid: Bool) {
        guard acts == mine else { return }
        // Not while it hops, hangs in the hand or eats.
        if travelling || carried || mouth != nil || dizzy { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.bow(mine, t, hid: hid) }; return }
        act = nil
        if visiting { visiting = false; edge = nil; quiet(); update() }
        else if hid, edge == nil { staged = true; tuck(); staged = false }
        else if !hid, t == .edge, edge != nil { comeOut() }
        else { paint() }
    }

    /// After an update Pip has a box with it, once, when someone is there. The window keeps it for later.
    private func present() {
        guard !store.tricks.present.isEmpty else { takeBox(); return }
        guard !store.tricks.offered, box == nil, treat == nil, act == nil, !visiting, question == nil, talk == nil, !peeks, !travelling, !carried, store.focus.timer == nil, !UserDefaults.standard.bool(forKey: Key.quiet),
              Self.idle < Absence.back, let f = body?.frame else { return }
        store.tricks.offer()
        let area = body?.screen?.visibleFrame ?? f.insetBy(dx: -300, dy: -300)
        let b = Treat(at: CGPoint(x: f.minX - area.minX > area.maxX - f.maxX ? f.minX - 32 : f.maxX + 32, y: f.minY + 40), panel: Self.panel(Treat.boxed), box: true)
        b.onClick = { [weak self] in self?.goTo(.present) }
        box = b
        say(Say(title: "I brought you something!", text: "I learned new tricks with the update.", button: "Open it"), for: 12)
        DispatchQueue.main.asyncAfter(deadline: .now() + 600) { [weak self, weak b] in if let b, self?.box === b { self?.takeBox() } }
    }
    private func takeBox() { box?.close(); box = nil }
    /// For tests.
    var boxPanel: NSPanel? { box?.panel }

    // MARK: Cookies

    private var lips: CGPoint { CGPoint(x: (body?.frame.minX ?? 0) + 72, y: (body?.frame.minY ?? 0) + 44) }
    private func near(_ p: CGPoint) -> Bool { hypot(p.x - lips.x, p.y - lips.y) < 62 }

    /// Puts a cookie next to Pip, on the side with more room, or takes it away again.
    @objc func cookie() {
        guard treat == nil else { putAway(); return }
        guard let f = body?.frame, mouth != .munch else { return }
        takeBox() // the same spot
        let area = body?.screen?.visibleFrame ?? f.insetBy(dx: -300, dy: -300)
        let t = Treat(at: CGPoint(x: f.minX - area.minX > area.maxX - f.maxX ? f.minX - 26 : f.maxX + 26, y: f.minY + 30), panel: Self.panel(Treat.size))
        t.onDrag = { [weak self] p in
            guard let self else { return }
            let want: Blob.Mouth? = hypot(p.x - lips.x, p.y - lips.y) < 110 && !dizzy ? .open : nil
            if want != mouth { mouth = want; paint() }
        }
        t.onDrop = { [weak self] p in guard let self else { return }; if near(p), !dizzy { eat() } else if mouth != nil { mouth = nil; paint() } }
        t.onClick = { [weak self, weak t] in guard let self, let t, !dizzy else { return }; mouth = .open; paint(); t.fly(to: lips) { [weak self] in self?.eat() } }
        treat = t
        // Nobody wants an old cookie lying around.
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self, weak t] in if let t, self?.treat === t { self?.putAway() } }
    }
    private func putAway() { treat?.close(); treat = nil; if mouth == .open { mouth = nil; paint() } }

    private func eat() {
        guard treat != nil, mouth != .munch else { return }
        putAway()
        let asleep = store.mood == .nap, low = store.mood == .hungry
        guard case .yum(let n) = tummy.offer(at: Date()) else {
            if lively { view?.play(Touch.Move(seconds: 0.8, poses: [.init(), .init(turn: 4), .init(turn: -4), .init(turn: 3), .init()])) }
            say(Say(title: "I’m so full!", text: "I’ll save it for later."), for: 3.5)
            earn(.full)
            return
        }
        mouth = .munch
        paint()
        say(Say(text: "Nom nom nom…"), for: Blob.meal + 0.2)
        earn(.cookie)
        DispatchQueue.main.asyncAfter(deadline: .now() + Blob.meal) { [weak self] in
            guard let self else { return }
            mouth = nil; paint()
            // Honest when it matters: this cookie fills nobody's jar.
            say(Say(text: asleep ? "Yum. Back to sleep… zzz" : low ? "Yum! It doesn’t refill the jar, though." : ["Yum, thank you!", "Crunchy!", "You’re the best!"][(n - 1) % 3]), for: 3)
        }
    }

    /// Next to Pip and its bubble, so neither is covered.
    @objc func openWindow() { goTo(.home) }
    private func goTo(_ page: Page) {
        quiet()
        guard let body else { return }
        open(bubble?.isVisible == true ? body.frame.union(bubble!.frame) : body.frame, page)
    }
    @objc private func hide() { UserDefaults.standard.set(false, forKey: Key.pet) }
}

/// Shows Pip with a handful of ready-made pictures that macOS plays by itself. Drawing every frame live, as the
/// window does, would keep the processor busy all day.
final class PetView: NSView {
    weak var pet: Pet?
    private var look = "", worn = false, grab: CGPoint?, start = CGPoint.zero, dragging = false
    private(set) var pictures: [CGImage] = [] { didSet { outline() } }
    /// Where Pip is in any of its pictures, one byte for each point, and how high that reaches.
    private var shape: [UInt8] = []
    private(set) var top: CGFloat = 0
    /// Pressed right now, perhaps on the way to another spot.
    var held: Bool { grab != nil }
    private let picture = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        picture.frame = CGRect(origin: .zero, size: Pet.size)
        layer?.addSublayer(picture)
        setAccessibilityElement(true); setAccessibilityRole(.button)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }
    override func mouseMoved(with event: NSEvent) { pet?.aim() }
    override func mouseEntered(with event: NSEvent) { pet?.aim() }
    override func mouseExited(with event: NSEvent) { pet?.aim() }

    private func outline() {
        let w = Int(Pet.size.width), h = Int(Pet.size.height)
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return }
        var all = [UInt8](repeating: 0, count: w * h)
        for p in pictures {
            g.clear(CGRect(x: 0, y: 0, width: w, height: h)); g.draw(p, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let d = g.data?.assumingMemoryBound(to: UInt8.self) else { return }
            for i in 0..<w * h { all[i] = max(all[i], d[i]) }
        }
        shape = all
        // The first row in memory is the top one. The shadow is too pale to count.
        top = (0..<h).first { y in (0..<w).contains { all[y * w + $0] > 128 } }.map { CGFloat(h - $0) } ?? CGFloat(h)
    }
    /// On Pip, or so close that it was meant. `p` is measured from the bottom left corner.
    func touches(_ p: CGPoint) -> Bool {
        let w = Int(Pet.size.width), h = Int(Pet.size.height)
        guard shape.count == w * h else { return false }
        return [(0, 0), (4, 0), (-4, 0), (0, 4), (0, -4), (3, 3), (-3, 3), (3, -3), (-3, -3)].contains { dx, dy in
            let x = Int(p.x) + dx, y = h - 1 - (Int(p.y) + dy)
            return (0..<w).contains(x) && (0..<h).contains(y) && shape[y * w + x] > 128
        }
    }

    func show(_ blob: Blob, moving: Bool, scale: CGFloat) {
        setAccessibilityLabel("Pip on the desktop, \(blob.mood.rawValue)")
        let new = "\(blob.friend) \(blob.mood) \(blob.coat) \(blob.hat) \(blob.dizzy) \(blob.lean) \(blob.aloft) \(blob.build) \(blob.flex) \(blob.watch) \(blob.workout.map { $0.rawValue } ?? "desk") \(blob.rest?.rawValue ?? "") \(blob.mouth.map { "\($0)" } ?? "") \(blob.year ?? 0) \(blob.envelope.map { "\($0)" } ?? "") \(Gear.worn(blob.weather, blob.mood)) \(moving) \(scale)"
        guard new != look else { return }
        look = new; worn = blob.hat != .none && blob.hat != .flower
        // One loop per mood. Most go up and come back the same way, so half of it is enough.
        let (length, count): (Double, Int) = switch blob.mood {
        case .cheer: (0.9, 13)
        default: (2.4, 29)
        }
        func paint(_ t: Double?, blink: Bool = false) -> CGImage? {
            var b = blob; b.time = t; b.blink = blink
            return b.image(Pet.size, scale: scale, headroom: Pet.headroom).cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        picture.removeAnimation(forKey: "loop")
        guard moving else { pictures = [paint(nil)].compactMap { $0 }; set(pictures.first); return }

        let play = CAKeyframeAnimation(keyPath: "contents")
        play.calculationMode = .discrete; play.repeatCount = .infinity
        if blob.dizzy {
            // Once around, always the same way.
            pictures = (0..<18).compactMap { paint(Double($0) / 18 * Blob.spin, blink: false) }
            play.values = pictures; play.duration = Blob.spin
        } else if blob.mouth == .munch {
            pictures = (0..<32).compactMap { paint(Double($0) / 32 * Blob.meal, blink: false) }
            play.values = pictures; play.duration = Blob.meal
        } else if blob.mouth == .blow {
            pictures = (0..<36).compactMap { paint(Double($0) / 36 * Blob.toot, blink: false) }
            play.values = pictures; play.duration = Blob.toot
        } else if let w = blob.workout, blob.mood == .focus {
            pictures = (0..<w.frames).compactMap { paint(Double($0) / Double(w.frames) * w.seconds, blink: false) }
            play.values = pictures; play.duration = w.seconds
        } else if let r = blob.rest {
            // Blinks once a round, if the round is long enough.
            pictures = (0..<r.frames).compactMap { let t = Double($0) / Double(r.frames) * r.seconds; return paint(t, blink: r.seconds > 2.5 && t < 0.14) }
            play.values = pictures; play.duration = r.seconds
        } else if blob.mood == .nap {
            // Breath and the drifting z have their own rhythm. 2.6 seconds keeps the z smooth, the breath nearly so.
            pictures = (0..<21).compactMap { paint(Double($0) / 21 * 2.6) }
            play.values = pictures; play.duration = 2.6
        } else {
            let half = count / 2 + 1
            let up = (0..<half).compactMap { paint(Double($0) / Double(count - 1) * length) }
            let loop = up + up.dropFirst().dropLast().reversed()
            guard let shut = paint(0, blink: true), !loop.isEmpty else { return }
            pictures = up + [shut]
            // Two rounds, then one blink.
            play.values = blob.mood == .cheer ? loop : loop + loop + [shut, shut]
            play.duration = length / Double(loop.count) * Double(play.values!.count)
        }
        set(pictures.first)
        picture.add(play, forKey: "loop")
    }
    private func set(_ i: CGImage?) { CATransaction.begin(); CATransaction.setDisableActions(true); picture.contents = i; CATransaction.commit() }

    var current: Int { pictures.firstIndex { $0 === (picture.presentation()?.contents as AnyObject?) } ?? -1 }

    /// Holds the body in one pose, turned around `around` or around the feet. Nil lets it stand normally.
    func pose(_ s: Stance?, around: CGPoint? = nil) {
        let around = around ?? CGPoint(x: Pet.size.width / 2, y: 9)
        var t = CATransform3DIdentity
        if let s {
            let x = around.x - Pet.size.width / 2, y = around.y - Pet.size.height / 2
            t = CATransform3DMakeTranslation(x, y, 0)
            t = CATransform3DRotate(t, s.turn * .pi / 180, 0, 0, 1)
            t = CATransform3DTranslate(CATransform3DScale(t, s.wide, s.tall, 1), -x, -y, 0)
        }
        CATransaction.begin(); CATransaction.setDisableActions(true); picture.transform = t; CATransaction.commit()
    }

    /// Moves the whole picture for a moment, on top of the loop.
    func play(_ m: Touch.Move) {
        let a = CAKeyframeAnimation(keyPath: "transform"), feet = Pet.size.height / 2 - 9
        a.values = m.poses.map { p -> NSValue in
            // Around the feet, so Pip stays on the ground.
            var t = CATransform3DMakeTranslation(p.x, p.y - feet, 0)
            t = CATransform3DRotate(t, p.turn * .pi / 180, 0, 0, 1)
            t = CATransform3DScale(t, p.wide, p.tall, 1)
            return NSValue(caTransform3D: CATransform3DTranslate(t, 0, feet, 0))
        }
        a.duration = m.seconds; a.calculationMode = m.stiff ? .discrete : .cubic
        picture.add(a, forKey: "touch")
        if m.blinks, pictures.count > 1, let shut = pictures.last {
            let b = CAKeyframeAnimation(keyPath: "contents")
            b.values = [shut, pictures[0], shut, pictures[0]]; b.calculationMode = .discrete; b.duration = m.seconds
            // Two animations of the same picture do not mix, so the loop waits until the blink is over.
            if let loop = picture.animation(forKey: "loop")?.mutableCopy() as? CAAnimation {
                loop.beginTime = picture.convertTime(CACurrentMediaTime(), from: nil) + m.seconds
                picture.add(loop, forKey: "loop")
            }
            picture.add(b, forKey: "blink")
        }
    }
    /// The picture as it moves right now, for tests.
    var live: CGImage? {
        guard let p = layer?.presentation(), let g = CGContext(data: nil, width: Int(bounds.width) * 2, height: Int(bounds.height) * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.scaleBy(x: 2, y: 2); p.render(in: g)
        return g.makeImage()
    }

    override func accessibilityPerformPress() -> Bool { if pet?.holdsEnvelope == true { pet?.wish() } else { pet?.boop() }; return true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard touches(convert(event.locationInWindow, from: nil)) else { return }
        start = NSEvent.mouseLocation; dragging = false
        grab = window.map { CGPoint(x: start.x - $0.frame.minX, y: start.y - $0.frame.minY) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let grab else { return }
        let m = NSEvent.mouseLocation
        if hypot(m.x - start.x, m.y - start.y) > 4 { dragging = true }
        if dragging { pet?.moved(to: CGPoint(x: m.x - grab.x, y: m.y - grab.y)) }
    }
    override func mouseUp(with event: NSEvent) {
        if dragging { pet?.dropped() }
        else if grab != nil {
            // The first click of a double click has already made Pip react.
            if event.clickCount > 1 { pet?.twirl() }
            if event.clickCount == 2 { pet?.openWindow() }
            else if event.clickCount < 2 { let p = convert(event.locationInWindow, from: nil); if pet?.holdsEnvelope == true, NewYear.onEnvelope(p) { pet?.wish() } else { pet?.boop(Touch.spot(p, hat: worn)) } }
        }
        grab = nil
        pet?.aim()
    }
    override func menu(for event: NSEvent) -> NSMenu? { touches(convert(event.locationInWindow, from: nil)) ? pet?.menu : nil }
}

struct Bubble: View {
    var say: Pet.Say, act: (String) -> Void
    /// As wide as the words, up to where they go on in the next line.
    private var width: CGFloat {
        let plain = NSFont.systemFont(ofSize: 13), font = plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 13) } ?? plain
        return min(200, ceil((say.text as NSString).size(withAttributes: [.font: font]).width) + 2)
    }
    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 1) {
                if let t = say.title { HStack(spacing: 5) { if let p = say.session?.provider { Badge(provider: p, size: 17) }; Text(t).font(.pip(13, .bold)).lineLimit(1) } }
                Text(say.text).font(.pip(13)).lineLimit(3).frame(width: width).fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            if say.button != nil { HStack(spacing: 6) { ForEach([say.button, say.also].compactMap { $0 }, id: \.self) { b in Pill(b, hot: b == "Show me") { act(b) } } } }
        }
        .foregroundStyle(Look.ink).padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: 240).fixedSize()
        .background(Look.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Look.line))
        .padding(4)
    }
}
