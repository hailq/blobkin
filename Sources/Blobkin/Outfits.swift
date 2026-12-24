import BlobkinCore
import SwiftUI

enum Hat: String, CaseIterable, Identifiable {
    case none, flower, beanie, party, crown, wizard
    var id: String { rawValue }
    var title: String { [.none: "No hat", .flower: "Flower", .beanie: "Beanie", .party: "Party hat", .crown: "Crown", .wizard: "Wizard"][self]! }
    /// The day together on which it arrives. Never bought with tokens.
    var day: Int { [.none: 0, .flower: 1, .beanie: 3, .party: 7, .crown: 14, .wizard: 30][self]! }

    typealias Piece = (path: String, color: UInt32)
    var pieces: [Piece] {
        switch self {
        case .none, .flower: return []
        case .beanie: return [("M48 60Q52 14 100 14Q148 14 152 60Z", 0xef6f8f), ("M118 17Q148 26 152 60H128Q130 34 118 17Z", 0xc94e70)]
        case .party: return [("M66 52L104 -8L136 50Q100 64 66 52Z", 0x7f78dd), ("M104 -8L136 50Q126 55 116 56Z", 0x5f57bd)]
        case .crown: return [("M58 52L54 12L80 32L100 4L120 32L146 12L142 52Q100 64 58 52Z", 0xffc53d)]
        case .wizard: return [("M60 50Q86 20 92 -14Q118 4 140 50Z", 0x4b5fc4)]
        }
    }

    func draw(_ g: GraphicsContext) {
        func dot(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ color: UInt32, _ ry: CGFloat? = nil) {
            let ry = ry ?? rx
            g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(Color(color)))
        }
        for p in pieces { g.fill(Path(svg: p.path), with: .color(Color(p.color))) }
        switch self {
        case .none: break
        case .flower:
            for (x, y) in [(0, -12), (11, -4), (7, 9), (-7, 9), (-11, -4)] as [(CGFloat, CGFloat)] { dot(142 + x, 50 + y, 9, 0xffffff) }
            dot(142, 50, 8, 0xffb52e)
        case .beanie:
            g.fill(Path(roundedRect: CGRect(x: 40, y: 52, width: 120, height: 19), cornerRadius: 9), with: .color(Color(0xfff3ec)))
            dot(100, 13, 12, 0xfff3ec)
        case .party: dot(92, 38, 6, 0xffd166); dot(108, 20, 5, 0xff9db5); dot(104, -8, 9, 0xffd166)
        case .crown:
            g.stroke(Path(svg: pieces[0].path), with: .color(Color(0xe39a12)), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            dot(100, 42, 6, 0xef6f8f)
        case .wizard:
            dot(100, 52, 68, 0x3a4aa6, 13)
            g.fill(Path(svg: "M100 18l4 9 9 1-7 6 2 9-8-5-8 5 2-9-7-6 9-1Z"), with: .color(Color(0xffd166)))
        }
    }
}

/// Things Pip puts on because of the weather.
enum Gear {
    private static func shades(_ w: Weather, _ mood: Mood) -> Bool { w.day && mood == .happy && w.kind == .sun && Scenery(w).gray < 0.4 }
    /// Changes when the clothes do, so the desktop pet knows when to draw again.
    static func worn(_ w: Weather?, _ mood: Mood) -> String { w.map { "\($0.chilly) \($0.wet) \(shades($0, mood)) \($0.air?.mask == true)" } ?? "" }
    static func draw(_ w: Weather, friend: Friend, mood: Mood, _ g: GraphicsContext) {
        func fill(_ d: String, _ c: UInt32) { g.fill(Path(svg: d), with: .color(Color(c))) }
        if w.chilly {
            fill("M126 160L132 190H152L144 156Z", 0xc94e70)
            fill("M36 142Q100 172 164 142L166 158Q100 188 34 158Z", 0xef6f8f)
        }
        if w.wet {
            g.stroke(Path(svg: "M182 160V26"), with: .color(Color(0x7a4a68)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            fill("M84 30Q96 -26 160 -20Q224 -14 214 44Q198 30 182 40Q160 22 138 32Q112 18 84 30Z", 0xef6f8f)
            fill("M160 -20Q218 -14 214 44Q198 30 182 40Q186 0 160 -20Z", 0xc94e70)
        }
        if shades(w, mood) {
            // Dark glasses would vanish on the robot's dark face.
            if friend == .robot { g.stroke(Path(svg: "M50 100H150"), with: .color(Color(0xffd166)), lineWidth: 5); for x: CGFloat in [55, 105] { g.stroke(Path(roundedRect: CGRect(x: x, y: 88, width: 40, height: 27), cornerRadius: 12), with: .color(Color(0xffd166)), lineWidth: 5) } }
            for x: CGFloat in [55, 105] { g.fill(Path(roundedRect: CGRect(x: x, y: 88, width: 40, height: 27), cornerRadius: 12), with: .color(Color(0x3a1c38))) }
            fill("M92 94H108V100H92Z", 0x3a1c38)
            g.stroke(Path(svg: "M63 95L73 92M113 95L123 92"), with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        if w.air?.mask == true {
            for d in ["M31 108Q46 110 62 116", "M169 108Q154 110 138 116", "M36 146Q48 146 64 138", "M164 146Q152 146 136 138"] {
                g.stroke(Path(svg: d), with: .color(Color(0xdcecf7)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            fill("M60 114Q100 104 140 114V132Q136 146 100 150Q64 146 60 132Z", 0xf4fafe)
            fill("M124 110Q134 112 140 114V132Q138 142 116 148Q128 132 124 110Z", 0xcfe3f1)
            g.stroke(Path(svg: "M72 124Q100 118 128 124M72 134Q100 130 128 134"), with: .color(Color(0xb9d3e6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }
}

/// How many days Pip has lived here, counting today.
@MainActor enum Together {
    static var days: Int {
        if let d = option("--days").flatMap(Int.init) { return d }
        let u = UserDefaults.standard
        guard let born = u.object(forKey: Key.born) as? Date else { u.set(Date(), forKey: Key.born); return 1 }
        let c = Calendar.current
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: born), to: c.startOfDay(for: Date())).day ?? 0) + 1
    }
}

struct Outfits: View {
    @ObservedObject var store: Store
    @AppStorage(Key.coat) private var coat = Coat.mint
    @AppStorage(Key.hat) private var hat = Hat.none
    @AppStorage(Key.friend) private var friend = Friend.blob

    var body: some View {
        let days = Together.days
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    NameField().frame(maxWidth: 110)
                    Spacer()
                    CoatPicker(store: store)
                }
                FriendPicker(store: store)
                Text("\(days == 1 ? "Our first day together" : "\(days) days together"). New hats come with days, never with tokens.")
                    .font(.pip(12)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(Hat.allCases) { h in
                        let locked = h.day > days
                        Button { hat = h } label: {
                            VStack(spacing: 1) {
                                Canvas { g, s in Blob(friend: friend, mood: .happy, coat: coat, hat: h).draw(g, in: CGRect(origin: .zero, size: s)) }.frame(height: 78).opacity(locked ? 0.35 : 1)
                                Text(h.title).font(.pip(12, .semibold))
                                Text(locked ? "In \(h.day - days) day\(h.day - days == 1 ? "" : "s")" : hat == h ? "Wearing it" : " ").font(.pip(11)).foregroundStyle(Look.soft)
                            }
                            .padding(.vertical, 7).frame(maxWidth: .infinity).background(Look.tile, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(hat == h ? Look.hot : .clear, lineWidth: 2.5)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(locked).accessibilityAddTraits(hat == h ? .isSelected : [])
                    }
                }
            }
            .padding(12)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Blob, cat or robot. The name, color and hat stay the same.
struct FriendPicker: View {
    @ObservedObject var store: Store
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Friend.allCases) { f in
                Button { friend = f; store.onChange() } label: {
                    VStack(spacing: 1) {
                        Canvas { g, s in Blob(friend: f, mood: .happy, coat: coat).draw(g, in: CGRect(origin: .zero, size: s)) }.frame(height: 66)
                        Text(f.title).font(.pip(12, .semibold))
                    }
                    .padding(.vertical, 6).frame(maxWidth: .infinity).background(Look.tile, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(friend == f ? Look.hot : .clear, lineWidth: 2.5)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(f.title).accessibilityAddTraits(friend == f ? .isSelected : [])
            }
        }
    }
}
