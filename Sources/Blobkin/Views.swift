import BlobkinCore
import SwiftUI

private func mix(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(nsColor: NSColor(name: nil) { a in NSColor(a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? Color(dark) : Color(light)) })
}
enum Look {
    static let ink = mix(0x43203f, 0xffeef0), soft = mix(0x7a4a68, 0xd9b9d3), card = mix(0xfff8f3, 0x33203f), tile = mix(0xffe9e0, 0x4b3163)
    static let hot = mix(0xc62f63, 0xff9dbb), onHot = mix(0xffffff, 0x43203f), line = mix(0xe3b5aa, 0x7a5f92)
    static let butter = mix(0xffe39a, 0x6b5324), mint = mix(0xc3f0dd, 0x245748), lilac = mix(0xe2d8ff, 0x51408a)
    static let claude = Color(0xef6f8f), codex = Color(0x7f78dd)
    static let claudeTile = mix(0xffe1e8, 0x5c2f4f), codexTile = mix(0xe8e5ff, 0x3d3a78)
}

/// Claude is pink with a sparkle, Codex violet with a code sign.
/// These are Blobkin's own signs, not the companies' logos.
extension Provider {
    var color: Color { self == .claude ? Look.claude : Look.codex }
    var tile: Color { self == .claude ? Look.claudeTile : Look.codexTile }
    var symbol: String { self == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right" }
}

struct Badge: View {
    var provider: Provider, size: CGFloat = 22
    var body: some View {
        Image(systemName: provider.symbol).font(.system(size: size * (provider == .claude ? 0.6 : 0.42), weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(provider.color, in: RoundedRectangle(cornerRadius: size * 0.32)).accessibilityHidden(true)
    }
}
extension Font {
    static func pip(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

func clock(_ t: Millis) -> String { Date(timeIntervalSince1970: t / 1000).formatted(date: .omitted, time: .shortened) }
func refill(_ t: Millis, now: Millis) -> String {
    t - now < 20 * hour ? clock(t) : Date(timeIntervalSince1970: t / 1000).formatted(.dateTime.weekday(.abbreviated).hour().minute())
}

enum Page: String, CaseIterable { case home = "Home", tokens = "Tokens", outfits = "Outfits", stickers = "Stickers", settings = "Settings"
    /// Without a tab: they open from the book in the corner, the menus and the box.
    case tricks = "Tricks", present = "Present", letter = "Letter"
    static let tabs: [Page] = [.home, .tokens, .outfits, .stickers, .settings]
}

struct BlobkinWindow: View {
    @ObservedObject var store: Store
    @State var page = Page.home
    var still = false // for pictures
    @AppStorage(Key.welcome) private var welcome = 1

    static let size = CGSize(width: 340, height: 560)

    var body: some View {
        Group { if !Welcome.over(welcome) && (!store.isDemo || args.contains("--first-run")) { Welcome(store: store, step: $welcome) } else { pages } }
            .foregroundStyle(Look.ink)
            .background(Look.card)
            .frame(width: Self.size.width, height: Self.size.height)
            .overlay { if let thrown { Confetti(start: thrown) } }
            .onAppear { if !still, Welcome.over(welcome), Party.due() { thrown = Date() } }
    }
    @State private var thrown: Date?

    private var pages: some View {
        VStack(spacing: 0) {
            Header(store: store, sky: store.sky, tricks: store.tricks, post: store.post, page: $page, still: still)
            Group {
                switch page {
                case .home: Home(store: store, sky: store.sky, tricks: store.tricks, post: store.post, page: $page)
                case .tokens: Tokens(store: store)
                case .outfits: Outfits(store: store)
                case .stickers: AlbumPage(store: store, album: store.album, still: still)
                case .settings: Settings(store: store, sky: store.sky, page: $page)
                case .tricks: TricksPage(store: store, tricks: store.tricks, page: $page)
                case .letter: LetterPage(store: store, post: store.post, page: $page)
                case .present: PresentPage(store: store, page: $page)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            Tabs(album: store.album, page: $page)
        }
    }
}

struct Tabs: View {
    @ObservedObject var album: Album
    @Binding var page: Page
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Page.tabs, id: \.self) { p in
                let new = p == .stickers && page != p ? album.stickers.new.count : 0
                Button { page = p } label: {
                    Text(p.rawValue).font(.pip(13, page == p ? .semibold : .medium)).lineLimit(1).fixedSize().frame(maxWidth: .infinity, minHeight: 32)
                        .background(page == p ? Look.card : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .topTrailing) { if new > 0 { Circle().fill(Look.hot).frame(width: 7, height: 7).padding(3) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(new > 0 ? "\(p.rawValue), \(new) new" : p.rawValue).accessibilityAddTraits(page == p ? .isSelected : [])
            }
        }
        .padding(6).background(Look.tile)
    }
}

struct Header: View {
    @ObservedObject var store: Store
    @ObservedObject var sky: Sky
    @ObservedObject var tricks: Tricks
    @ObservedObject var post: Post
    @Binding var page: Page
    var still: Bool
    @AppStorage(Key.quiet) private var quiet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var booped: Date?
    @State private var boops = 0
    @State private var wish: String?
    @State private var spin = Spin()
    @State private var dizzy = false

    private var words: (String, String) {
        guard let s = store.snapshot else { return ("Waking up…", "Reading the last three weeks.") }
        if dizzy { return ("Whoa…", "Everything is spinning!") }
        if let wish { return ("For you!", wish) }
        if booped != nil { return (LivePip.giggle(boops), "That tickles.") }
        if page == .letter, store.mood != .wave { return post.ready == nil ? ("A letter? For me?", "I read every word. Twice!") : ("Thank you!", "You made my day.") }
        if store.mood != .wave {
            if store.focus.timer != nil { return ("Shh, focusing", store.focus.leftWords + ". Only questions get through.") }
            if let t = store.focus.finished { return (Focus.doneTitle, Focus.done(t)) }
        }
        switch store.mood {
        case .happy:
            if let day = Together.special { return (day.title, day.text) }
            if let p = store.pastime { return (p.header, "Nothing needs you right now.") }
            return s.limits.isEmpty && s.active.isEmpty ? ("Hello!", "Start Claude Code or Codex and I’ll watch.") : ("All calm!", "A good time for something big.")
        case .focus:
            let title = switch store.workout { case .run: "On the run!"; case .lift: "One more rep!"; case .bike: "Pedal, pedal!"; case nil: "Shh, we’re working" }
            return (title, "Nothing needs you right now.")
        case .wave: return ("Over here!", store.waiting == 1 ? "Someone has a question for you." : "\(store.waiting) sessions need you.")
        case .cheer: return (store.pastime == .rest ? "Phew! We did it!" : "We did it!", "Finished and ready to look at.")
        case .hungry: return ("Getting hungry…", store.hungryWords)
        case .nap:
            let wake = s.active.compactMap { s.tightest($0, at: store.now)?.resetsAt }.min()
            return ("Zzz…", wake.map { "Out of cookies. I’ll wake up at \(refill($0, now: store.now))." } ?? "Out of cookies.")
        }
    }

    var body: some View {
        let newYear = Together.special == .newYear, alive = !still && !quiet && !reduceMotion && (sky.now != nil || newYear)
        ZStack(alignment: .topTrailing) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !alive)) { time in
                Canvas { g, s in Scene(night: sky.night, weather: sky.now, time: alive ? time.date.timeIntervalSinceReferenceDate : nil, fireworks: newYear).draw(g, s) }
            }
            HStack(spacing: 0) {
                LivePip(store: store, sky: sky, gym: store.gym, booped: booped, dizzy: dizzy, moving: !still, wished: wish != nil, headroom: 16)
                .frame(width: 142, height: 152)
                .contentShape(Rectangle())
                .onTapGesture {
                    let t = Date()
                    if dizzy { return }
                    store.album.add(.boop)
                    if spin.click(at: t), store.mood != .nap {
                        dizzy = true; store.album.add(.dizzy)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { dizzy = false }
                    }
                    booped = t; boops += 1
                    if Together.special == .lunarNewYear, store.mood != .nap {
                        let w = SpecialDay.wish(boops); wish = w
                        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if wish == w { wish = nil } }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if booped == t { booped = nil } }
                }
                .accessibilityElement().accessibilityLabel("Pip").accessibilityAddTraits(.isButton)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.0).font(.pip(16, .bold))
                    Text(words.1).font(.pip(13)).foregroundStyle(Look.soft)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(alignment: .leading) {
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4).fill(Look.card).frame(width: 14, height: 14).rotationEffect(.degrees(45)).offset(x: -5)
                        RoundedRectangle(cornerRadius: 18).fill(Look.card)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .padding(.top, 2)
            }
            .padding(.trailing, 14)
            Button { page = page == .tricks ? .home : .tricks } label: {
                Image(systemName: "book.closed.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(page == .tricks ? Look.onHot : Look.ink).frame(width: 26, height: 26).background(page == .tricks ? Look.hot : Look.card, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).help("What can you do?").accessibilityLabel("What can Pip do?").padding(8)
            if let w = sky.now, let city = sky.city {
                HStack(spacing: 4) {
                    Image(systemName: w.symbol).accessibilityHidden(true)
                    Text(city.name)
                    Text(w.words(fahrenheit: usesFahrenheit)).layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
                    .font(.pip(11, .medium)).lineLimit(1).padding(.horizontal, 8).frame(height: 20).background(Look.card, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 10).padding(.bottom, 6).padding(.leading, 130)
            }
        }
        .frame(height: 152).clipped()
    }
}

struct Home: View {
    @ObservedObject var store: Store
    @ObservedObject var sky: Sky
    @ObservedObject var tricks: Tricks
    @ObservedObject var post: Post
    @Binding var page: Page
    @AppStorage(Key.notify) private var notify = false
    @AppStorage(Key.askedNotify) private var asked = false
    @AppStorage(Key.askedPet) private var askedPet = false
    @AppStorage(Key.pet) private var pet = false

    var body: some View {
        content.onAppear { sky.lookOnce() } // for people who had their first run before it could
    }
    private var content: some View {
        ScrollView {
            VStack(spacing: 8) {
                if !tricks.present.isEmpty {
                    HStack(spacing: 10) {
                        Canvas { g, s in Box.draw(Pen(g), CGRect(origin: .zero, size: s)) }.frame(width: 38, height: 38).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("I brought you something").font(.pip(14, .semibold))
                            Text("It came with the update.").font(.pip(12))
                        }
                        Spacer(minLength: 0)
                        Pill("Open it", hot: true) { page = .present }
                    }
                    .padding(.leading, 10).padding(.trailing, 8).padding(.vertical, 7).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
                }
                if let w = sky.now, let c = sky.city { SkyCard(city: c, weather: w) }
                if store.focus.timer != nil {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Focus timer").font(.pip(14, .semibold))
                            Text(store.focus.leftWords).font(.pip(12))
                        }
                        Spacer()
                        Pill("Stop") { store.focus.stop() }
                    }
                    .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 7).background(Look.lilac, in: RoundedRectangle(cornerRadius: 16))
                }
                if let s = store.snapshot {
                    if store.asksForHelper {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("May I listen for Claude’s questions?").font(.pip(13, .semibold))
                            Text("I’d add a small helper to Claude Code’s settings. It notes project names, what Claude is doing and your limits, never what you or Claude write. In the terminal it also adds a status line. Right-click my menu bar icon to remove it any time.")
                                .font(.pip(12)).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Pill("Yes, please", hot: true) { store.setHelper(true) }
                                Pill("Not now") { store.declineHelper() }
                            }
                            if let p = store.helperProblem { Text(p + ".").font(.pip(12)).fixedSize(horizontal: false, vertical: true) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
                    } else if !asked && !notify {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("May I tap you on the shoulder when a session needs you?").font(.pip(13, .semibold)).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Pill("Yes, please", hot: true) { asked = true; store.enableNotifications() }
                                Pill("No, thanks") { asked = true }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
                    } else if store.updates.asks {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("I may be missing new tricks. May I check for updates?").font(.pip(13, .semibold)).fixedSize(horizontal: false, vertical: true)
                            Text("I’d ask GitHub once a day, and tell it nothing about you. You always decide when to update.").font(.pip(12)).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Pill("Yes, please", hot: true) { store.updates.decide(true) }
                                Pill("No, thanks") { store.updates.decide(false) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
                    } else if !pet, !askedPet, UserDefaults.standard.object(forKey: Key.petX) == nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("May I come out on your desktop?").font(.pip(13, .semibold)).fixedSize(horizontal: false, vertical: true)
                            Text("I’ll tell you right away when a session needs you or is finished. Shake the pointer over me, and I hop out of the way.").font(.pip(12)).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Pill("Come out!", hot: true) { askedPet = true; pet = true }
                                Pill("Stay inside") { askedPet = true }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
                    }
                    else if store.asksOpinion { OpinionCard(post: post, page: $page) }
                    if let v = store.updates.ready {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Blobkin \(v) is here").font(.pip(14, .semibold))
                                Text("I can learn new tricks!").font(.pip(12))
                            }
                            Spacer()
                            Pill("What’s new?") { store.updates.check() }
                        }
                        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 7).background(Look.mint, in: RoundedRectangle(cornerRadius: 16))
                    }
                    let asking = store.visible.filter { $0.state == .needs }, others = store.visible.filter { $0.state != .needs }
                    ForEach(asking) { Row(store: store, session: $0) }
                    ForEach([Provider.claude, .codex], id: \.self) { p in
                        if let l = s.jar(p, at: store.now) { Jar(provider: p, limits: s.limits.filter { $0.provider == p }, jar: l, now: store.now) }
                        // The question about the helper already explains Claude's missing cookies.
                        else if !(p == .claude && store.asksForHelper), let h = store.hint(p) { Hint(provider: p, title: h.title, text: h.text) }
                    }
                    ForEach(others) { Row(store: store, session: $0) }
                    ForEach(store.muted, id: \.self) { p in
                        HStack(spacing: 6) {
                            Image(systemName: "bell.slash").font(.system(size: 11)).accessibilityHidden(true)
                            Text("\(p) is muted").font(.pip(12)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 0)
                            Button { store.mute(p, false) } label: { Text("Unmute").font(.pip(12, .semibold)).foregroundStyle(Look.ink).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Unmute \(p)")
                        }
                        .foregroundStyle(Look.soft).padding(.horizontal, 10)
                    }
                    if store.visible.isEmpty { Text("No sessions right now.").font(.pip(13)).foregroundStyle(Look.soft).frame(maxWidth: .infinity, minHeight: 36) }
                }
            }
            .padding(12)
        }
    }
}

/// How to get a provider's cookies to show up.
struct Hint: View {
    var provider: Provider, title: String, text: String
    @AppStorage private var hidden: Bool
    init(provider: Provider, title: String, text: String) {
        self.provider = provider; self.title = title; self.text = text
        _hidden = AppStorage(wrappedValue: false, Key.hint(provider))
    }
    var body: some View {
        if !hidden {
            HStack(alignment: .top, spacing: 8) {
                Badge(provider: provider)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.pip(13, .semibold)).frame(minHeight: 22)
                    Text(text).font(.pip(12)).foregroundStyle(Look.soft)
                    Pill("Got it") { hidden = true }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(provider.tile, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct Pill: View {
    var text: String, hot = false, action: () -> Void
    init(_ text: String, hot: Bool = false, action: @escaping () -> Void) { self.text = text; self.hot = hot; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(text).font(.pip(13, .semibold)).padding(.horizontal, 12).frame(minHeight: 28)
                .foregroundStyle(hot ? Look.onHot : Look.card).background(hot ? Look.hot : Look.ink, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct Row: View {
    @ObservedObject var store: Store
    var session: Session
    var body: some View {
        let s = session, needs = s.state == .needs && !s.limitReached
        HStack(spacing: 8) {
            Badge(provider: s.provider, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.name).font(.pip(14, .semibold)).lineLimit(1)
                Text("\(s.detail), \(s.age(at: store.now))").font(.pip(12)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { store.mute(s.project, true) } label: { Image(systemName: "bell.slash").font(.system(size: 12)).foregroundStyle(Look.soft).frame(width: 24, height: 28).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Mute \(s.project). I won’t tell you about its sessions.").accessibilityLabel("Mute \(s.project)")
            if s.state != .working {
                if store.app(for: s) != nil, !s.limitReached { Pill("Show me", hot: needs) { store.show(s) } }
                else { Pill("Got it") { store.dismiss(s) } }
            }
        }
        .padding(.leading, 10).padding(.trailing, 8).padding(.vertical, 7).frame(minHeight: 46)
        .background(needs ? Look.butter : s.state == .working || s.limitReached ? Look.tile : Look.mint, in: RoundedRectangle(cornerRadius: 16))
        .help("\(s.name), a \(s.provider.name) session in \(s.project)")
    }
}

struct Jar: View {
    var provider: Provider, limits: [Limit], jar: Limit, now: Millis
    @AppStorage(Key.exact) private var details = false

    private func percent(_ l: Limit) -> String { "\(Int(l.left(at: now).rounded()))% left" }
    private func about(_ l: Limit) -> String {
        now >= l.resetsAt ? "\(l.label): refilled at \(refill(l.resetsAt, now: now))" : "\(l.label): refills \(refill(l.resetsAt, now: now))"
    }
    /// Readings only arrive while an app is used, so an old one says how old it is.
    private var age: String? { now - jar.at > 10 * minute ? "last used \(ago(jar.at, now: now)) ago" : nil }

    var body: some View {
        let left = jar.left(at: now)
        Button { details.toggle() } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Badge(provider: provider)
                    Text(provider.name).font(.pip(14, .semibold))
                    if let age { Text(age).font(.pip(11)).foregroundStyle(Look.soft) }
                    Spacer(minLength: 4)
                    Text(left < 1 ? "Empty, more at \(refill(jar.resetsAt, now: now))" : percent(jar)).font(.pip(12, .semibold)).monospacedDigit()
                }
                Canvas { g, s in
                    let w = min(s.height, s.width / 10 - 4), step = (s.width - w) / 9
                    for i in 0..<10 { Cookie.draw(Pen(g), CGRect(x: CGFloat(i) * step, y: (s.height - w) / 2, width: w, height: w), part: left / 10 - Double(i)) }
                }
                .frame(height: 24)
                ForEach(limits.filter { $0 != jar }, id: \.label) { l in
                    HStack(spacing: 8) {
                        Text(l.label)
                        GeometryReader { g in
                            Capsule().fill(Look.line.opacity(0.45))
                            Capsule().fill(provider.color).frame(width: max(5, g.size.width * l.left(at: now) / 100))
                        }
                        .frame(height: 5)
                        Text(percent(l) + (l.left(at: now) < 20 ? " until \(refill(l.resetsAt, now: now))" : "")).monospacedDigit().lineLimit(1).fixedSize()
                    }
                    .font(.pip(12, l.left(at: now) < 20 ? .semibold : .regular)).foregroundStyle(l.left(at: now) < 20 ? Look.hot : Look.soft)
                }
                if details {
                    Text((limits.map(about) + (limits.contains(where: \.estimated) ? ["Estimated from your tokens"] : [])).joined(separator: "\n"))
                        .font(.pip(12)).foregroundStyle(Look.soft).padding(.top, 2)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9).background(provider.tile, in: RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(details ? "Hide refill times" : "Show refill times")
        .accessibilityLabel("\(provider.name): " + limits.map { "\(percent($0)), \(about($0))" }.joined(separator: ". "))
    }
}

enum Cookie {
    /// `part`: 1 or more is a whole cookie, between 0 and 1 a bitten one, 0 or less an empty spot.
    static func draw(_ context: Pen, _ r: CGRect, part: Double) {
        var g = context
        g.translateBy(x: r.minX, y: r.minY); g.scaleBy(x: r.width / 24, y: r.height / 24)
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        if part < 0.1 { g.stroke(dot(12, 12, 9.5), with: .color(Look.line), style: StrokeStyle(lineWidth: 1.6, dash: [3, 3])); return }
        if part < 1 {
            // More bites as the cookie goes. The circle runs the other way than the frame, so it is a hole.
            let bites: [(CGFloat, CGFloat, CGFloat)] = [(21, 5, 5), (22, 12, 4), (19, 20, 6), (15, 12, 6), (13, 3, 6)]
            for (x, y, r) in bites.prefix(part > 0.7 ? 2 : part > 0.4 ? 3 : 5) {
                var p = Path(CGRect(x: -2, y: -2, width: 28, height: 28))
                p.move(to: CGPoint(x: x + r, y: y))
                p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .zero, endAngle: .degrees(-360), clockwise: true)
                p.closeSubpath()
                g.clip(to: p)
            }
        }
        g.fill(dot(12, 12, 11), with: .color(Color(0xd98f4e)))
        g.fill(Path(svg: "M17 3Q24 8 22 15Q18 23 8 22.300Q18 14 17 3Z"), with: .color(Color(0xb96f33)))
        for (x, y, r) in [(8, 8, 2), (13, 13, 2.1), (7, 15, 1.6), (15.5, 7.5, 1.5)] as [(CGFloat, CGFloat, CGFloat)] { g.fill(dot(x, y, r), with: .color(Color(0x5b2f24))) }
    }
}

struct Tokens: View {
    @ObservedObject var store: Store
    @State private var picked = 6

    var body: some View {
        if let s = store.snapshot, s.week.count == 7 {
            let d = s.week[picked], top = max(1, s.week.map(\.total).max() ?? 1)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(compact(d.total)) tokens").font(.pip(20, .bold))
                    Text("Written \(picked == 6 ? "today" : "on " + name(d, .wide)): Claude \(compact(d.claude)), Codex \(compact(d.codex))").font(.pip(12)).foregroundStyle(Look.soft)
                }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        let b = s.week[i]
                        Button { picked = i } label: {
                            VStack(spacing: 2) {
                                Spacer(minLength: 0)
                                if b.codex > 0 { RoundedRectangle(cornerRadius: 4).fill(Look.codex).frame(height: max(3, b.codex / top * 92)) }
                                if b.claude > 0 { RoundedRectangle(cornerRadius: 4).fill(Look.claude).frame(height: max(3, b.claude / top * 92)) }
                                Text(i == 6 ? "Today" : name(b, .abbreviated)).font(.pip(11, picked == i ? .bold : .medium)).fixedSize().padding(.top, 2)
                            }
                            .padding(.horizontal, 3).padding(.vertical, 4).frame(maxWidth: .infinity)
                            .background(picked == i ? Look.card : .clear, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).onHover { if $0 { picked = i } }
                        .accessibilityLabel("\(name(b, .wide)): Claude \(compact(b.claude)), Codex \(compact(b.codex)) tokens")
                    }
                }
                .frame(height: 122).padding(8).background(Look.tile, in: RoundedRectangle(cornerRadius: 16))
                HStack(spacing: 14) { ForEach([Provider.claude, .codex], id: \.self) { p in HStack(spacing: 5) { Badge(provider: p, size: 16); Text(p.name).font(.pip(12)) } } }
                if !s.projects.isEmpty {
                    VStack(spacing: 5) {
                        Text("Busiest projects this week").font(.pip(13, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(s.projects.prefix(3), id: \.name) { p in HStack { Text(p.name).lineLimit(1); Spacer(); Text(compact(p.output)).monospacedDigit() }.font(.pip(12)) }
                    }
                }
            }
            .padding(12)
        }
    }
    private func name(_ d: DayTokens, _ w: Date.FormatStyle.Symbol.Weekday) -> String { Date(timeIntervalSince1970: d.start / 1000 + 3600).formatted(.dateTime.weekday(w)) }
}

struct Settings: View {
    @ObservedObject var store: Store
    @ObservedObject var sky: Sky
    @Binding var page: Page
    @AppStorage(Key.pet) private var pet = false
    @AppStorage(Key.exact) private var exact = false
    @AppStorage(Key.quiet) private var quiet = false
    @AppStorage(Key.notify) private var notify = false
    @State private var login = LoginItem.on

    private var online: LocalizedStringKey {
        // Apple tells the name of the place where the Mac is.
        let by: LocalizedStringKey = store.updates.on ? "Online only for updates, from GitHub, and for weather where you are, by Apple and [Open-Meteo](https://open-meteo.com)." : "Only weather and air where you are go online, by Apple and [Open-Meteo](https://open-meteo.com)."
        if sky.city?.here == true { return by }
        return switch (sky.city != nil, store.updates.on) {
        case (false, false): "Blobkin never goes online."
        case (true, false): "Only weather and air are online, by [Open-Meteo](https://open-meteo.com)."
        case (false, true): "Only the update check goes online, to GitHub."
        case (true, true): "Online only for updates, from GitHub, and weather, by [Open-Meteo](https://open-meteo.com)."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Switch("Notifications", store.notificationsBlocked ? "Turned off in \(macSettings), Notifications" : "A tap on the shoulder when a session needs you",
                           Binding(get: { notify }, set: { if $0 { store.enableNotifications() } else { notify = false } }))
                    Switch("Desktop pet", "Drag me around, or click for a boop", $pet)
                    LongTasks()
                    CityPicker(sky: sky)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                        SmallSwitch(title: "Refill times", help: "Shows when each limit fills up again", on: $exact)
                        SmallSwitch(title: "Quiet mode", help: "No movement and no sounds", on: $quiet)
                        SmallSwitch(title: "Open at login", help: "Blobkin is there when your Mac starts", on: loginSwitch($login))
                        if store.updates.possible {
                            SmallSwitch(title: "Updates", help: "Looks for a new version once a day", on: Binding(get: { store.updates.on }, set: { store.updates.decide($0) }))
                        }
                    }
                    .padding(.top, 2)
                    Text(online).tint(Look.hot).font(.pip(11)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 6)
            } // scrolls only when a message needs more room
            .calmScroll()
            // Always in sight, whatever the page above needs.
            HStack(spacing: 8) {
                StarLink(text: "Star on GitHub")
                Button { page = .letter } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "envelope.fill").font(.system(size: 11, weight: .bold))
                        Text("Write me").font(.pip(13, .semibold))
                    }
                    .padding(.horizontal, 11).frame(minHeight: 28).foregroundStyle(Look.ink).background(Look.lilac, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain).help("Tell me what you love, miss, or found broken").accessibilityLabel("Write me a letter")
                Pill("Quit") { NSApp.terminate(nil) }.help("Quit Blobkin").accessibilityLabel("Quit Blobkin")
            }
            .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 8)
        }
    }
}

/// A switch that explains itself. The rest is in its tooltip.
private struct SmallSwitch: View {
    var title: String, help: String
    @Binding var on: Bool
    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.pip(13, .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Toggle(title, isOn: $on).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Color(0x2b8f6c)).accessibilityHint(help)
        }
        .padding(.horizontal, 10).frame(height: 32).background(Look.tile, in: RoundedRectangle(cornerRadius: 11)).help(help)
    }
}

/// When Pip mentions that a task takes long.
private struct LongTasks: View {
    @AppStorage(Key.longTasks) private var minutes = 10
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Long tasks").font(.pip(13, .semibold))
                Text(minutes == 0 ? "I won’t mention them" : "I tell you after \(minutes) minutes").font(.pip(12)).foregroundStyle(Look.soft)
            }
            Spacer(minLength: 6)
            HStack(spacing: 3) {
                ForEach([0, 10, 20, 30], id: \.self) { m in
                    Button { minutes = m } label: {
                        Text(m == 0 ? "Off" : "\(m)").font(.pip(12, m == minutes ? .bold : .medium)).frame(width: 32, height: 24)
                            .foregroundStyle(m == minutes ? Look.card : Look.ink).background(m == minutes ? Look.ink : Look.tile, in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).accessibilityLabel(m == 0 ? "Off" : "After \(m) minutes").accessibilityAddTraits(m == minutes ? .isSelected : [])
                }
            }
        }
    }
}
