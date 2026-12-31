import AppKit
import BlobkinCore
import SwiftUI

/// What Pip carries on Lunar New Year. It opens with a click and holds a wish.
enum Envelope { case closed, open }

/// The extras for the three New Year days, in the same 200 by 200 space as Pip.
enum NewYear {
    /// The horn rolls out, trembles and curls up again.
    static func horn(_ g: Pen, _ t: Double) {
        func soft(_ x: Double) -> Double { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
        let p = t / Blob.toot, out = min(soft((p - 0.1) / 0.14), 1 - soft((p - 0.72) / 0.18)), long = 12 + 62 * out
        var h = g
        h.translateBy(x: 104, y: 126); h.rotate(by: .degrees(8 - 6 * out + (out > 0.95 ? 2.5 * sin(p * 90) : 0)))
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ high: CGFloat, _ r: CGFloat, _ c: UInt32) { h.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: high), cornerRadius: r), with: .color(Color(c))) }
        func dot(_ x: CGFloat, _ r: CGFloat, _ c: UInt32) { h.fill(Path(ellipseIn: CGRect(x: x - r, y: -r + 1, width: 2 * r, height: 2 * r)), with: .color(Color(c))) }
        box(8, -6, long, 12, 4, 0x7f78dd)
        for i in 0..<4 { let x = 16 + CGFloat(i) * 17; if x + 7 < long + 6 { box(x, -6, 7, 12, 0, 0xffd166) } }
        let r = 13 - 5 * out
        dot(8 + long, r, 0x7f78dd); dot(8 + long, r * 0.6, 0xffd166); dot(8 + long, r * 0.28, 0x7f78dd)
        box(-8, -5, 20, 10, 4, 0xef6f8f)
        guard out > 0.8 else { return }
        for d in ["M\(26 + long) -14L\(34 + long) -20", "M\(28 + long) 0H\(38 + long)", "M\(26 + long) 14L\(34 + long) 20"] {
            h.stroke(Path(svg: d), with: .color(Color(0xffb52e)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }

    /// The year in dark digits on a wide gold band around the top hat.
    static func band(_ g: Pen, _ year: Int) {
        g.fill(Path(svg: "M64 15Q100 23 136 15V43Q100 51 64 43Z"), with: .color(Color(0xffc53d)))
        let digits = ["M4 0Q8 0 8 7Q8 14 4 14Q0 14 0 7Q0 0 4 0Z", "M1 2L4 0V14", "M0 1Q8 -2 8 4Q8 7 0 14H8", "M0 0H8L4 6Q9 6 8 11Q6 15 0 13", "M6 14V0L0 9H9", "M8 0H1V6Q9 5 8 11Q6 15 0 13", "M7 0Q0 4 0 10Q1 14 4 14Q8 14 8 10Q8 6 0 8", "M0 0H8L3 14", "M4 0Q9 0 7 4Q5 7 2 9Q-2 14 4 14Q10 14 6 9Q3 7 1 4Q-1 0 4 0Z", "M8 6Q0 8 0 4Q0 0 4 0Q8 0 8 4Q8 10 1 14"]
        for (i, c) in String(year).suffix(4).enumerated() {
            guard let n = c.wholeNumberValue else { continue }
            let x = 72.5 + CGFloat(i) * 15.6, off = (x + 4 - 100) / 36
            var d = g; d.translateBy(x: x, y: 24.5 - 3.5 * off * off)
            d.stroke(Path(svg: digits[n]), with: .color(Color(0x3b3560)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
        }
    }

    /// Red paper with a gold seal, in the hand without the umbrella.
    static func envelope(_ g: Pen, _ e: Envelope) {
        var p = g
        p.translateBy(x: 12, y: 144); p.rotate(by: .degrees(-8))
        func fill(_ d: String, _ c: UInt32) { p.fill(Path(svg: d), with: .color(Color(c))) }
        func dot(_ y: CGFloat, _ r: CGFloat, _ c: UInt32) { p.fill(Path(ellipseIn: CGRect(x: -r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(c))) }
        if e == .open {
            fill("M-17 -20L0 -36L17 -20Z", 0xb0222f)
            dot(-22, 12, 0xe39a12); dot(-22, 9, 0xffd166)
        }
        p.fill(Path(roundedRect: CGRect(x: -17, y: -22, width: 34, height: 46), cornerRadius: 4), with: .color(Color(0xd8323f)))
        if e == .closed { fill("M-17 -20Q-17 -22 -15 -22H15Q17 -22 17 -20L0 -4Z", 0xb0222f) }
        dot(e == .closed ? -3 : 3, 7.5, 0xffc53d); dot(e == .closed ? -3 : 3, 3.5, 0xd8323f)
    }
    /// A click on the envelope of the desktop pet, measured from its bottom left corner.
    @MainActor static func onEnvelope(_ p: CGPoint) -> Bool {
        let k = min(Pet.size.width / Blob.box.width, (Pet.size.height - Pet.headroom) / Blob.box.height)
        let x = Blob.box.midX + (p.x - Pet.size.width / 2) / k, y = Blob.box.maxY - p.y / k
        return x < 38 && y > 104 && y < 184
    }

    /// Small ones in the sky over the hills, one after another.
    static func fireworks(_ g: GraphicsContext, _ s: CGSize, night: Bool, _ time: Double?) {
        let colors: [UInt32] = night ? [0xffd166, 0xff9db5, 0x9fe8ff] : [0xd8323f, 0x5f57bd, 0xffffff]
        let k = s.height / 152
        for (i, (x, y, size)) in ([(0.47, 0.15, 24), (0.80, 0.17, 27), (0.05, 0.42, 20), (0.64, 0.12, 20)] as [(CGFloat, CGFloat, CGFloat)]).enumerated() {
            let p = time.map { ($0 / 3.2 + Double(i) * 0.27).truncatingRemainder(dividingBy: 1) } ?? [0.45, 0.35, 0.4, 0.95][i]
            var c = g; c.translateBy(x: x * s.width, y: y * s.height)
            let color = Color(colors[i % 3])
            if p < 0.2 { // on the way up
                c.opacity = p / 0.2
                c.fill(Path(ellipseIn: CGRect(x: -1.5, y: (1 - p / 0.2) * 60 * k, width: 3, height: 7)), with: .color(color))
            } else if p < 0.85 {
                let q = (p - 0.2) / 0.65, r = size * k * (1 - pow(1 - q, 3))
                c.opacity = 1 - q * q * q; c.translateBy(x: 0, y: 5 * q * q * k)
                for n in 0..<12 {
                    let w = Double(n) / 12 * 2 * .pi, far = n % 2 == 0 ? r : r * 0.62
                    var ray = Path(); ray.move(to: CGPoint(x: cos(w) * far * 0.62, y: sin(w) * far * 0.62)); ray.addLine(to: CGPoint(x: cos(w) * far, y: sin(w) * far))
                    c.stroke(ray, with: .color(n % 2 == 0 ? color : Color(0xffd166)), style: StrokeStyle(lineWidth: 2.8 * k, lineCap: .round))
                }
            }
        }
    }
}

/// Falls once and is gone. Clicks go through it.
struct Confetti: View {
    static let seconds = 3.2
    var start = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40)) { now in
            Canvas { g, s in
                let t = now.date.timeIntervalSince(start)
                guard t < Self.seconds else { return }
                for i in 0..<70 {
                    // Up and apart from the middle, then down with a flutter.
                    let a = Double(i * 37 % 70) / 70, b = Double(i * 53 % 70) / 70, c = Double(i * 17 % 70) / 70
                    let x = s.width * (0.5 + (a - 0.5) * 1.05 * (1 - exp(-2.6 * t))) + 7 * sin(t * (3 + 3 * b) + Double(i))
                    let y = s.height * (0.62 - (0.35 + 0.5 * b) * (1 - exp(-3.2 * t)) + (0.04 + 0.05 * c) * t * t)
                    var p = g
                    p.opacity = min(1, (Self.seconds - t) / 0.7)
                    p.translateBy(x: x, y: y); p.rotate(by: .radians(t * (2 + 4 * c) + Double(i))); p.scaleBy(x: 1, y: cos(t * (5 + 4 * a) + Double(i)))
                    p.fill(Path(roundedRect: CGRect(x: -4, y: -2.5, width: 8, height: 5), cornerRadius: 1.2), with: .color(Color([0xef6f8f, 0xffd166, 0x7f78dd, 0x5cc9a7, 0x6fb6f2][i % 5])))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Throws the confetti once on January 1, on the desktop or in the window, whichever comes first.
@MainActor enum Party {
    private static var again = false
    static func due() -> Bool {
        let u = UserDefaults.standard, year = Together.year
        guard Together.special == .newYear, !u.bool(forKey: Key.quiet), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return false }
        if Together.tried != nil { defer { again = false }; return again }
        guard u.integer(forKey: Key.confetti) != year else { return false }
        u.set(year, forKey: Key.confetti)
        return true
    }
    static func rewind() { again = true }
}

/// Only in previews: look at the three days without waiting for them.
@MainActor
final class NewYearMenu: NSObject {
    static let shared = NewYearMenu()
    var onTry: () -> Void = {}
    private let days: [(String, SpecialDay?)] = [("New Year’s Eve", .newYearsEve), ("New Year’s Day", .newYear), ("Lunar New Year", .lunarNewYear), ("Back to Today", nil)]
    func addItems(to m: NSMenu) {
        guard Gym.preview else { return }
        let sub = NSMenu()
        for (i, d) in days.enumerated() {
            let x = sub.addItem(withTitle: d.0, action: #selector(attempt), keyEquivalent: ""); x.target = self; x.tag = i
            x.state = d.1 != nil && d.1 == Together.tried ? .on : .off
        }
        m.addItem(withTitle: "Try New Year (Preview)", action: nil, keyEquivalent: "").submenu = sub
    }
    @objc private func attempt(_ i: NSMenuItem) { pick(days[i.tag].1) }
    func pick(_ d: SpecialDay?) { Together.tried = d; Party.rewind(); onTry() }
}
