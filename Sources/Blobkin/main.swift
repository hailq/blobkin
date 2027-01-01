import AppKit
import BlobkinCore
import SwiftUI

/// The window under the menu bar. It takes clicks and keys without pulling focus from the app in front.
final class Panel: NSPanel {
    var onCancel: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }

    init(_ view: some View) {
        super.init(contentRect: CGRect(origin: .zero, size: BlobkinWindow.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        level = .popUpMenu; isReleasedWhenClosed = false; hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store: Store
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: Panel?, clicks: Any?, closedAt = Date.distantPast
    private var shown = ""
    private lazy var pet = Pet(store: store) { [weak self] pip, page in self?.flip(beside: pip, on: page) }
    private let testing = option("--selfie") != nil

    init(demo: Mood?) { store = Store(demo: demo.map { Demo.snapshot($0) }) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading
        store.onChange = { [weak self] in guard let self else { return }; store.gym.look(store); store.free.look(store); store.album.look(store); store.tricks.look(store); updateIcon(); pet.update() }
        store.free.onChange = { [weak self] in self?.store.objectWillChange.send(); self?.store.onChange() }
        store.gym.onChange = { [weak self] in self?.store.objectWillChange.send(); self?.store.onChange() }
        store.tricks.onShow = { [weak self] in self?.pet.perform($0) }
        store.tricks.onChange = { [weak self] in DispatchQueue.main.async { self?.pet.update() } }
        NewYearMenu.shared.onTry = { [weak self] in self?.store.objectWillChange.send(); self?.pet.rehearse() }
        // Not at once: Pip finishes its sentence first.
        store.album.onChange = { [weak self] in DispatchQueue.main.async { self?.pet.update() } }
        pet.doorway = { [weak self] in self?.panel?.frame }
        store.onAsk = { [weak self] in self?.openFromMenu() }
        store.onShow = { [weak self] in self?.close() }
        store.start()
        updateIcon()
        _ = Together.days // the first day counts from here
        pet.update()
        if args.contains("--watch-pet") {
            // Proof that the pet moves: which of its pictures shows, ten times in two seconds.
            for i in 1...10 { DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(i) * 0.2) { [self] in print(pet.frame, terminator: i < 10 ? ", " : "\n"); if i == 10 { NSApp.terminate(nil) } } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [self] in
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    guard let w = pet.body, let e = NSEvent.mouseEvent(with: t, location: CGPoint(x: 75, y: 60), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
                    w.sendEvent(e)
                }
                print("after a click it says: \(pet.saying ?? "nothing")")
            }
        }
        if let file = option("--selfie") { selfie(file, after: option("--after").flatMap(Double.init) ?? 6) }
        else if !store.isDemo, UserDefaults.standard.object(forKey: Key.welcome) == nil || !Welcome.over(UserDefaults.standard.integer(forKey: Key.welcome)) {
            // First run: say hello without waiting for a click. The menu bar needs a moment to place the icon.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in if panel == nil { toggle() } }
        }
    }

    /// Opens the real window, saves a picture of it and quits. For checking a build without touching the screen.
    private func selfie(_ file: String, after seconds: Double) {
        flip(beside: nil, on: option("--page").flatMap { p in (Page.tabs + [.tricks, .present, .letter]).first { $0.rawValue.lowercased() == p } } ?? .home)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in
            if panel == nil { toggle() }
            // Clicks at x,y from the window's bottom left corner, through the same queue as real ones.
            var wait = 0.0
            func later(_ make: @escaping (Int) -> NSEvent?) {
                wait += 0.15
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in if let p = panel, let e = make(p.windowNumber) { NSApp.postEvent(e, atStart: false) } }
            }
            func click(_ flag: String) {
                for c in (option(flag) ?? "").split(separator: "/") {
                    let xy = c.split(separator: ",").compactMap { Double($0) }
                    guard xy.count == 2 else { continue }
                    for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        later { NSEvent.mouseEvent(with: t, location: CGPoint(x: xy[0], y: xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: $0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) }
                    }
                }
            }
            // Real clicks on the desktop pet, like 75,140/75,50, or 75,50,2 for a double click.
            for (n, c) in (option("--boop") ?? "").split(separator: "/").enumerated() {
                if c == "button" || c == "also" {
                    // The button in the pet's bubble.
                    wait += 0.7
                    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
                        guard let b = pet.bubble else { print("no bubble"); return }
                        for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                            NSEvent.mouseEvent(with: t, location: CGPoint(x: b.frame.width * (pet.twoButtons ? c == "also" ? 0.7 : 0.28 : 0.5), y: 28), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: b.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map { NSApp.postEvent($0, atStart: false) }
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in print("after the button: \(pet.saying ?? "nothing"), \(store.mood)") }
                    }
                    continue
                }
                let v = c.split(separator: ",").compactMap { Double($0) }
                guard v.count > 1 else { continue }
                wait += 0.7
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
                    guard let w = pet.body else { print("no pet"); return }
                    pet.aim(CGPoint(x: w.frame.minX + v[0], y: w.frame.minY + v[1]))
                    if w.ignoresMouseEvents { print("click \(n + 1): goes to the window behind"); return }
                    for k in 1...max(1, v.count > 2 ? Int(v[2]) : 1) { for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        NSEvent.mouseEvent(with: t, location: CGPoint(x: v[0], y: v[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: k, pressure: 1).map(w.sendEvent)
                    } }
                    print("click \(n + 1): \(pet.saying ?? "nothing")")
                }
                // Eight pictures of the reaction.
                if args.contains("--strip") { for i in 0..<8 { DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.04 + Double(i) * 0.08) { [self] in
                    if let p = pet.live { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file.replacingOccurrences(of: ".png", with: "-strip\(n)\(i).png"))) }
                } } }
            }
            click("--click")
            if let text = option("--type") {
                // Straight into the field that was clicked, so the keyboard stays with the person at the Mac.
                wait += 0.3
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
                    guard let e = panel?.firstResponder as? NSTextView else { print("no field"); return }
                    e.insertText(text, replacementRange: e.selectedRange()); e.doCommand(by: #selector(NSResponder.insertNewline))
                }
                wait += 2.5
            }
            // Shakes a pointer over the pet and uses its menu, like shake/shake/click.
            for step in (option("--shoo") ?? "").split(separator: "/") {
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
                    guard let b = pet.body else { print("\(step): no pet"); return }
                    let f = b.frame, mid = CGPoint(x: f.minX + 72, y: f.minY + 55), t = Date()
                    switch step {
                    case "shake": for i in 0..<24 { pet.aim(CGPoint(x: mid.x + 45 * sin(Double(i) * 0.9), y: mid.y), now: t + Double(i) * 0.03) }
                    case "slow": for i in 0..<24 { pet.aim(CGPoint(x: mid.x + 45 * sin(Double(i) * 0.9), y: mid.y), now: t + Double(i) * 0.4) }
                    case "beside": for i in 0..<24 { pet.aim(CGPoint(x: mid.x + 160 + 30 * sin(Double(i) * 0.9), y: mid.y), now: t + Double(i) * 0.03) }
                    case "over": pet.moveOver()
                    case let t where t.hasPrefix("try-"): Trick(rawValue: String(t.dropFirst(4))).map(pet.perform)
                    case "wait": break
                    case "wish": pet.wish()
                    case "toot": pet.toot(now: true)
                    case "eve": NewYearMenu.shared.pick(.newYearsEve)
                    case "newyear": NewYearMenu.shared.pick(.newYear)
                    case "lunar": NewYearMenu.shared.pick(.lunarNewYear)
                    case "today": NewYearMenu.shared.pick(nil)
                    case "box": if let w = pet.boxPanel { for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { NSEvent.mouseEvent(with: t, location: CGPoint(x: 30, y: 30), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map(w.sendEvent) } } else { print("no box") }
                    case "tuck": pet.tuck()
                    case "away": Pet.pretendIdle = 600; pet.update()
                    case "busy": store.pretend(Demo.busy())
                    case "back": Pet.pretendIdle = 0; pet.update()
                    case "finish": store.pretend(Demo.snapshot(.cheer))
                    case "low": store.pretend(Demo.snapshot(.hungry))
                    case "ask": store.pretend(Demo.snapshot(.wave))
                    case "work": store.pretend(Demo.snapshot(.focus))
                    case "long", "silent", "many": store.pretend(Demo.long(step == "long" ? "one" : String(step)))
                    case "unhelp": store.takeOutHelper()
                    case "askagain": store.askAgain()
                    case "gotit":
                        // The right one of two buttons in the bubble.
                        if let b = pet.bubble { for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { NSEvent.mouseEvent(with: t, location: CGPoint(x: b.frame.width * 0.72, y: 28), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: b.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map { NSApp.postEvent($0, atStart: false) } } }
                    case "after": store.pretend(Demo.after())
                    case "rested": store.pretend(Demo.rested())
                    case "mute": store.mute("mobile-app", true)
                    case "unmute": store.mute("mobile-app", false)
                    case "calm": store.pretend(Demo.snapshot(.happy))
                    case let d where d.hasPrefix("drag"):
                        // Carried to an x from the left side of the test screen, in half a second, like drag1130.
                        let to = CGFloat(Double(d.dropFirst(4)) ?? 0) - 9600
                        for i in 0...25 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.02) { [self] in pet.moved(to: CGPoint(x: f.minX + (to - f.minX) * CGFloat(i) / 25, y: f.minY + 60)); if i == 25 { pet.dropped() } } }
                    case "click": pet.boop()
                    default: break
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [self] in
                        print("\(step): at \(Int(b.frame.minX) + 9600), \(Int(b.frame.minY) - 200), edge \(pet.edge?.rawValue ?? "none"), peeks \(pet.peeks), says \(pet.saying ?? "nothing")")
                    }
                }
                if args.contains("--film") { for i in 0..<40 { DispatchQueue.main.asyncAfter(deadline: .now() + wait + Double(i) * 0.06) { [self] in
                    guard let b = pet.body, let p = pet.live else { return }
                    try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file.replacingOccurrences(of: ".png", with: "-film-\(step)-\(String(format: "%02d", i))_\(Int(b.frame.minX) + 9600)_\(Int(b.frame.minY) - 200).png")))
                } } }
                wait += 3
            }
            // Gives cookies and drags them for real, like give/near/drop/give/miss/give/click.
            for (n, step) in (option("--cookie") ?? "").split(separator: "/").enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
                    guard let b = pet.body else { print("no pet"); return }
                    @MainActor func hand(_ t: NSEvent.EventType, _ screen: CGPoint? = nil) {
                        guard let w = pet.treat?.panel else { print("no cookie"); return }
                        let at = screen.map { w.convertPoint(fromScreen: $0) } ?? CGPoint(x: 24, y: 24)
                        NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: n, clickCount: 1, pressure: 1).map(w.sendEvent)
                    }
                    let lips = CGPoint(x: b.frame.minX + 80, y: b.frame.minY + 50)
                    switch step {
                    case "give": pet.cookie()
                    case "near": hand(.leftMouseDown); hand(.leftMouseDragged, lips)
                    case "miss": hand(.leftMouseDown); hand(.leftMouseDragged, CGPoint(x: lips.x + 300, y: lips.y)); hand(.leftMouseUp)
                    case "drop": hand(.leftMouseUp)
                    case "click": hand(.leftMouseDown); hand(.leftMouseUp)
                    default: break // only waits
                    }
                    for i in 0..<4 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1 + Double(i) * 0.5) { [self] in
                        if i == 3 { print("\(step): cookie \(pet.treat != nil), says \(pet.saying ?? "nothing")") }
                        if let p = pet.live { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file.replacingOccurrences(of: ".png", with: "-cookie\(n)\(i).png"))) }
                    } }
                }
                wait += 1.8
            }
            click("--then")
            DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.5) { [self] in
                if let i = pet.portrait { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file.replacingOccurrences(of: ".png", with: "-pet.png"))) }
                for (window, name) in [(panel, ""), (pet.bubble, "-bubble"), (pet.treat?.panel, "-treat"), (pet.boxPanel, "-box"), (pet.confettiPanel, "-confetti")] as [(NSPanel?, String)] {
                    guard let v = window?.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                    v.cacheDisplay(in: v.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file.replacingOccurrences(of: ".png", with: name + ".png")))
                }
                print("menu bar: \(shown), title '\(item.button?.title ?? "")', at \(item.button?.window?.frame ?? .zero), window open \(panel?.isVisible == true)")
                func titles(_ m: NSMenu) -> String { m.items.filter { !$0.isSeparatorItem }.map { $0.title + ($0.submenu.map { " (\(titles($0)))" } ?? "") }.joined(separator: ", ") }
                print("menus: \(titles(menu)); pet: \(titles(pet.menu)); says: \(pet.saying ?? "nothing")")
                if let b = pet.body, let c = pet.bubble { print("bubble at \(c.frame.minX - b.frame.minX), \(c.frame.minY - b.frame.minY)") }
                NSApp.terminate(nil)
            }
        }
    }

    /// Opening the app again, for example from Finder, shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { if panel == nil { toggle() }; return false }

    private func updateIcon() {
        let coat = Coat(rawValue: UserDefaults.standard.string(forKey: Key.coat) ?? "") ?? .mint, mood = store.mood, waiting = store.waiting
        let left = store.focus.left
        let look = "\(Friend.chosen) \(coat) \(mood) \(waiting)" + (left.map { " focus \($0)" } ?? "")
        guard look != shown, let button = item.button else { return }
        shown = look
        button.image = Blob(friend: .chosen, mood: mood, coat: coat, tiny: true).image(CGSize(width: 24, height: 19))
        button.title = waiting > 0 ? " \(waiting)" : left.map { " \($0)m" } ?? ""
        button.setAccessibilityLabel(waiting > 0 ? "Blobkin, \(waiting) waiting" : left.map { "Blobkin, focusing, \($0) minutes left" } ?? "Blobkin, \(mood.rawValue)")
    }

    /// A click opens the window, a right-click or Control-click the menu.
    @objc private func pressed() {
        let e = NSApp.currentEvent
        guard e?.type == .rightMouseUp || (e?.type == .leftMouseUp && e?.modifierFlags.contains(.control) == true) else { toggle(); return }
        if panel != nil { close() }
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil // so the next click opens the window again
    }
    private var menu: NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "Open Blobkin", action: #selector(openFromMenu), keyEquivalent: "").target = self
        store.focus.addItems(to: m)
        m.addItem(withTitle: "What Can You Do?", action: #selector(openBook), keyEquivalent: "").target = self
        m.addItem(withTitle: "Write a Letter…", action: #selector(write), keyEquivalent: "").target = self
        m.addItem(.separator())
        store.addHelperItem(to: m)
        store.updates.addItem(to: m)
        m.addItem(withTitle: "Quit Blobkin", action: #selector(NSApplication.terminate), keyEquivalent: "")
        return m
    }
    @objc private func openFromMenu() { closedAt = .distantPast; if panel == nil { toggle() } }

    @objc private func openBook() { closedAt = .distantPast; flip(beside: nil, on: .tricks) }

    @objc private func write() { closedAt = .distantPast; flip(beside: nil, on: .letter) }

    @objc private func toggle() { flip(beside: nil) }

    /// Under the menu bar icon, or next to the desktop pet when it was opened from there.
    private func flip(beside pip: CGRect?, on page: Page = .home) {
        if panel != nil { close(); if page == .home { return }; closedAt = .distantPast }
        // The click that closed the window can also reach the menu bar button.
        guard Date().timeIntervalSince(closedAt) > 0.25, let bar = item.button?.window else { return }
        store.checkHelper()
        store.refresh()
        let p = Panel(BlobkinWindow(store: store, page: page)), size = BlobkinWindow.size
        p.onCancel = { [weak self] in self?.close() }
        let screen = (bar.screen ?? NSScreen.main)?.frame ?? .zero
        let x = min(max(bar.frame.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        var at = CGPoint(x: x, y: bar.frame.minY - 6 - size.height)
        if let pip, let area = (NSScreen.screens.first { $0.frame.intersects(pip) } ?? NSScreen.main)?.visibleFrame { at = Smalltalk.beside(pip, size, in: area) }
        p.setFrame(CGRect(origin: at, size: size), display: true)
        panel = p
        // Tests stay out of sight and leave the keyboard alone.
        if testing, let look = option("--look") { p.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        if testing { p.setFrameOrigin(CGPoint(x: -9000, y: 200)); p.orderFrontRegardless(); return }
        p.makeKeyAndOrderFront(nil)
        item.button?.highlight(pip == nil)
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated {
            // The answer to macOS's question about the place is a click outside, too.
            if let self, !self.store.sky.looking { self.close() }
        } }
    }

    /// Drops the window completely, so nothing animates while it is closed.
    private func close() {
        clicks.map(NSEvent.removeMonitor)
        clicks = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        closedAt = Date()
        item.button?.highlight(false)
    }
}

let args = CommandLine.arguments
func option(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

if args.contains("--links") {
    // Where "Show me" would go for every session, without going there.
    for s in Engine().collect().sessions { print(s.name, "→", Doorway.link(s)?.absoluteString ?? "only the app") }
} else if args.contains("--dump") {
    // Prints what Blobkin sees, for checking it against other tools.
    let now = option("--dump").flatMap(Double.init) ?? Date().timeIntervalSince1970 * 1000
    print(String(data: try JSONEncoder().encode(Engine().collect(now: now)), encoding: .utf8)!)
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if let folder = option("--movie") { if #available(macOS 13, *) { Movie.make(to: folder, scale: option("--scale").flatMap(Double.init).map { CGFloat($0) } ?? 2) } else { print("Needs macOS 13.") }; return }
        if let folder = option("--pictures") { if #available(macOS 13, *) { Demo.pictures(to: folder) } else { print("Needs macOS 13.") }; return }
        let delegate = AppDelegate(demo: option("--demo").flatMap(Mood.init))
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
