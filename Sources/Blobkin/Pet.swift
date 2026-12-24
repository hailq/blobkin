import AppKit
import Combine
import BlobkinCore
import SwiftUI

/// Pip as it is right now: mood, color, hat and weather, moving unless told to be quiet.
struct LivePip: View {
    @ObservedObject var store: Store
    @ObservedObject var sky: Sky
    var booped: Date?, moving = true, fps = 30.0
    /// Free space above, so a hat is not cut off in a jump.
    var headroom: CGFloat = 0
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint
    @AppStorage(Key.hat) private var hat = Hat.none
    @AppStorage(Key.quiet) private var quiet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = moving && !quiet && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / fps, paused: !moving)) { time in
            Canvas { g, s in
                let hop = booped.map { min(1, time.date.timeIntervalSince($0) / 0.5) } ?? 1
                Blob(friend: friend, mood: store.mood, coat: coat, time: moving ? time.date.timeIntervalSinceReferenceDate : nil, hop: moving && hop < 1 ? max(0, hop) : 0, hat: hat, weather: sky.now)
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
    private let store: Store, open: () -> Void
    private(set) var body: NSPanel?, bubble: NSPanel?
    private var said: Say?, talk: String?, boops = 0, wasHungry = false

    init(store: Store, open: @escaping () -> Void) {
        self.store = store; self.open = open
        super.init()
        skyWatch = store.sky.objectWillChange.sink { [weak self] in self?.changed() }
        let c = NotificationCenter.default
        c.addObserver(self, selector: #selector(changed), name: .NSProcessInfoPowerStateDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        c.addObserver(self, selector: #selector(changed), name: UserDefaults.didChangeNotification, object: nil)
        c.addObserver(self, selector: #selector(screens), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }
    /// Which picture is on screen this moment, for tests.
    var frame: String { "\(seen ? "seen" : "covered") \(view?.current ?? -1)/\(view?.pictures.count ?? 0)" }
    var saying: String? { bubble?.isVisible == true ? said?.text : nil }
    /// The picture itself, for tests.
    var portrait: CGImage? { view?.pictures.last }

    @objc nonisolated private func changed() { DispatchQueue.main.async { MainActor.assumeIsolated { self.update() } } }
    @objc private func screens() { if let b = body { b.setFrameOrigin(Self.onScreen(b.frame.origin)); update() } }

    func update() {
        guard UserDefaults.standard.bool(forKey: Key.pet) else {
            if body != nil { bubble?.orderOut(nil); body?.orderOut(nil); body?.contentView = nil; view = nil; bubble = nil; body = nil; said = nil }
            return
        }
        if body == nil { show() }
        paint()
        let hungry = store.mood == .hungry
        if hungry, !wasHungry { say("Psst. Only a few cookies left.", for: 20) }
        wasHungry = hungry
        speak()
    }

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
        p.setFrameOrigin(option("--selfie") == nil ? Self.onScreen(saved) : CGPoint(x: -9000, y: 200))
        NotificationCenter.default.addObserver(self, selector: #selector(covered), name: NSWindow.didChangeOcclusionStateNotification, object: p)
        p.orderFrontRegardless()
        body = p
    }
    @objc private func covered() { seen = body?.occlusionState.contains(.visible) == true; paint() }

    private var lively: Bool { !UserDefaults.standard.bool(forKey: Key.quiet) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func paint() {
        let u = UserDefaults.standard
        let blob = Blob(friend: .chosen, mood: store.mood, coat: Coat(rawValue: u.string(forKey: Key.coat) ?? "") ?? .mint, hat: Hat(rawValue: u.string(forKey: Key.hat) ?? "") ?? .none, weather: store.sky.now)
        view?.show(blob, moving: lively && seen && !ProcessInfo.processInfo.isLowPowerModeEnabled, scale: body?.backingScaleFactor ?? 2)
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
        var button: String? = nil
        var session: Session? = nil
    }

    private var words: Say? {
        if let q = store.visible.first(where: { $0.state == .needs && !$0.limitReached }) { return Say(title: q.name, text: q.detail, button: store.app(for: q) != nil ? "Show me" : "Got it", session: q) }
        if let talk { return Say(text: talk) }
        // Quiet mode keeps only the questions.
        if !UserDefaults.standard.bool(forKey: Key.quiet), store.mood == .cheer, let d = store.visible.first(where: { $0.state == .finished }) {
            return Say(title: d.name, text: "is finished!", button: "Got it", session: d)
        }
        return nil
    }

    private func speak() {
        guard body != nil else { return }
        guard let w = words else { bubble?.orderOut(nil); bubble = nil; said = nil; return }
        if w != said || bubble == nil {
            let view = NSHostingView(rootView: Bubble(say: w) { [weak self] in
                guard let self, let s = w.session else { return }
                if w.button == "Show me" { store.show(s) } else { store.dismiss(s) }
            })
            let p = bubble ?? Self.panel(.zero)
            p.contentView = view
            p.setContentSize(view.fittingSize)
            bubble = p; said = w
        }
        place()
        if bubble?.isVisible != true { bubble?.orderFrontRegardless() }
    }

    /// Above Pip's head, or below when there is no room.
    private func place() {
        guard let body, let bubble else { return }
        let f = body.frame, s = bubble.frame.size, area = body.screen?.visibleFrame ?? f.insetBy(dx: -300, dy: -300)
        let above = f.maxY - 20
        bubble.setFrameOrigin(CGPoint(x: min(max(f.midX - s.width / 2, area.minX + 4), area.maxX - s.width - 4), y: above + s.height <= area.maxY ? above : f.minY - s.height + 4))
    }

    private func say(_ text: String, for seconds: Double) {
        talk = text
        speak()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if self?.talk == text { self?.talk = nil; self?.speak() } }
    }

    // MARK: Hands

    func boop() {
        if lively { view?.hop() }
        say(LivePip.giggle(boops, asleep: store.mood == .nap), for: 2.4)
        boops += 1
    }
    func moved(to o: CGPoint) { body?.setFrameOrigin(o); place() }
    func dropped() {
        guard let b = body else { return }
        b.setFrameOrigin(Self.onScreen(b.frame.origin)); place()
        UserDefaults.standard.set(b.frame.minX, forKey: Key.petX); UserDefaults.standard.set(b.frame.minY, forKey: Key.petY)
    }
    var menu: NSMenu {
        let m = NSMenu()
        for (t, a) in [("Open Blobkin", #selector(openWindow)), ("Hide from the Desktop", #selector(hide))] { m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self }
        return m
    }
    @objc private func openWindow() { open() }
    @objc private func hide() { UserDefaults.standard.set(false, forKey: Key.pet) }
}

/// Shows Pip with a handful of ready-made pictures that macOS plays by itself. Drawing every frame live, as the
/// window does, would keep the processor busy all day.
final class PetView: NSView {
    weak var pet: Pet?
    private var look = "", grab: CGPoint?, start = CGPoint.zero, dragging = false
    private(set) var pictures: [CGImage] = []
    private let picture = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        picture.frame = CGRect(origin: .zero, size: Pet.size)
        layer?.addSublayer(picture)
        setAccessibilityElement(true); setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }

    func show(_ blob: Blob, moving: Bool, scale: CGFloat) {
        setAccessibilityLabel("Pip on the desktop, \(blob.mood.rawValue)")
        let new = "\(blob.friend) \(blob.mood) \(blob.coat) \(blob.hat) \(blob.weather?.kind.rawValue ?? "") \(blob.weather?.day == true) \(blob.weather?.air?.mask == true) \(moving) \(scale)"
        guard new != look else { return }
        look = new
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
        if blob.mood == .nap {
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

    func hop() {
        let a = CAKeyframeAnimation(keyPath: "transform.translation.y")
        a.values = [0, 18, 26, 18, 0]; a.duration = 0.5; a.calculationMode = .cubic
        picture.add(a, forKey: "hop")
    }

    override func accessibilityPerformPress() -> Bool { pet?.boop(); return true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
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
        if dragging { pet?.dropped() } else if grab != nil { pet?.boop() }
        grab = nil
    }
    override func menu(for event: NSEvent) -> NSMenu? { pet?.menu }
}

private struct Bubble: View {
    var say: Pet.Say, act: () -> Void
    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 1) {
                if let t = say.title { HStack(spacing: 5) { if let p = say.session?.provider { Badge(provider: p, size: 17) }; Text(t).font(.pip(13, .bold)).lineLimit(1) } }
                Text(say.text).font(.pip(13)).lineLimit(2)
            }
            .multilineTextAlignment(.center)
            if let b = say.button { Pill(b, hot: b == "Show me", action: act) }
        }
        .foregroundStyle(Look.ink).padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: 220).fixedSize()
        .background(Look.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Look.line))
        .padding(4)
    }
}
