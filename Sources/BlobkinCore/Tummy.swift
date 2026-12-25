import Foundation

/// Cookies given by hand. They are only for fun and have nothing to do with anyone's limits.
public struct Tummy: Sendable {
    public enum Bite: Equatable, Sendable { case yum(Int), full }
    /// So many in a row, and the first one is forgotten after `rest`.
    public static let room = 3, rest: TimeInterval = 600
    private var eaten: [Date] = [], total = 0
    public init() {}
    public mutating func offer(at now: Date) -> Bite {
        eaten.removeAll { now.timeIntervalSince($0) >= Self.rest || $0 > now }
        guard eaten.count < Self.room else { return .full }
        eaten.append(now); total += 1
        return .yum(total)
    }
}
