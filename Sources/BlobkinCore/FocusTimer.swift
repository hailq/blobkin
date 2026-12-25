import Foundation

/// A stretch of focus with a fixed end, so it stays right when the Mac sleeps or Blobkin starts again.
public struct FocusTimer: Codable, Equatable, Sendable {
    public enum Phase: Sendable { case running, finished, missed }
    public static let choices = [15, 25, 50]
    /// A cheer that comes later than this makes no sense any more.
    public static let grace: TimeInterval = 600

    public var minutes: Int, end: Date
    public init(minutes: Int, from now: Date) { self.minutes = minutes; end = now + Double(minutes) * 60 }
    public init(minutes: Int, end: Date) { self.minutes = minutes; self.end = end }

    public func phase(at now: Date) -> Phase { now < end ? .running : now.timeIntervalSince(end) < Self.grace ? .finished : .missed }
    /// Whole minutes left, counting the one that has begun.
    public func left(at now: Date) -> Int { max(0, Int((end.timeIntervalSince(now) / 60).rounded(.up))) }
    /// Seconds until `left` changes or the time is up.
    public func nextChange(at now: Date) -> TimeInterval {
        let s = end.timeIntervalSince(now), rest = s.truncatingRemainder(dividingBy: 60)
        return s <= 0 ? 0 : rest > 0 ? rest : 60
    }
}
