import BlobkinCore
import SwiftUI

/// Collects the stickers and remembers them.
@MainActor
final class Album: ObservableObject {
    @Published private(set) var stickers = Collection()
    private var questions = Questions(), met: Set<String> = []
    private let keep: Bool
    /// Tests with made-up data stay without stickers, unless they ask for some: --stickers boop,hat or --stickers all.
    private let still: Bool
    var onChange: () -> Void = {}

    init(keep: Bool, some: [Sticker]? = nil) {
        self.keep = keep
        still = !keep && option("--stickers") == nil
        let u = UserDefaults.standard
        if keep {
            if let d = u.data(forKey: Key.album), let c = try? JSONDecoder().decode(Collection.self, from: d) { stickers = c }
            met = Set(u.stringArray(forKey: Key.friendsMet) ?? [])
        } else if let some = some ?? option("--stickers").map({ s in s == "all" ? Sticker.allCases : s.split(separator: ",").compactMap { Sticker(rawValue: String($0)) } }) {
            for (i, s) in some.enumerated() { stickers.add([s], at: Date() - Double(some.count - i) * 86400) }
        }
    }

    /// Something just happened.
    func add(_ s: Sticker...) { add(Set(s)) }
    private func add(_ s: Set<Sticker>) {
        guard !still else { return }
        var c = stickers
        if c.add(s, at: Date()) { set(c); onChange() }
    }
    /// Looks around for the rest: work, days, weather, clothes.
    func look(_ store: Store) {
        guard !still, var snapshot = store.snapshot else { return }
        snapshot.sessions = store.heard
        let u = UserDefaults.standard, friend = Friend.chosen.rawValue
        if met.insert(friend).inserted, keep { u.set(met.sorted(), forKey: Key.friendsMet) }
        var s = Sticker.Scene(snapshot: snapshot, days: Together.days, met: u.object(forKey: Key.born) as? Date ?? Date())
        s.wet = store.sky.now?.wet == true
        s.hat = (Hat(rawValue: u.string(forKey: Key.hat) ?? "") ?? .none) != .none
        s.friends = met.count
        s.focused = store.focus.finished?.minutes
        s.muscle = store.gym.muscle
        s.training = store.gym.trying ? nil : store.workout // trying one out does not count
        switch Together.special { case nil, .birthday, .hundredDays: break; default: s.holiday = true }
        var all = Sticker.seen(in: s)
        if questions.answered(snapshot.sessions) { all.insert(.answer) }
        add(all)
    }
    var news: (title: String, text: String)? { still ? nil : stickers.news }
    func told() { var c = stickers; c.tell(); set(c) }
    func opened() { var c = stickers; c.look(); set(c); onChange() }

    private func set(_ c: Collection) {
        guard c != stickers else { return }
        stickers = c
        if keep, let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: Key.album) }
    }
}

struct AlbumPage: View {
    @ObservedObject var store: Store
    @ObservedObject var album: Album
    var still = false
    @AppStorage(Key.quiet) private var quiet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Sticker?
    /// Came since the last visit. They are pressed on while you watch.
    @State private var fresh: Set<Sticker> = []
    @State private var pressed = true

    var body: some View {
        let all = album.stickers, now = picked ?? all.latest ?? .boop, date = all.date(now)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                StickerPicture(sticker: now, got: date != nil).frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.title).font(.pip(17, .bold))
                    Text(date == nil ? now.hint : now.memory).font(.pip(13)).fixedSize(horizontal: false, vertical: true)
                    Text(date.map { $0.formatted(date: .long, time: .omitted) } ?? "Still missing").font(.pip(12)).foregroundStyle(Look.soft)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 104).background(Look.lilac, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Sticker.Group.allCases, id: \.self) { g in
                        Text(g.rawValue).font(.pip(13, .semibold)).accessibilityAddTraits(.isHeader).padding(.top, g == .play ? 0 : 6)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                            ForEach(Sticker.all(g)) { place($0, all.date($0) != nil, now == $0) }
                        }
                    }
                    Text("\(all.count) of \(Sticker.allCases.count) so far. They come from our time together, never from tokens.")
                        .font(.pip(12)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 12)
            }
        }
        .onAppear(perform: visit)
        .onChange(of: all.new) { _ in visit() } // came while the album is open
    }

    private func place(_ s: Sticker, _ got: Bool, _ on: Bool) -> some View {
        let lands = fresh.contains(s) && !pressed
        return Button { picked = s } label: {
            VStack(spacing: 0) {
                StickerPicture(sticker: s, got: got).frame(height: 64)
                    .scaleEffect(lands ? 1.7 : 1).rotationEffect(.degrees(lands ? 25 : 0)).opacity(lands ? 0 : 1)
                Text(s.title).font(.pip(11, .medium)).foregroundStyle(got ? Look.ink : Look.soft).lineLimit(1).fixedSize()
            }
            .padding(.vertical, 5).frame(maxWidth: .infinity)
            .background(on ? Look.tile : .clear, in: RoundedRectangle(cornerRadius: 14)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).zIndex(lands ? 1 : 0)
        .accessibilityLabel(got ? s.title : "\(s.title), still missing").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func visit() {
        let new = album.stickers.new
        guard !new.isEmpty, !still else { return }
        fresh = Set(new); picked = nil
        album.opened()
        guard !quiet, !reduceMotion else { return }
        pressed = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.25)) { pressed = true }
    }
}

/// One sticker with its white border, or its empty place.
struct StickerPicture: View {
    var sticker: Sticker, got: Bool
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint

    var body: some View {
        Canvas { g, s in
            var g = g
            let k = min(s.width, s.height) / 108
            g.translateBy(x: s.width / 2, y: s.height / 2); g.scaleBy(x: k, y: k)
            let n = Sticker.allCases.firstIndex(of: sticker)!
            g.rotate(by: .degrees([-5, 4, -3, 6][(n + n / 4) % 4]))
            g.translateBy(x: -50, y: -50)
            let art = StickerArt(sticker: sticker, friend: friend, coat: coat)
            if got { art.draw(g) } else { art.empty(g) }
        }
        .accessibilityHidden(true)
    }
}

/// Draws a sticker in a square of 100 by 100. Pip looks on it the way it looks today.
struct StickerArt {
    var sticker: Sticker, friend: Friend, coat: Coat

    private var back: UInt32 {
        switch sticker {
        case .boop: 0xffc9d6
        case .cookie: 0xbfe6f7
        case .full: 0xffe39a
        case .dizzy: 0xcfc2ff
        case .shoo: 0xffd3b0
        case .peek: 0x9fd8f0
        case .friends: 0xffe9a8
        case .hat: 0xffb9c9
        case .done: 0xffc53d
        case .answer: 0xa9e6cb
        case .both: 0xfff0d6
        case .trio: 0xa9d8f7
        case .long: 0xf7b08a
        case .door: 0xc8edd9
        case .focus: 0xe2d8ff
        case .deep: 0x3d8fc9
        case .sweat: 0xbfe6f7
        case .run: 0xffe39a
        case .lift: 0xe2d8ff
        case .bike: 0xb9ecd6
        case .three: 0xff9db5
        case .toned: 0xffd3b0
        case .strong: 0x9a8bf0
        case .mighty: 0xffc53d
        case .hello: 0xffd98a
        case .week: 0xff9db5
        case .month: 0x9a8bf0
        case .hundred: 0x3fae8a
        case .rain: 0x8fa9c9
        case .holiday: 0xd6f0b8
        case .dayOff: 0x7ccdf2
        case .year: 0xf7c4e4
        }
    }
    /// Circle, flower, soft square or star, `r` from the middle.
    private func outline(_ r: CGFloat) -> Path {
        let n = Sticker.allCases.firstIndex(of: sticker)!
        switch [0, 1, 2, 0, 3, 0, 1, 2][n % 8] {
        case 0: return Path(ellipseIn: CGRect(x: 50 - r, y: 50 - r, width: 2 * r, height: 2 * r))
        case 2: return Path(roundedRect: CGRect(x: 53 - r, y: 53 - r, width: 2 * r - 6, height: 2 * r - 6), cornerRadius: r * 0.42, style: .continuous)
        case let kind:
            // A wavy edge: many soft waves for the flower, five big ones for the star.
            var p = Path()
            let waves = kind == 1 ? 10.0 : 5.0, deep: CGFloat = kind == 1 ? 0.045 : 0.075
            for i in 0..<180 {
                let w = Double(i) / 180 * 2 * .pi, d = r * (1 - deep + deep * cos(waves * w))
                let at = CGPoint(x: 50 + d * sin(w), y: 50 - d * cos(w))
                if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
            }
            p.closeSubpath()
            return p
        }
    }

    func empty(_ g: GraphicsContext) {
        g.fill(outline(47), with: .color(Look.line.opacity(0.18)))
        g.stroke(outline(47), with: .color(Look.line), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [5, 5.5]))
        g.draw(Text("?").font(.pip(38, .bold)).foregroundColor(Look.line), at: CGPoint(x: 50, y: 50))
    }

    func draw(_ context: GraphicsContext) {
        var shadow = context
        shadow.translateBy(x: 0, y: 2.5)
        shadow.fill(outline(50), with: .color(Color(0x43203f).opacity(0.22)))
        context.fill(outline(50), with: .color(.white))
        context.fill(outline(45), with: .color(Color(back)))
        var g = context
        g.clip(to: outline(45))
        paint(g)
    }

    private func paint(_ g: GraphicsContext) {
        let ink: UInt32 = 0x43203f
        func fill(_ d: String, _ c: UInt32, _ o: Double = 1) { g.fill(Path(svg: d), with: .color(Color(c).opacity(o))) }
        func line(_ d: String, _ c: UInt32, _ w: CGFloat, _ o: Double = 1) { g.stroke(Path(svg: d), with: .color(Color(c).opacity(o)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UInt32, _ o: Double = 1) { g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(c).opacity(o))) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ c: UInt32) { g.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(Color(c))) }
        /// Pip, `size` wide, with its middle at x, y.
        func pip(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ mood: Mood = .happy, _ change: (inout Blob) -> Void = { _ in }) {
            var b = Blob(friend: friend, mood: mood, coat: coat, aloft: true)
            change(&b)
            b.draw(g, in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
        }
        func number(_ n: String, _ y: CGFloat, _ size: CGFloat, _ c: UInt32) { g.draw(Text(n).font(.pip(size, .black)).foregroundColor(Color(c)), at: CGPoint(x: 50, y: y)) }
        func heart(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ c: UInt32) {
            var h = g; h.translateBy(x: x, y: y); h.scaleBy(x: k, y: k)
            h.fill(Path(svg: "M0 16Q-20 2 -18 -8Q-15 -19 -6 -16Q-1 -14 0 -8Q1 -14 6 -16Q15 -19 18 -8Q20 2 0 16Z"), with: .color(Color(c)))
        }
        func star(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ c: UInt32) {
            var s = g; s.translateBy(x: x, y: y); s.scaleBy(x: k, y: k)
            s.fill(Path(svg: "M0 -11L3.2 -3.6L11 -3L5 2.2L7 10L0 5.8L-7 10L-5 2.2L-11 -3L-3.2 -3.6Z"), with: .color(Color(c)))
        }
        func pointer(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat) {
            var p = g; p.translateBy(x: x, y: y); p.scaleBy(x: k, y: k)
            let arrow = Path(svg: "M0 0L0 27L6.500 21L11 31L16.500 28.500L12 19L21 18.500Z")
            p.stroke(arrow, with: .color(.white), style: StrokeStyle(lineWidth: 5, lineJoin: .round)); p.fill(arrow, with: .color(Color(ink)))
        }
        func confetti() { for (x, y, c) in [(18, 34, 0xef6f8f), (30, 17, 0xffffff), (71, 16, 0x7f78dd), (84, 33, 0xef6f8f), (13, 55, 0x7f78dd), (87, 57, 0xffffff)] as [(CGFloat, CGFloat, UInt32)] { box(x - 3, y - 2, 6, 4.5, 1.5, c) } }

        switch sticker {
        case .boop:
            pip(46, 52, 78)
            line("M72 25l5-7M80 32l8-4M64 21l1-8", 0xffffff, 3.5)
            pointer(61, 56, 1)
        case .cookie:
            Cookie.draw(Pen(g), CGRect(x: 19, y: 19, width: 62, height: 62), part: 0.85)
            dot(82, 60, 2.6, 0xd98f4e); dot(78, 71, 2, 0xd98f4e)
        case .full:
            for (x, y) in [(28, 76), (72, 76), (50, 81)] as [(CGFloat, CGFloat)] { Cookie.draw(Pen(g), CGRect(x: x - 13, y: y - 13, width: 26, height: 26), part: 1) }
            pip(50, 42, 72, .cheer)
        case .dizzy: pip(50, 53, 88) { $0.dizzy = true }
        case .shoo:
            pip(60, 55, 70, .wave)
            line("M14 32H31M10 44H27M14 68H29", 0xffffff, 4)
            pointer(17, 47, 0.9)
        case .peek:
            pip(66, 50, 92) { $0.lean = -60 }
            box(77, 0, 30, 100, 0, 0x4b5f8f); box(77, 0, 5, 100, 0, 0x7f93c4)
        case .friends:
            for (f, x, y) in [(Friend.cat, 30, 42), (.robot, 70, 42), (.blob, 50, 65)] as [(Friend, CGFloat, CGFloat)] { pip(x, y, 50) { $0.friend = f; $0.coat = f == .cat ? .butter : f == .robot ? .sky : .pink } }
        case .hat:
            var h = Pen(g); h.translateBy(x: -31, y: 33); h.scaleBy(x: 0.8, y: 0.8)
            Hat.party.draw(h)
            for (x, y, c) in [(22, 29, 0xffffff), (79, 27, 0xffd166), (19, 60, 0xffd166), (83, 58, 0xffffff)] as [(CGFloat, CGFloat, UInt32)] { star(x, y, 0.5, c) }
        case .done: confetti(); pip(50, 55, 80, .cheer)
        case .answer:
            fill("M27 22H67Q78 22 78 33V52Q78 63 67 63H43L29 76V63H27Q16 63 16 52V33Q16 22 27 22Z", 0xffffff)
            line("M33 45l10 10l18-20", 0x3fae8a, 7)
            heart(77, 69, 0.75, 0xef6f8f)
        case .both:
            var a = g; a.translateBy(x: 36, y: 43); a.rotate(by: .degrees(-8))
            a.fill(Path(roundedRect: CGRect(x: -20, y: -20, width: 40, height: 40), cornerRadius: 12), with: .color(Color(0xef6f8f)))
            a.fill(Path(svg: "M0 -14Q2 -2 14 0Q2 2 0 14Q-2 2 -14 0Q-2 -2 0 -14Z"), with: .color(.white))
            var b = g; b.translateBy(x: 64, y: 59); b.rotate(by: .degrees(8))
            b.fill(Path(roundedRect: CGRect(x: -23, y: -23, width: 46, height: 46), cornerRadius: 14), with: .color(Color(0xfff0d6)))
            b.fill(Path(roundedRect: CGRect(x: -20, y: -20, width: 40, height: 40), cornerRadius: 12), with: .color(Color(0x7f78dd)))
            b.stroke(Path(svg: "M-6 -7l-7 7l7 7M6 -7l7 7l-7 7M2.500 -10l-5 20"), with: .color(.white), style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
        case .trio:
            pip(50, 64, 66, .cheer)
            line("M20 42Q50 -2 80 42", 0xffffff, 2.5, 0.7)
            for (x, y, c) in [(22, 36, 0xef6f8f), (50, 18, 0xffd166), (78, 36, 0x7f78dd)] as [(CGFloat, CGFloat, UInt32)] { dot(x, y, 8, c); dot(x - 2.5, y - 2.5, 2.2, 0xffffff, 0.8) }
        case .long:
            fill("M0 100V80Q18 62 30 66L50 32Q55 26 60 33L82 66Q94 66 100 78V100Z", 0x8f5a86)
            fill("M60 33Q55 27 52 30Q66 60 58 100H100V78Q94 66 82 66Z", 0x6f4169)
            fill("M50 32Q55 26 60 33L69 47Q63 53 58 47Q52 54 42 46Z", 0xffffff)
            line("M55 31V15", ink, 3); fill("M56 14H72L67 19.500L72 25H56Z", 0xef6f8f)
        case .door:
            fill("M50 86Q22 56 22 41Q22 14 50 14Q78 14 78 41Q78 56 50 86Z", 0xef6f8f)
            fill("M62 17Q78 24 78 41Q78 56 50 86Q72 50 62 17Z", 0xc94e70)
            dot(50, 41, 18, 0xffffff); heart(50, 43, 0.6, 0xef6f8f)
        case .focus: pip(50, 53, 86, .focus)
        case .deep:
            fill("M0 0H100V20Q92 27 83 20T66 20T50 20T33 20T17 20T0 20Z", 0xbfe6f7)
            pip(48, 58, 68, .focus)
            for (x, y, r) in [(79, 62, 4), (84, 49, 5.5), (77, 37, 3.5), (18, 44, 4), (22, 33, 2.6)] as [(CGFloat, CGFloat, CGFloat)] { g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.85)), lineWidth: 2) }
            line("M14 100Q8 88 15 80T14 66M86 100Q92 90 85 82", 0x2f6f5c, 5)
        case .sweat:
            var d = g; d.translateBy(x: 50, y: 55); d.rotate(by: .degrees(-24))
            func bar(_ x: CGFloat, _ h: CGFloat, _ w: CGFloat, _ c: UInt32) { d.fill(Path(roundedRect: CGRect(x: x - w / 2, y: -h / 2, width: w, height: h), cornerRadius: 4), with: .color(Color(c))) }
            bar(0, 9, 62, 0xffffff); for s: CGFloat in [-1, 1] { bar(s * 21, 42, 11, 0xef6f8f); bar(s * 32, 28, 9, 0xc94e70) }
            for (x, y, k) in [(24, 27, 1.0), (40, 19, 0.7), (74, 80, 0.8)] as [(CGFloat, CGFloat, CGFloat)] { var w = g; w.translateBy(x: x, y: y); w.scaleBy(x: k, y: k); w.fill(Path(svg: "M0 -11Q10 4 0 8Q-10 4 0 -11Z"), with: .color(Color(0x3d9fd6))) }
        case .run: pip(50, 48, 86, .focus) { $0.workout = .run }
        case .lift: pip(50, 53, 84, .focus) { $0.workout = .lift }
        case .bike: pip(50, 48, 86, .focus) { $0.workout = .bike }
        case .three:
            line("M36 42Q32 18 50 18Q68 18 64 42", ink, 9)
            dot(50, 58, 27, ink); dot(41, 47, 6, 0x7a4a68); number("3", 59, 34, 0xffd166)
        case .toned: pip(50, 52, 84) { $0.build = .toned; $0.flex = true }
        case .strong: star(24, 26, 0.5, 0xffffff); star(76, 22, 0.6, 0xffffff); pip(50, 55, 84) { $0.build = .strong; $0.flex = true }
        case .mighty:
            for i in 0..<12 { var r = g; r.translateBy(x: 50, y: 50); r.rotate(by: .degrees(Double(i) * 30)); r.fill(Path(svg: "M0 0L-7 -70H7Z"), with: .color(Color(0xffe39a))) }
            pip(50, 55, 86) { $0.build = .mighty; $0.flex = true; $0.hat = .crown }
        case .hello: pip(48, 54, 84, .wave)
        case .week:
            box(23, 25, 54, 52, 9, 0xffffff); box(23, 25, 54, 17, 9, 0xc62f63); box(23, 35, 54, 8, 0, 0xc62f63)
            line("M36 20V30M64 20V30", ink, 4.5); number("7", 59.5, 32, ink)
        case .month:
            dot(50, 49, 31, 0xfff1c9); dot(36, 37, 4, 0xead9a4); dot(66, 64, 5, 0xead9a4); dot(62, 32, 2.8, 0xead9a4)
            number("30", 50, 32, 0x51408a); star(17, 31, 0.5, 0xffffff); star(83, 70, 0.6, 0xffffff); star(80, 22, 0.35, 0xffffff)
        case .hundred:
            fill("M31 56L23 90L36 83L45 92L50 62Z", 0xef6f8f); fill("M69 56L77 90L64 83L55 92L50 62Z", 0xc94e70)
            dot(50, 43, 29, 0xffc53d); dot(50, 43, 23, 0xffe39a); number("100", 43, 21, 0x8a4b12)
        case .rain:
            line("M16 22l-4 9M33 12l-4 9M84 50l-4 9M12 56l-4 9M91 27l-4 9", 0xffffff, 3, 0.8)
            pip(50, 56, 84) { $0.weather = Weather(kind: .rain, celsius: 18, day: true, at: Date()) }
        case .holiday:
            box(24, 45, 52, 36, 6, 0xef6f8f); box(19, 35, 62, 15, 5, 0xc94e70); box(44, 35, 12, 46, 0, 0xffd166)
            line("M50 34Q32 32 34 22Q38 12 50 34Q62 12 66 22Q68 32 50 34Z", 0xffb52e, 5)
            star(22, 26, 0.5, 0xffffff); star(78, 25, 0.5, 0xffffff)
        case .dayOff:
            dot(30, 31, 10, 0xffd166); dot(30, 31, 14, 0xffd166, 0.35)
            fill("M0 48Q6 44 12 48Q18 52 25 48Q31 44 37 48Q43 52 50 48Q56 44 62 48Q68 52 75 48Q81 44 87 48Q93 52 100 48V100H0Z", 0x3d9fd6); fill("M0 76Q40 62 100 72V100H0Z", 0xffe0a3)
            pip(50, 56, 70, .nap)
        case .year:
            box(22, 52, 56, 30, 7, 0xd98f4e); box(22, 63, 56, 5, 0, 0xfff3ec)
            fill("M22 58Q22 46 32 46H68Q78 46 78 58Q73 66 68 58Q62 68 56 58Q50 66 44 58Q38 68 32 58Q27 66 22 58Z", 0xfff3ec)
            box(47, 28, 6, 19, 2, 0x7f78dd); fill("M50 10Q59 20 50 26Q41 20 50 10Z", 0xffb52e); fill("M50 16Q54 21 50 25Q46 21 50 16Z", 0xfff3c4)
            line("M14 84H86", 0xffffff, 5)
        }
    }
}
