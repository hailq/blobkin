import BlobkinCore
import SwiftUI

/// Which tricks someone knows, and the present after an update. Stays on this Mac.
@MainActor
final class Tricks: ObservableObject {
    @Published private(set) var known: Set<Trick> = []
    /// New since the last version, until someone has unpacked it.
    @Published private(set) var present: [Trick] = []
    /// Pip has put the box on the desktop once.
    private(set) var offered = false
    private let keep: Bool
    var onChange: () -> Void = {}, onShow: (Trick) -> Void = { _ in }

    /// Tests: --tricks boop,shake are known, and --present for an update from 0.16.
    init(keep: Bool) {
        self.keep = keep
        let u = UserDefaults.standard
        guard keep else {
            known = Set((option("--tricks") ?? "").split(separator: ",").compactMap { Trick(rawValue: String($0)) })
            if args.contains("--present") { present = Trick.new(since: "0.16", now: "0.17") }
            return
        }
        known = Set((u.stringArray(forKey: Key.tricks) ?? []).compactMap(Trick.init))
        guard let now = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { return }
        present = (u.stringArray(forKey: Key.present) ?? []).compactMap(Trick.init)
        offered = u.bool(forKey: Key.presentOffered)
        // Up to 0.15 nobody wrote the version down. Someone who is new here has everything to discover, and gets the book instead.
        let old = u.string(forKey: Key.version) ?? (Welcome.over(u.integer(forKey: Key.welcome)) ? "0.15" : now)
        if u.string(forKey: Key.version) != now { u.set(now, forKey: Key.version) }
        let new = Trick.new(since: old, now: now)
        if !new.isEmpty { present = new; offered = false; save() }
    }

    func know(_ t: Trick) { learn([t]) }
    private func learn(_ s: Set<Trick>) {
        guard !s.isSubset(of: known) else { return }
        known.formUnion(s); save()
    }
    /// What people do without the book counts, too.
    func look(_ store: Store) {
        var s = Set(Trick.allCases.filter { t in t.sticker.map { store.album.stickers.date($0) != nil } ?? false })
        if store.focus.timer != nil { s.insert(.focus) }
        if !store.muted.isEmpty { s.insert(.mute) }
        if store.sky.city != nil { s.insert(.weather) }
        if store.heard.contains(where: \.away) { s.insert(.far) }
        learn(s)
    }
    func offer() { offered = true; save() }
    func unpack() { guard !present.isEmpty else { return }; present = []; save(); onChange() }
    private func save() {
        guard keep else { return }
        let u = UserDefaults.standard
        u.set(known.map(\.rawValue).sorted(), forKey: Key.tricks)
        u.set(present.map(\.rawValue), forKey: Key.present); u.set(offered, forKey: Key.presentOffered)
    }
}

/// Pip doing its trick, on a colored card.
struct TrickPicture: View {
    var trick: Trick, known = true
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint

    private var back: UInt32 {
        switch trick {
        case .boop: 0xffc9d6
        case .shake: 0xffd3b0
        case .edge: 0x9fd8f0
        case .cookie: 0xbfe6f7
        case .focus: 0xe2d8ff
        case .workout: 0xffe39a
        case .mute: 0xc8edd9
        case .watch: 0xf7b08a
        case .weather: 0xa9d8f7
        case .far: 0xcfc2ff
        case .letter: 0xbfe0ff
        }
    }
    private var symbol: String? {
        switch trick { case .boop: "hand.tap.fill"; case .shake: "arrow.left.and.right"; case .mute: "bell.slash.fill"; case .far: "desktopcomputer"; default: nil }
    }
    private var pip: Blob {
        var b = Blob(friend: friend, mood: .happy, coat: coat)
        switch trick {
        case .boop: b.hop = 0.35
        case .edge: b.lean = -60
        case .cookie: b.mouth = .open
        case .focus: b.mood = .focus
        case .workout: b.mood = .focus; b.workout = .lift; b.time = 0.6
        case .watch: b.watch = true
        case .weather: b.weather = Weather(kind: .rain, celsius: 12, day: true, at: Date())
        case .letter: b.mood = .wave
        case .shake, .mute, .far: break
        }
        return b
    }
    var body: some View {
        Canvas { g, s in
            let shift = trick == .edge ? s.width * 0.3 : 0
            pip.draw(g, in: CGRect(x: shift, y: s.height * 0.04, width: s.width, height: s.height * 0.94))
            if trick == .letter { Stationery.envelope(Pen(g), CGRect(x: s.width * 0.56, y: s.height * 0.6, width: s.width * 0.4, height: s.width * 0.28)) }
            if trick == .cookie { Cookie.draw(Pen(g), CGRect(x: s.width * 0.68, y: s.height * 0.56, width: s.width * 0.28, height: s.width * 0.28), part: 1) }
        }
        .overlay(alignment: .topTrailing) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(Color(0x43203f)).frame(width: 20, height: 20).background(Color(0xfff8f3), in: Circle()).padding(3) }
        }
        .background(Color(back)).clipShape(RoundedRectangle(cornerRadius: 14))
        .opacity(known ? 1 : 0.4).accessibilityHidden(true)
    }
}

/// All tricks: the ones you know in color, the others faded until you try them.
struct TricksPage: View {
    @ObservedObject var store: Store
    @ObservedObject var tricks: Tricks
    @Binding var page: Page
    @State private var picked: Trick?

    var body: some View {
        let now = picked ?? Trick.allCases.first { !tricks.known.contains($0) } ?? .boop
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                TrickPicture(trick: now).frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 4) {
                    Text(now.title).font(.pip(16, .bold))
                    Text(now.text).font(.pip(12)).fixedSize(horizontal: false, vertical: true)
                    ShowTrick(store: store, trick: now, page: $page)
                }
                Spacer(minLength: 0)
            }
            .padding(10).frame(minHeight: 124).background(Look.lilac, in: RoundedRectangle(cornerRadius: 16))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 6) {
                ForEach(Trick.allCases) { t in
                    let known = tricks.known.contains(t)
                    Button { picked = t } label: {
                        VStack(spacing: 2) {
                            TrickPicture(trick: t, known: known).frame(height: 50)
                            Text(t.title).font(.pip(10, .medium)).foregroundStyle(known ? Look.ink : Look.soft).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(.horizontal, 2).padding(.vertical, 3).background(t == now ? Look.tile : .clear, in: RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(known ? t.title : "\(t.title), not tried yet").accessibilityAddTraits(t == now ? .isSelected : [])
                }
            }
            let left = Trick.allCases.filter { !tricks.known.contains($0) }.count
            Text(left == 0 ? "You know all my tricks!" : left == 1 ? "One faded trick is new to you. Try it!" : "The \(left) faded ones are new to you. Pick one and try it!").font(.pip(12)).foregroundStyle(Look.soft)
        }
        .padding(12)
    }
}

/// What an update brought. Pip shows it instead of a list of changes.
struct PresentPage: View {
    @ObservedObject var store: Store
    @Binding var page: Page
    /// Kept here, because unpacking empties the box.
    @State private var inside: [Trick]
    init(store: Store, page: Binding<Page>) { self.store = store; _page = page; _inside = State(initialValue: store.tricks.present) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(inside.count == 1 ? "I learned a new trick!" : "I learned new tricks!").font(.pip(16, .bold)).accessibilityAddTraits(.isHeader)
            ForEach(inside) { t in
                HStack(spacing: 10) {
                    TrickPicture(trick: t).frame(width: 66, height: 66)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack { Text(t.title).font(.pip(14, .semibold)); Spacer(minLength: 0); ShowTrick(store: store, trick: t, page: $page) }
                        Text(t.text).font(.pip(12)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(6).background(Look.tile, in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer(minLength: 0)
            Pill("What else can you do?") { page = .tricks }.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .onAppear { store.tricks.unpack() }
    }
}

private struct ShowTrick: View {
    var store: Store, trick: Trick
    @Binding var page: Page
    var body: some View {
        // Without a place there is no weather to dress for.
        if trick == .weather, store.sky.now == nil { Pill("Set it up", hot: true) { page = .settings } }
        else if trick == .letter { Pill("Write", hot: true) { page = .letter } } // this one is a page
        else { Pill("Show me", hot: true) { store.tricks.onShow(trick) } }
    }
}

/// The box next to Pip.
enum Box {
    static func draw(_ g: Pen, _ r: CGRect) {
        var g = g
        g.translateBy(x: r.minX, y: r.minY); g.scaleBy(x: r.width / 60, y: r.height / 60)
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: CGFloat, _ color: UInt32) { g.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: c), with: .color(Color(color))) }
        box(7, 26, 46, 32, 5, 0xef6f8f); box(25, 26, 10, 32, 0, 0xffd166)
        box(3, 17, 54, 13, 4, 0xf78fa9); box(25, 17, 10, 13, 0, 0xffe39a)
        for d in ["M30 17C22 2 8 6 13 14C16 18 24 18 30 17Z", "M30 17C38 2 52 6 47 14C44 18 36 18 30 17Z"] { g.fill(Path(svg: d), with: .color(Color(0xffd166))) }
        g.fill(Path(ellipseIn: CGRect(x: 26, y: 12, width: 8, height: 8)), with: .color(Color(0xf2b632)))
    }
}
