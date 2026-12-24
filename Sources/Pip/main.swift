import AppKit
import PipCore
import SwiftUI

/// The window under the menu bar. It takes clicks and keys without pulling focus from the app in front.
final class Panel: NSPanel {
    var onCancel: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }

    init(_ view: some View) {
        super.init(contentRect: CGRect(origin: .zero, size: PipWindow.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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

    init(demo: Mood?) { store = Store(demo: demo.map { Demo.snapshot($0) }) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.imagePosition = .imageLeading
        store.onChange = { [weak self] in self?.updateIcon() }
        store.onShow = { [weak self] in self?.close() }
        store.start()
        updateIcon()
        if let file = option("--selfie") { selfie(file, after: option("--after").flatMap(Double.init) ?? 6) }
        else if !store.isDemo, UserDefaults.standard.object(forKey: Key.welcome) == nil || UserDefaults.standard.integer(forKey: Key.welcome) <= Welcome.steps {
            // First run: say hello without waiting for a click. The menu bar needs a moment to place the icon.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in if panel == nil { toggle() } }
        }
    }

    /// Opens the real window, saves a picture of it and quits. For checking a build without touching the screen.
    private func selfie(_ file: String, after seconds: Double) {
        toggle()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in
            if panel == nil { toggle() }
            // Clicks at x,y from the window's bottom left corner, then keys, through the same queue as real ones.
            var wait = 0.0
            func later(_ make: @escaping (Int) -> NSEvent?) {
                wait += 0.15
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in if let p = panel, let e = make(p.windowNumber) { NSApp.postEvent(e, atStart: false) } }
            }
            for c in (option("--click") ?? "").split(separator: "/") {
                let xy = c.split(separator: ",").compactMap { Double($0) }
                guard xy.count == 2 else { continue }
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    later { NSEvent.mouseEvent(with: t, location: CGPoint(x: xy[0], y: xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: $0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) }
                }
            }
            for c in option("--type") ?? "" {
                later { NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: $0, context: nil, characters: String(c), charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: 0) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait + 0.5) { [self] in
                if let v = panel?.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
                }
                print("menu bar: \(shown), title '\(item.button?.title ?? "")', at \(item.button?.window?.frame ?? .zero), window open \(panel?.isVisible == true)")
                NSApp.terminate(nil)
            }
        }
    }

    /// Opening the app again, for example from Finder, shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { if panel == nil { toggle() }; return false }

    private func updateIcon() {
        let coat = Coat(rawValue: UserDefaults.standard.string(forKey: Key.coat) ?? "") ?? .mint, mood = store.mood, waiting = store.waiting
        let look = "\(coat) \(mood) \(waiting)"
        guard look != shown, let button = item.button else { return }
        shown = look
        button.image = Blob(mood: mood, coat: coat, tiny: true).image(CGSize(width: 24, height: 19))
        button.title = waiting > 0 ? " \(waiting)" : ""
        button.setAccessibilityLabel(waiting > 0 ? "Pip, \(waiting) waiting" : "Pip, \(mood.rawValue)")
    }

    @objc private func toggle() {
        if panel != nil { close(); return }
        // The click that closed the window can also reach the menu bar button.
        guard Date().timeIntervalSince(closedAt) > 0.25, let bar = item.button?.window else { return }
        store.checkHelper()
        store.refresh()
        let p = Panel(PipWindow(store: store)), size = PipWindow.size
        p.onCancel = { [weak self] in self?.close() }
        let screen = (bar.screen ?? NSScreen.main)?.frame ?? .zero
        let x = min(max(bar.frame.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        p.setFrame(CGRect(x: x, y: bar.frame.minY - 6 - size.height, width: size.width, height: size.height), display: true)
        p.makeKeyAndOrderFront(nil)
        panel = p
        item.button?.highlight(true)
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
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

if args.contains("--dump") {
    // Prints what Pip sees, for checking it against other tools.
    let now = option("--dump").flatMap(Double.init) ?? Date().timeIntervalSince1970 * 1000
    print(String(data: try JSONEncoder().encode(Engine().collect(now: now)), encoding: .utf8)!)
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if let folder = option("--pictures") { Demo.pictures(to: folder); return }
        let delegate = AppDelegate(demo: option("--demo").flatMap(Mood.init))
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
