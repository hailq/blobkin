import CoreGraphics
import Foundation

/// Recognizes a pointer shaken left and right over Pip.
public struct Shake: Sendable {
    public static let turns = 4, within: TimeInterval = 1.2, stride: CGFloat = 14
    private var last: CGFloat?, far: CGFloat = 0, way = 0, touched = false, times: [Date] = []
    public init() {}
    /// `on`: the pointer is over Pip, or crossed it since the last call. True when it was a shake.
    public mutating func move(_ x: CGFloat, on: Bool, at now: Date) -> Bool {
        guard last != nil else { last = x; far = x; touched = on; return false }
        last = x
        touched = touched || on
        if way == 0 { if abs(x - far) >= Self.stride { way = x > far ? 1 : -1; far = x }; return false }
        if (x - far) * CGFloat(way) >= 0 { far = x; return false }
        guard abs(x - far) >= Self.stride else { return false }
        // Turned around. The way there counts only if it went over Pip.
        way = -way; far = x
        if touched { times.append(now) } else { times = [] }
        touched = on
        times.removeAll { now.timeIntervalSince($0) > Self.within }
        guard times.count >= Self.turns else { return false }
        self = Shake()
        return true
    }
}

/// What is worth a bubble while Pip hides: each finished session once, and low cookies once.
public struct Tidings: Sendable {
    public enum News: Equatable, Sendable { case finished(String), low(String) }
    private var heard: Set<String>?, low: String?
    public init() {}
    /// Everything here is known already, for example because Pip stood there and said it.
    public mutating func know(finished: [String], low: String?) { heard = (heard ?? []).union(finished); self.low = low }
    public mutating func know(finished: [String]) { know(finished: finished, low: low) }
    /// The next news, or nil. What was finished before the first call is old news.
    public mutating func next(finished: [String], low: String?) -> News? {
        guard let known = heard else { heard = Set(finished); return next(finished: finished, low: low) }
        if let f = finished.first(where: { !known.contains($0) }) { heard?.insert(f); return .finished(f) }
        defer { self.low = low }
        return low.flatMap { $0 == self.low ? nil : .low($0) }
    }
}

public enum Shoo {
    /// The corner of `area` where Pip covers least of `window`. When several are as good, the one farthest from
    /// the pointer. Never the corner it is in already.
    public static func corner(_ pip: CGRect, in area: CGRect, window: CGRect?, pointer: CGPoint) -> CGPoint {
        let m: CGFloat = 8, left = area.minX + m, right = area.maxX - pip.width - m, low = area.minY + m, high = area.maxY - pip.height - m
        let all = [(left, low), (right, low), (left, high), (right, high)].map { CGPoint(x: $0.0, y: $0.1) }
        let fresh = all.filter { !CGRect(origin: $0, size: pip.size).intersects(pip) }
        func covered(_ o: CGPoint) -> CGFloat {
            guard let i = window?.intersection(CGRect(origin: o, size: pip.size)), !i.isNull else { return 0 }
            return (i.width * i.height / 100).rounded()
        }
        func away(_ o: CGPoint) -> CGFloat { hypot(o.x + pip.width / 2 - pointer.x, o.y + pip.height / 2 - pointer.y) }
        return (fresh.isEmpty ? all : fresh).min { covered($0) == covered($1) ? away($0) > away($1) : covered($0) < covered($1) }!
    }

    public enum Edge: String, Sendable { case left, right }
    /// The nearer side of the screen where Pip can hide: no Dock and no second screen there.
    public static func edge(_ pip: CGRect, screen: CGRect, area: CGRect, others: [CGRect]) -> Edge? {
        func free(_ e: Edge) -> Bool { Shoo.free(e, screen: screen, area: area, others: others) }
        let near: Edge = pip.midX < area.midX ? .left : .right, other: Edge = near == .left ? .right : .left
        return free(near) ? near : free(other) ? other : nil
    }
    private static func free(_ e: Edge, screen: CGRect, area: CGRect, others: [CGRect]) -> Bool {
        let x = e == .left ? screen.minX : screen.maxX
        guard abs((e == .left ? area.minX : area.maxX) - x) < 1 else { return false }
        return !others.contains { $0.minY < screen.maxY && $0.maxY > screen.minY && abs((e == .left ? $0.maxX : $0.minX) - x) < 2 }
    }
    /// The edge Pip is pushed against, with the middle of its body at `x`. Nil when it is not, or cannot hide there.
    public static func pushed(_ x: CGFloat, screen: CGRect, area: CGRect, others: [CGRect]) -> Edge? {
        let e: Edge? = x < screen.minX + 32 ? .left : x > screen.maxX - 32 ? .right : nil
        return e.flatMap { free($0, screen: screen, area: area, others: others) ? $0 : nil }
    }
}
