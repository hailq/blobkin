import CoreGraphics
import Foundation

/// How Pip stands at one moment: the bottom left corner of its window, and how its body is stretched and turned.
public struct Stance: Equatable, Sendable {
    public var at: CGPoint, turn = 0.0, wide = 1.0, tall = 1.0
    public init(at: CGPoint, turn: Double = 0, wide: Double = 1, tall: Double = 1) { self.at = at; self.turn = turn; self.wide = wide; self.tall = tall }
}

/// Pip hopping from one place to another: a crouch, a few hops that lean into the way, and a soft landing.
public struct Walk: Sendable {
    static let crouch = 0.14, landing = 0.3
    let from: CGPoint, to: CGPoint, hops: Int, hop: Double, height: Double
    public init(from: CGPoint, to: CGPoint) {
        self.from = from; self.to = to
        let far = Double(hypot(to.x - from.x, to.y - from.y))
        hops = max(1, min(6, Int((far / 190).rounded(.up))))
        let each = far / Double(hops)
        hop = 0.24 + min(0.12, each / 2500)
        height = min(62, 14 + each * 0.24)
    }
    var way: Double { Double(hops) * hop }
    public var seconds: Double { Self.crouch + way + Self.landing }

    public func stance(at t: Double) -> Stance {
        if t < Self.crouch {
            let k = sin(max(0, t) / Self.crouch * .pi / 2)
            return Stance(at: from, wide: 1 + 0.08 * k, tall: 1 - 0.13 * k)
        }
        if t >= Self.crouch + way {
            // Lands softly and swings out.
            let k = min(1, (t - Self.crouch - way) / Self.landing), s = cos(k * 3 * .pi) * pow(1 - k, 2)
            return Stance(at: to, wide: 1 + 0.08 * s, tall: 1 - 0.13 * s)
        }
        let p = (t - Self.crouch) / way, u = (p * Double(hops)).truncatingRemainder(dividingBy: 1)
        // Slower at both ends, but always on the move.
        let e = 0.45 * p + 0.55 * p * p * (3 - 2 * p), air = 4 * u * (1 - u), ground = pow(abs(2 * u - 1), 3.5)
        let side = max(-1, min(1, Double(to.x - from.x) / 120))
        return Stance(at: CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e + height * air),
                      turn: -9 * side * air, wide: 1 + 0.08 * ground - 0.04 * air, tall: 1 - 0.13 * ground + 0.06 * air)
    }
}

/// Goes a little too far and comes back, like something soft. 0 at the start, 1 at the end.
public func springy(_ k: Double) -> Double {
    let c = 1.3, x = min(1, max(0, k)) - 1
    return 1 + (c + 1) * x * x * x + c * x * x
}

/// Pip in the hand: it swings after the hand and hangs still when the hand does.
public struct Swing: Sendable {
    public private(set) var angle = 0.0
    private var speed = 0.0
    public init() {}
    /// `dx`: how far the hand went sideways in the last `dt` seconds.
    public mutating func step(dx: Double, dt: Double) {
        let pull = max(-24, min(24, dx / max(dt, 0.001) * 0.022))
        speed += ((pull - angle) * 170 - speed * 13) * dt
        angle = max(-30, min(30, angle + speed * dt))
    }
}
