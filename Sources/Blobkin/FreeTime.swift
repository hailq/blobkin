import AppKit
import BlobkinCore
import SwiftUI

/// Remembers what Pip does while nothing works.
@MainActor
final class FreeTime: NSObject, ObservableObject {
    @Published private(set) var pastime: Pastime?
    private var leisure = Leisure()
    private var tried: (what: Pastime, until: Date)?
    var onChange: () -> Void = {}, onTry: () -> Void = {}

    /// Tests can pretend it is another time of the day.
    static var hour: Int { number("--hour").map { Int($0) } ?? Calendar.current.component(.hour, from: Date()) }

    func look(_ store: Store) {
        if let t = tried, t.until <= Date() { tried = nil }
        let mood = store.mood
        var next = leisure.pick(calm: mood == .happy, at: Date(), hour: Self.hour)
        if [.happy, .cheer].contains(mood), Leisure.rests(store.heard, at: store.now, cheering: mood == .cheer) { next = .rest }
        if let p = option("--pastime") { next = Pastime(rawValue: p) }
        if let tried { next = tried.what }
        if next != pastime { pastime = next; store.objectWillChange.send() }
    }

    // MARK: Only in previews

    var trying: Bool { tried != nil }
    func stop() { tried = nil }
    func addItems(to m: NSMenu) {
        guard Gym.preview else { return }
        let sub = NSMenu()
        for (i, p) in Pastime.allCases.enumerated() { let x = sub.addItem(withTitle: p.title, action: #selector(attempt), keyEquivalent: ""); x.target = self; x.tag = i }
        m.addItem(withTitle: "Try Free Time (Preview)", action: nil, keyEquivalent: "").submenu = sub
    }
    @objc private func attempt(_ i: NSMenuItem) {
        onTry()
        tried = (Pastime.allCases[i.tag], Date() + 60)
        onChange()
        DispatchQueue.main.asyncAfter(deadline: .now() + 60.5) { [weak self] in self?.onChange() }
    }
}

/// The things for it, and how the body moves. In the same 200 by 200 space as Pip, like the workouts.
extension Pastime {
    /// One round of the animation. It ends the way it began.
    var seconds: Double { switch self { case .read: 5; case .water: 3.2; case .yoyo: 1.5; case .dance: 1.1; case .doze: 4; case .rest: 4 } }
    var frames: Int { switch self { case .read: 50; case .water: 48; case .yoyo: 36; case .dance: 30; case .doze: 48; case .rest: 48 } }
    /// 0 to 1 in the round. A still picture shows a good moment.
    func phase(_ time: Double?) -> Double {
        time.map { ($0 / seconds).truncatingRemainder(dividingBy: 1) } ?? [.read: 0.3, .water: 0.5, .yoyo: 0.4, .dance: 0.2, .doze: 0.4, .rest: 0.3][self]!
    }
    /// On the page in the window, and for a click.
    var header: String { switch self { case .read: "Good book!"; case .water: "Grow, little one!"; case .yoyo: "Up and down!"; case .dance: "Dance break!"; case .doze: "Just resting my eyes"; case .rest: "Phew!" } }
    var words: String { switch self { case .read: "Shh, it’s exciting!"; case .water: "It grew a little!"; case .yoyo: "Look what I can do!"; case .dance: "Dance with me!"; case .doze: "I wasn’t sleeping!"; case .rest: "Phew, that was long!" } }

    private static func soft(_ x: Double) -> Double { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
    /// Up and down again between two moments, 0 to 1.
    private static func between(_ p: Double, _ a: Double, _ b: Double, _ ramp: Double) -> Double { min(soft((p - a) / ramp), 1 - soft((p - b + ramp) / ramp)) }
    /// How far down the yo-yo is. It falls fast, sleeps for a moment and climbs back.
    private static func drop(_ p: Double) -> Double { p < 0.35 ? pow(p / 0.35, 1.6) : p < 0.55 ? 1 : 1 - soft((p - 0.55) / 0.45) }
    /// How far the can is tilted.
    private static func pour(_ p: Double) -> Double { between(p, 0.12, 0.88, 0.16) }
    private static func sip(_ p: Double) -> Double { between(p, 0.08, 0.56, 0.12) }
    func drinks(_ p: Double) -> Bool { self == .rest && Self.sip(p) > 0.6 }

    /// Where the eyes look.
    func look(_ p: Double) -> CGPoint {
        switch self {
        case .read:
            // Three lines, and back to the start of the next one.
            let l = (p * 3).truncatingRemainder(dividingBy: 1)
            return CGPoint(x: l < 0.85 ? -4 + 8 * l / 0.85 : 4 - 8 * (l - 0.85) / 0.15, y: 3)
        case .water: return CGPoint(x: 5, y: 2 + 2 * Self.pour(p))
        case .yoyo: return CGPoint(x: 5, y: -2 + 7 * Self.drop(p))
        default: return .zero
        }
    }

    func place(_ a: inout Pen, _ p: Double) {
        let w = p * 2 * .pi
        a.translateBy(x: 100, y: 178)
        switch self {
        case .read: a.scaleBy(x: 1 + 0.012 * sin(w), y: 0.96 - 0.012 * sin(w))
        case .water: a.translateBy(x: -26, y: 0); a.rotate(by: .degrees(4 * Self.pour(p))); a.scaleBy(x: 0.82, y: 0.82)
        case .yoyo: a.translateBy(x: -16, y: 0); let d = Self.drop(p); a.scaleBy(x: 0.88 * (1.02 - 0.03 * d), y: 0.88 * (0.97 + 0.04 * d))
        case .dance:
            // One step to each side, down on every beat.
            let beat = abs(cos(w)); a.translateBy(x: 14 + 9 * sin(w), y: -7 * (1 - beat)); a.rotate(by: .degrees(8 * sin(w))); a.scaleBy(x: 0.8 * (1 + 0.06 * beat), y: 0.8 * (1.03 - 0.09 * beat))
        case .doze:
            // The head sinks slowly and comes up with a start.
            let n = p < 0.82 ? Self.soft(p / 0.82) : 1 - Self.soft((p - 0.82) / 0.1)
            a.rotate(by: .degrees(8 * n)); a.scaleBy(x: 1.03 + 0.03 * n, y: 0.93 - 0.06 * n)
        case .rest: let b = sin(w * 3) * (1 - Self.sip(p)); a.rotate(by: .degrees(-5 * Self.sip(p))); a.scaleBy(x: 0.96 * (1 + 0.02 * b), y: 0.96 * (1 - 0.025 * b))
        }
        a.translateBy(x: -100, y: -178)
    }

    private static func line(_ c: Pen, _ d: String, _ color: UInt32, _ w: CGFloat) { c.stroke(Path(svg: d), with: .color(Color(color)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
    private static func fill(_ c: Pen, _ d: String, _ color: UInt32) { c.fill(Path(svg: d), with: .color(Color(color))) }
    private static func box(_ c: Pen, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: UInt32) { c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(Color(color))) }
    private static func dot(_ c: Pen, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UInt32) { c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(color))) }

    typealias Arm = (Pen, CGFloat, CGFloat, CGFloat, CGFloat) -> Void

    /// Behind Pip. `g` stands still, `a` moves with the body.
    func behind(_ g: Pen, _ a: Pen, _ p: Double, coat: Coat, arm: Arm) {
        let w = p * 2 * .pi
        switch self {
        case .read, .doze: if self == .doze { arm(a, 38, 134, 22, 158); arm(a, 162, 134, 178, 158) }
        case .water: arm(a, 38, 130, 18, 152)
            // The plant nods when the water comes.
            var s = g; s.translateBy(x: 186, y: 156); s.rotate(by: .degrees(3 * sin(w * 2) * Self.pour(p))); s.translateBy(x: -186, y: -156)
            Self.line(s, "M186 158Q184 142 187 128", 0x46ad89, 5)
            Self.fill(s, "M186 148Q168 146 166 132Q182 132 186 148Z", 0x6fd3ae); Self.fill(s, "M186 143Q202 142 205 128Q189 128 186 143Z", 0x46ad89)
            for i in 0..<5 { let r = Double(i) * 72 * .pi / 180; Self.dot(s, 187 + 8 * cos(r), 120 + 8 * sin(r), 6.5, 0xff9db5) }
            Self.dot(s, 187, 120, 5.5, 0xffd166)
            Self.fill(g, "M168 156H205L200 185H173Z", 0xe08a5a); Self.box(g, 164, 151, 45, 10, 4, 0xc96f45)
        case .yoyo: arm(a, 38, 130, 18, 152)
        case .dance:
            // The box jumps a little with the beat.
            var b = g; b.translateBy(x: 30, y: 184); let k = 1 + 0.05 * abs(cos(w)); b.scaleBy(x: 2 - k, y: k); b.translateBy(x: -30, y: -184)
            Self.line(b, "M8 146V136Q8 131 13 131H47Q52 131 52 136V146", 0x5f57bd, 5)
            Self.box(b, -6, 144, 72, 40, 8, 0x7f78dd); Self.box(b, 20, 149, 20, 8, 3, 0xc9fff0)
            for x: CGFloat in [10, 50] { Self.dot(b, x, 168, 11, 0x3a1c38); Self.dot(b, x, 168, 5 + 1.5 * abs(cos(w)), 0xffd166) }
            // The arms go up in turns.
            let s = sin(w)
            arm(a, 40, 120, 14 - 3 * s, 98 + 34 * s); arm(a, 160, 120, 186 - 3 * s, 98 - 34 * s)
        case .rest: arm(a, 38, 130, 20, 154)
        }
    }

    /// In front of Pip.
    func before(_ g: Pen, _ a: Pen, _ p: Double, coat: Coat, arm: Arm) {
        let w = p * 2 * .pi
        switch self {
        case .read:
            Self.fill(a, "M50 135Q76 125 100 137Q124 125 150 135V150H50Z", 0xfff8ee)
            // One page turns at the end of the round.
            let t = (p - 0.86) / 0.14
            if t > 0 { let x = 48 * cos(t * .pi), y = 137 - 20 * sin(t * .pi); Self.fill(a, "M100 137Q\(100 + x * 0.5) \(y - 6) \(100 + x) \(y)V\(y + 28)Q\(100 + x * 0.5) \(y + 24) 100 166Z", 0xf3e3d2) }
            Self.fill(a, "M44 139Q74 129 100 143V184Q74 171 44 180Z", 0xef6f8f); Self.fill(a, "M156 139Q126 129 100 143V184Q126 171 156 180Z", 0xc94e70)
            Self.line(a, "M100 144V182", 0x9d3a57, 3)
            Self.fill(a, "M72 164C60 156 61 146 67 146C70 146 72 149 72 151C72 149 74 146 77 146C83 146 84 156 72 164Z", 0xffd166)
            for (x, c) in [(47.0, coat.body), (153, coat.shade)] { a.fill(Path(ellipseIn: CGRect(x: x - 12, y: 152, width: 24, height: 20)), with: .color(c)) }
        case .water:
            // The can turns around the hand.
            let t = Self.pour(p)
            var c = g; c.translateBy(x: 150, y: 92 - 4 * t); c.rotate(by: .degrees(-8 + 34 * t))
            Self.line(c, "M14 6L36 -8", 0x5b9fd6, 7); Self.line(c, "M32 -14L41 -3", 0x5b9fd6, 6)
            Self.line(c, "M-14 -10Q-6 -26 10 -12", 0x5b9fd6, 5)
            Self.box(c, -18, -12, 34, 28, 6, 0x8cc8f5); Self.box(c, -18, -12, 34, 7, 3.5, 0x5b9fd6)
            if t > 0.85 {
                for i in 0..<5 {
                    let k = (p * 6 + Double(i) * 0.2).truncatingRemainder(dividingBy: 1), x = 187 + Double(i % 3) * 5 - 4
                    var d = g; d.opacity = 1 - k * 0.5; Self.line(d, "M\(x) \(102 + 40 * k)v5", 0x3d9fd6, 3.5)
                }
            }
            // The body is smaller and turned here, so this reaches for the handle.
            arm(a, 160, 122, 186, 86)
        case .yoyo:
            let d = Self.drop(p), y = 118 + 54 * d, x = 184.0
            arm(a, 162, 126, 210, 106 - 4 * d)
            Self.line(g, "M\(x) 116V\(y)", 0xfff8ee, 2.5)
            var c = g; c.translateBy(x: x, y: y); c.rotate(by: .degrees(p * 360 * 3))
            Self.dot(c, 0, 0, 13, 0xef6f8f); Self.dot(c, 0, 0, 8, 0xffd166); Self.line(c, "M0 -5V5", 0xc94e70, 3)
        case .dance:
            for i in 0..<3 {
                let k = (p + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                var n = g; n.opacity = sin(k * .pi); n.translateBy(x: 22 + Double(i) * 12 - 16 * k + 5 * sin(k * 9), y: 124 - 70 * k); n.rotate(by: .degrees(12 * sin(k * 7)))
                Self.line(n, "M4 0V-18L14 -15", 0x5f57bd, 3.5); n.fill(Path(ellipseIn: CGRect(x: -5, y: -5, width: 11, height: 9)), with: .color(Color(0x5f57bd)))
            }
        case .doze:
            // The bubble grows with every breath and pops when the head comes up.
            let k = p < 0.82 ? 0.25 + 0.75 * abs(sin(p / 0.82 * 1.5 * .pi)) : 0
            if k > 0 {
                let r = 11 * k; var b = a; b.opacity = 0.85
                b.fill(Path(ellipseIn: CGRect(x: 106, y: 123 - r, width: 2 * r, height: 2 * r)), with: .color(Color(0xc3e6fa))); Self.dot(b, 106 + r * 0.7, 123 - r * 0.4, r * 0.25, 0xffffff)
            } else { for (x, y) in [(112.0, 106.0), (126, 110), (124, 124)] { Self.line(a, "M\(x) \(y)l\((x - 118) * 0.4) \((y - 116) * 0.4)", 0xc3e6fa, 3) } }
        case .rest:
            // The towel around the neck, and the bottle on its way to the mouth and back.
            Self.fill(a, "M44 136Q100 162 156 136L160 150Q100 178 40 150Z", 0xfff8ee)
            Self.fill(a, "M44 142L64 150L60 184L38 178Z", 0xfff8ee); Self.fill(a, "M136 150L156 142L162 178L140 184Z", 0xecdcd0)
            Self.line(a, "M41 170L60 176M141 176L160 170", 0xef6f8f, 4)
            let s = Self.sip(p), x = 180 - 62 * s, y = 138 - 24 * s
            arm(a, 162, 130, x + 6, y + 8)
            var b = a; b.translateBy(x: x, y: y); b.rotate(by: .degrees(-8 - 92 * s))
            Self.box(b, -9, -14, 18, 34, 6, 0x8cc8f5); Self.box(b, -9, 0, 18, 7, 0, 0xffffff); Self.box(b, -5, -22, 10, 9, 2.5, 0x5f57bd)
            if s < 0.4 { for i in 0..<2 { let k = (p * 2 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1); var d = a; d.opacity = 1 - k; d.translateBy(x: i == 0 ? 44 : 150, y: 84 + 26 * k); Self.fill(d, "M0 -8Q8 4 0 6Q-8 4 0 -8Z", 0x6fb6f2) } }
        }
    }

    /// For a head without a hat.
    static func nightcap(_ a: Pen) {
        fill(a, "M46 66Q60 14 120 20Q166 26 176 76Q160 60 146 62Q150 52 142 48Q152 60 152 70Q100 46 46 66Z", 0x7f78dd)
        line(a, "M48 68Q100 44 152 70", 0xfff8ee, 13); dot(a, 177, 82, 10, 0xfff8ee)
    }
}
