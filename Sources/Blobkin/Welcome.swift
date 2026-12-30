import BlobkinCore
import SwiftUI

/// The first run: meet Pip, look for Claude Code and Codex, let Pip out on the desktop, choose how Pip may call you.
/// Nothing is switched on here without a click, here or in the question macOS asks about the place, and closing the window half way keeps the place.
struct Welcome: View {
    /// 4 meant "over" up to 0.12, so it stays free.
    static let steps = [1, 2, 3, 5], done = 6
    static func over(_ step: Int) -> Bool { step == 4 || step >= done }

    @ObservedObject var store: Store
    @Binding var step: Int
    @AppStorage(Key.coat) private var coat = Coat.mint
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.quiet) private var quiet = false
    @AppStorage(Key.notify) private var notify = false
    @AppStorage(Key.pet) private var pet = false
    @AppStorage(Key.drags) private var drags = 0
    @AppStorage(Key.askedPet) private var askedPet = false
    @AppStorage(Key.askedNotify) private var askedNotify = false
    @AppStorage(Key.askedHelper) private var askedHelper = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var login = LoginItem.on

    private var words: (Mood, String, String) {
        switch step {
        case 1: return (.wave, "Hi! I’m new here.", "I’ll watch your AI sessions, so you don’t have to.")
        case 2: return (.focus, "May I peek?", "I look for Claude Code and Codex on this Mac.")
        case 3:
            if !pet { return (.happy, "May I come out?", "I can live on your desktop, too.") }
            return drags >= Key.knowsShaking ? (.cheer, "You’ve got it!", "That’s how you get me out of the way.") : (.happy, "I’m out here!", "Now shake the pointer over me.")
        default: return (.cheer, "All set!", "I live up in your menu bar. Click me any time.")
        }
    }

    var body: some View {
        let (mood, title, text) = words, moving = !quiet && !reduceMotion
        VStack(spacing: 0) {
            ZStack {
                Canvas { g, s in Scene(night: false).draw(g, s) }
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { time in
                    Canvas { g, s in Blob(friend: friend, mood: mood, coat: coat, time: moving ? time.date.timeIntervalSinceReferenceDate : nil).draw(g, in: CGRect(origin: .zero, size: s)) }
                }
                .frame(width: 168, height: 160).padding(.top, 8).accessibilityHidden(true)
                .opacity(step == 3 && pet ? 0 : 1) // it is on the desktop now
            }
            .frame(height: 176).clipped()
            VStack(spacing: 3) {
                Text(title).font(.pip(20, .bold)).accessibilityAddTraits(.isHeader)
                Text(text).font(.pip(13)).foregroundStyle(Look.soft)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.horizontal, 16)
            ScrollView {
                Group {
                    switch step {
                    case 1: meet
                    case 2: peek
                    case 3: out
                    default: call
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .calmScroll()
            VStack(spacing: 10) {
                buttons
                HStack(spacing: 6) {
                    ForEach(Self.steps, id: \.self) { i in Capsule().fill(i == step ? Look.hot : Look.line).frame(width: i == step ? 22 : 8, height: 8) }
                }
                .accessibilityElement().accessibilityLabel("Step \((Self.steps.firstIndex(of: step) ?? 0) + 1) of \(Self.steps.count)")
            }
            .padding(.horizontal, 16).padding(.bottom, 14)
        }
    }

    private var meet: some View {
        VStack(spacing: 14) {
            Text("Who am I, and what’s my name?").font(.pip(13, .semibold))
            FriendPicker(store: store)
            NameField().frame(width: 180)
            HStack(spacing: 8) { CoatPicker(store: store, size: 30) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var peek: some View {
        VStack(spacing: 8) {
            if store.helperOn != nil {
                if asksForHelper {
                    tile("Claude Code needs a small helper",
                         "It adds a few lines to Claude Code’s settings, so I can hear questions and see your limits. In the terminal it also adds a status line. It never notes what you or Claude write. You can take it out in Settings.", Look.butter)
                    if let p = store.helperProblem { Text(p + ".").font(.pip(12)).fixedSize(horizontal: false, vertical: true) }
                } else {
                    tile("Claude Code is ready", store.helperOn == true ? "My helper is in place." : "AI Cockpit’s helper already tells me everything.", Look.mint)
                }
            }
            if store.hasCodex { tile("Codex is ready", "Nothing to set up.", Look.mint) }
            if store.helperOn == nil && !store.hasCodex { tile("I can’t see either one yet", "That’s fine. I’ll notice when you start using them.", Look.tile) }
        }
    }

    @ViewBuilder private var out: some View {
        VStack(spacing: 8) {
            if pet {
                tile("Shake the pointer over me", "I hop to a better place. Twice, and I hide at the side of the screen.", drags >= Key.knowsShaking ? Look.mint : Look.butter, done: drags >= Key.knowsShaking)
                tile("Drag me", "Carry me anywhere. At the left or right side I hide and only look out.", Look.tile)
                tile("Click me", "I tell you what’s going on. A right-click has cookies and a focus timer.", Look.tile)
            } else {
                tile("I tell you right away", "When a session has a question or is finished, I say so.", Look.mint)
                tile("Your windows come first", "Am I in your way? Shake the pointer over me, and I hop aside.", Look.butter)
            }
        }
    }

    private var call: some View {
        VStack(alignment: .leading, spacing: 12) {
            CityPicker(sky: store.sky).onAppear { store.sky.lookOnce() }
            Switch("Notifications", store.notificationsBlocked ? "Turned off in \(macSettings), Notifications" : "A tap on the shoulder when a session needs you",
                   Binding(get: { notify }, set: { if $0 { store.enableNotifications() } else { notify = false } }))
            Switch("Open at login", "I’m there when your Mac starts", loginSwitch($login))
            if store.updates.possible { Switch("Updates", "I look for a new version once a day", Binding(get: { store.updates.on }, set: { store.updates.on = $0 })) }
        }
    }

    private var asksForHelper: Bool { store.offerHelper }

    @ViewBuilder private var buttons: some View {
        switch step {
        case 1: Wide("Nice to meet you", hot: true) { step = 2 }
        case 2:
            if asksForHelper {
                HStack(spacing: 8) {
                    Wide("Not now") { askedHelper = true; step = 3 }
                    Wide("Add the helper", hot: true) { store.setHelper(true); if store.helperOn == true { askedHelper = true } }
                }
            } else { Wide("Next", hot: true) { step = 3 } }
        case 3:
            if pet { Wide("Next", hot: true) { askedPet = true; step = 5 } }
            else {
                HStack(spacing: 8) {
                    Wide("Stay inside") { askedPet = true; step = 5 }
                    Wide("Come out!", hot: true) { pet = true }
                }
            }
        default: Wide("Let’s go", hot: true) { askedNotify = true; UserDefaults.standard.set(true, forKey: Key.askedUpdates); step = Self.done }
        }
    }

    private func tile(_ title: String, _ text: String, _ color: Color, done: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) { Text(title).font(.pip(13, .semibold)); if done { Image(systemName: "checkmark.circle.fill").accessibilityLabel("done") } }
            Text(text).font(.pip(12)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
        .background(color, in: RoundedRectangle(cornerRadius: 16)).accessibilityElement(children: .combine)
    }
}

private struct Wide: View {
    var text: String, hot = false, action: () -> Void
    init(_ text: String, hot: Bool = false, action: @escaping () -> Void) { self.text = text; self.hot = hot; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(text).font(.pip(14, .semibold)).frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(hot ? Look.onHot : Look.ink).background(hot ? Look.hot : Look.tile, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The pet's own name. Empty means Pip.
struct NameField: View {
    @AppStorage(Key.name) private var name = ""
    var body: some View {
        TextField("Pip", text: Binding(get: { name }, set: { name = String($0.prefix(14)) }))
            .textFieldStyle(.plain).font(.pip(14, .semibold)).multilineTextAlignment(.center)
            .padding(.horizontal, 10).frame(height: 30).background(Look.tile, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Look.line)).accessibilityLabel("Name")
            .help("Give me a name")
    }
}

struct CoatPicker: View {
    @ObservedObject var store: Store
    var size: CGFloat = 24
    @AppStorage(Key.coat) private var coat = Coat.mint
    var body: some View {
        ForEach(Coat.allCases) { c in
            Button { coat = c; store.onChange() } label: {
                Circle().fill(c.body).frame(width: size, height: size).padding(3)
                    .overlay(Circle().strokeBorder(coat == c ? Look.hot : .clear, lineWidth: 2.5)).contentShape(Circle())
            }
            .buttonStyle(.plain).accessibilityLabel(c.rawValue).accessibilityAddTraits(coat == c ? .isSelected : [])
        }
    }
}

struct Switch: View {
    var title: String, text: String
    @Binding var on: Bool
    init(_ title: String, _ text: String, _ on: Binding<Bool>) { self.title = title; self.text = text; _on = on }
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.pip(13, .semibold))
                Text(text).font(.pip(12)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle(title, isOn: $on).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Color(0x2b8f6c))
        }
    }
}

@MainActor func loginSwitch(_ on: Binding<Bool>) -> Binding<Bool> {
    Binding(get: { on.wrappedValue }, set: { new in
        try? LoginItem.set(new)
        on.wrappedValue = LoginItem.on
    })
}
