import AppKit
import Sparkle

/// New versions, by Sparkle. Nothing goes online before the welcome is over with its switch on, or someone asks for a check. A new version
/// never opens a window by itself: the window and the pet mention it, and a click shows what is new.
@MainActor
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    /// The new version that waits for a click.
    private(set) var ready: String?
    /// The pet has said it, or there was a click.
    private(set) var told = false
    var onChange: () -> Void = {}, onWindow: () -> Void = {}
    private var controller: SPUStandardUpdaterController?
    private var pretend: Bool? // the switch in tests

    init(demo: Bool, fixed: String?) {
        super.init()
        ready = fixed
        if demo, option("--updates") != nil || args.contains("--every-row") { pretend = option("--updates") == "on" }
        // Only the real app can replace itself. The bare program and the demo go without.
        guard !demo, fixed == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    var possible: Bool { controller != nil || pretend != nil }
    var on: Bool {
        get { pretend ?? (controller?.updater.automaticallyChecksForUpdates == true) }
        set {
            if pretend != nil { pretend = newValue }
            onChange() // the switch moves at once
            controller?.updater.automaticallyChecksForUpdates = newValue
            if newValue { controller?.updater.checkForUpdatesInBackground() }
            onChange()
        }
    }

    /// Ask once in the window, when it is still off after a week. The answer counts for good, and so does the switch in Settings.
    var asks: Bool { possible && !on && !UserDefaults.standard.bool(forKey: Key.updatesDecided) && Together.days > 7 }
    func decide(_ yes: Bool) { UserDefaults.standard.set(true, forKey: Key.updatesDecided); on = yes }

    /// Looks now and shows the answer, or shows the version that was already found.
    @objc func check() {
        told = true
        onWindow()
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
        onChange()
    }
    func later() { told = true; onChange() }

    func addItem(to m: NSMenu) {
        guard possible else { return }
        m.addItem(withTitle: ready.map { "Update to Blobkin \($0)…" } ?? "Check for Updates…", action: #selector(check), keyEquivalent: "").target = self
    }

    // MARK: Sparkle asks

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let version = update.displayVersionString
        MainActor.assumeIsolated { if version != ready { told = handleShowingUpdate }; ready = version; onChange() }
    }
    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { MainActor.assumeIsolated { told = true; onChange() } }
    nonisolated func standardUserDriverWillFinishUpdateSession() { MainActor.assumeIsolated { ready = nil; onChange() } }
}
