import BlobkinCore
import SwiftUI

/// The machines, and how the body moves on them. Everything is in the same 200 by 200 space as Pip.
extension Workout {
    /// One round of the animation. It ends the way it began.
    var seconds: Double { switch self { case .run: 0.7; case .lift: 2.6; case .bike: 1.2 } }
    /// Thirty pictures a second. Lifting is slower and gets by with twenty.
    var frames: Int { switch self { case .run: 21; case .lift: 52; case .bike: 36 } }
    /// 0 to 1 in the round. A still picture shows a good moment.
    func phase(_ time: Double?) -> Double { time.map { ($0 / seconds).truncatingRemainder(dividingBy: 1) } ?? (self == .lift ? 0.5 : 0.12) }
    private static func soft(_ x: Double) -> Double { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
    /// How far up the weights are: a dip to gather strength, a quick push, a shaky moment at the top, slowly down again.
    static func up(_ p: Double) -> Double {
        switch p {
        case ..<0.12: -0.09 * soft(p / 0.12)
        case ..<0.34: -0.09 + 1.13 * soft((p - 0.12) / 0.22)
        case ..<0.42: 1.04 - 0.04 * soft((p - 0.34) / 0.08)
        case ..<0.62: 1
        case ..<0.94: 1 - soft((p - 0.62) / 0.32)
        default: 0
        }
    }
    /// The hardest part of a lift, with the eyes shut.
    static func strains(_ p: Double) -> Bool { (0.1..<0.36).contains(p) }
    /// The trembling at the top.
    private static func shake(_ p: Double) -> Double { (0.40..<0.64).contains(p) ? 1.3 * sin(p * 60 * .pi) * sin((p - 0.40) / 0.24 * .pi) : 0 }
    /// Where a running foot is: flat and backwards with the belt, then up behind and forward through the air.
    private static func foot(_ p: Double) -> (x: Double, y: Double, tip: Double) {
        let p = p.truncatingRemainder(dividingBy: 1)
        if p < 0.5 { return (25 - 100 * p, 0, 0) }
        let u = (p - 0.5) * 2
        return (-25 + 50 * soft(u), -21 * sin(pow(u, 0.75) * .pi), 48 * (1 - soft(u * 1.25)) * min(1, u * 6) - 14 * max(0, u - 0.7) / 0.3)
    }

    /// Puts the body in its place on the machine.
    func place(_ a: inout Pen, _ p: Double) {
        switch self {
        case .run:
            // Lowest when a foot carries the weight, highest between two steps, soft like jelly.
            let hop = cos(p * 4 * .pi)
            a.translateBy(x: 90, y: 150 - 6 * hop); a.rotate(by: .degrees(8 + 2.5 * sin(p * 2 * .pi))); a.scaleBy(x: 0.72 * (1 - 0.035 * hop), y: 0.72 * (1 + 0.045 * hop))
        case .lift: let u = Self.up(p); a.translateBy(x: 100 + Self.shake(p), y: 180); a.scaleBy(x: 0.8 * (1.06 - 0.07 * u), y: 0.8 * (0.90 + 0.12 * u))
        case .bike:
            // Rocks from pedal to pedal.
            let w = p * 2 * .pi
            a.translateBy(x: 94 + 2.5 * sin(w), y: 119 - 2 * cos(w * 2)); a.rotate(by: .degrees(7 + 5 * sin(w))); a.scaleBy(x: 0.66, y: 0.66 * (1 + 0.02 * cos(w * 2)))
        }
        a.translateBy(x: -100, y: -178)
    }

    /// Behind Pip. `g` stands still, `a` moves with the body.
    func behind(_ g: Pen, _ a: Pen, _ p: Double, coat: Coat, build: Build, arm: (Pen, CGFloat, CGFloat, CGFloat, CGFloat) -> Void) {
        let turn = p * 2 * .pi, ink = Color(0x3a1c38)
        func line(_ c: Pen, _ d: String, _ color: Color, _ w: CGFloat) { c.stroke(Path(svg: d), with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ color: Color) { g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry)), with: .color(color)) }
        switch self {
        case .run:
            line(g, "M178 172L186 98", Color(0x5f57bd), 9)
            var top = g; top.translateBy(x: 184, y: 92); top.rotate(by: .degrees(-18))
            top.fill(Path(roundedRect: CGRect(x: -17, y: -9, width: 34, height: 18), cornerRadius: 6), with: .color(Color(0x7f78dd)))
            top.fill(Path(roundedRect: CGRect(x: -11, y: -4, width: 15, height: 8), cornerRadius: 2.5), with: .color(Color(0xc9fff0)))
            g.fill(Path(roundedRect: CGRect(x: 10, y: 174, width: 180, height: 13), cornerRadius: 6.5), with: .color(ink))
            // The belt is exactly as fast as the foot on it.
            for i in 0..<12 {
                let x = 20 + (Double(i) * 25 - 100 * p + 200).truncatingRemainder(dividingBy: 150)
                if x < 172 { line(g, "M\(x) 180.500H\(min(178, x + 9))", Color(0x7a5f92), 3.5) }
            }
            for (k, c) in [(0.5, coat.shade), (0, coat.body)] {
                let f = Self.foot(p + k), hip = (x: k == 0 ? 82.0 : 100.0, y: 144 - 6 * cos(p * 4 * .pi)), x = 92 + f.x, y = 167 + f.y
                // The knee points forward, more so when the foot is up.
                line(g, "M\(hip.x) \(hip.y)Q\((hip.x + x) / 2 + 9 - f.y * 0.5) \((hip.y + y) / 2 - 1) \(x) \(y)", c, 12)
                var shoe = g; shoe.translateBy(x: x, y: y); shoe.rotate(by: .degrees(f.tip))
                shoe.fill(Path(ellipseIn: CGRect(x: -8, y: -7, width: 27, height: 14)), with: .color(c))
            }
            // Arms go against the legs.
            let s = cos(turn)
            arm(a, 38, 122, 16 + 8 * s, 116 + 26 * s); arm(a, 162, 122, 184 - 8 * s, 116 - 26 * s)
        case .lift:
            let y = 26 - 56 * Self.up(p), tilt = Self.shake(p) * 1.4, disc = 21 + 4 * Double(build.rawValue)
            // The bar bends a little under the weight, more when it is pushed.
            let bend = Self.strains(p) ? 9 * sin((p - 0.1) / 0.26 * .pi) : 1.5
            line(a, "M-14 \(y + bend - tilt)Q100 \(y - bend) 214 \(y + bend + tilt)", Color(0xb9a9c9), 8)
            for side in [-1.0, 1] {
                for (x, h, c) in [(108.0, disc * 0.68, 0x9d3a57), (95, disc, 0xef6f8f)] as [(Double, Double, UInt32)] {
                    a.fill(Path(roundedRect: CGRect(x: 100 + side * x - 7, y: y + bend + side * tilt - h, width: 14, height: 2 * h), cornerRadius: 5), with: .color(Color(c)))
                }
            }
            for (x1, x2, c) in [(38.0, 30.0, coat.body), (162, 170, coat.shade)] {
                // The elbows go out when the weight comes down.
                let out = (1 - Self.up(p)) * (x1 < 100 ? -24 : 24)
                line(a, "M\(x1) 116Q\(x1 + out) \((116 + y) / 2) \(x2) \(y)", c, 17 + 3.5 * Double(build.rawValue))
            }
        case .bike:
            // Wind in the back, and the road going by.
            for (i, y) in [52.0, 80, 108].enumerated() { let k = (p * 2 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1); var w = g; w.opacity = sin(k * .pi) * 0.9; line(w, "M\(44 - 44 * k) \(y)h\(-8 - 10 * sin(k * .pi))", .white, 4) }
            for i in 0..<5 {
                let x = -4 + (Double(i) * 44 - 220 * p + 440).truncatingRemainder(dividingBy: 220)
                var r = g; r.opacity = min(1, max(0, min(x + 4, 208 - x) / 24)) * 0.45
                line(r, "M\(x) 187.500h15", Color(0x7a5f92), 3.5)
            }
            for x in [42.0, 158] {
                var w = g; w.translateBy(x: x, y: 154); w.rotate(by: .degrees(p * 420))
                let r = 27.0
                w.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.35)))
                for k in 0..<3 { var s = w; s.rotate(by: .degrees(Double(k) * 60)); line(s, "M0 -25V25", Color(0xb9a9c9), 2.2) }
                w.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)), with: .color(ink), lineWidth: 6)
            }
            pedal(g, turn + .pi, hip: 108, coat.shade)
            line(g, "M42 154L74 118H144L98 154ZM74 118L98 154M144 118L158 154M147 126L138 98H150", Color(0xef6f8f), 6.5)
            line(g, "M70 116H86", ink, 8)
            // Holds on to the handlebar, whatever the body does.
            let hand = Self.onBody(p, CGPoint(x: 146, y: 100))
            arm(a, 160, 126, hand.x, hand.y)
        }
    }
    /// A place on the bike, seen from the rocking body. Undoes what `place` does.
    private static func onBody(_ p: Double, _ q: CGPoint) -> CGPoint {
        let w = p * 2 * .pi, r = -(7 + 5 * sin(w)) * .pi / 180, x = q.x - 94 - 2.5 * sin(w), y = q.y - 119 + 2 * cos(w * 2)
        return CGPoint(x: (x * cos(r) - y * sin(r)) / 0.66 + 100, y: (x * sin(r) + y * cos(r)) / (0.66 * (1 + 0.02 * cos(w * 2))) + 178)
    }
    private func pedal(_ g: Pen, _ w: Double, hip: Double, _ c: Color) {
        let x = 98 + 13 * cos(w), y = 154 + 13 * sin(w)
        g.stroke(Path(svg: "M98 154L\(x) \(y)"), with: .color(Color(0x3a1c38)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        g.stroke(Path(svg: "M\(hip) 114Q\(hip + 22 - (y - 154) * 0.5) \((112 + y) / 2 - 2) \(x) \(y - 3)"), with: .color(c), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        g.fill(Path(ellipseIn: CGRect(x: x - 8, y: y - 7, width: 23, height: 12)), with: .color(c))
    }

    /// In front of Pip.
    func before(_ g: Pen, _ a: Pen, _ p: Double, coat: Coat, arm: (Pen, CGFloat, CGFloat, CGFloat, CGFloat) -> Void) {
        if self == .bike { pedal(g, p * 2 * .pi, hip: 84, coat.body); return }
        // Drops of sweat, flying off to both sides.
        for i in 0..<3 {
            let k = (p * (self == .lift ? 2 : 1) + Double(i) / 3).truncatingRemainder(dividingBy: 1), left = i != 1
            var d = a; d.opacity = 1 - k
            d.translateBy(x: left ? 40 - 30 * k : 160 + 26 * k, y: 74 + CGFloat(i) * 7 - 26 * k + 34 * k * k); d.rotate(by: .degrees(left ? 50 : -50))
            d.fill(Path(svg: "M0 -9Q9 4 0 7Q-9 4 0 -9Z"), with: .color(Color(0x6fb6f2)))
        }
    }

    /// The headband, for a head without a hat. It is cut off where the body ends.
    static func band(_ a: Pen, _ body: Path) {
        var c = a; c.clip(to: body)
        c.fill(Path(svg: "M20 74Q100 52 180 74V88Q100 66 20 88Z"), with: .color(Color(0xef6f8f)))
        c.fill(Path(svg: "M20 79Q100 57 180 79V83Q100 61 20 83Z"), with: .color(.white.opacity(0.85)))
    }
}

/// How each build changes the drawing. The head stays the same, so every hat fits.
extension Build {
    var armWidth: CGFloat { [17, 20, 24, 29][rawValue] }
    /// How far the shoulders move out.
    var wide: CGFloat { [0, 1, 5, 8][rawValue] }
    var biceps: CGFloat { [0, 0, 15, 19][rawValue] }
    /// Chest and shoulders behind the round body. Runs the same way around as the body, so both make one shape.
    var chest: String? {
        switch self {
        case .soft: nil
        case .toned: "M44 92H156Q176 96 175 120Q172 148 150 162H50Q28 148 25 120Q24 96 44 92Z"
        case .strong: "M46 86H154Q184 90 183 116Q178 146 150 164H50Q22 146 17 116Q16 90 46 86Z"
        case .mighty: "M44 80H156Q194 84 192 114Q184 148 150 168H50Q16 148 8 114Q6 84 44 80Z"
        }
    }
    func lines(_ c: Pen, _ color: Color) {
        guard self >= .strong else { return }
        var d = "M72 149Q87 160 100 150Q113 160 128 149"
        if self == .mighty { d += "M100 151V172M86 166h28" }
        c.stroke(Path(svg: d), with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
    }
    static func brag(_ n: Int) -> String { ["Check these out!", "Strong, right?", "All hard work!"][n % 3] }
}
