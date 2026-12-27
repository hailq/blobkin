import Foundation

/// Notices when someone leaves the Mac for a while and comes back.
public struct Absence: Sendable {
    public static let long: TimeInterval = 300, back: TimeInterval = 60
    public private(set) var since: Date?
    public init() {}
    /// Gone for sure, because the Mac sleeps or is locked.
    public mutating func leave(at now: Date) { since = since ?? now }
    /// `idle`: seconds without a key or the mouse. Gives the time of leaving, once, on the return from a long absence.
    public mutating func look(idle: TimeInterval, at now: Date) -> Date? {
        if idle >= Self.long { since = since ?? now.addingTimeInterval(-idle); return nil }
        guard let s = since, idle < Self.back else { return nil }
        since = nil
        return now.timeIntervalSince(s) >= Self.long ? s : nil
    }
    /// One sentence for everything that happened. Nil for a single thing, which gets its own bubble anyway.
    public static func words(finished: Int, asking: Int) -> String? {
        guard finished + asking > 1 else { return nil }
        let done = finished == 0 ? nil : finished == 1 ? "1 is finished" : "\(finished) are finished"
        let ask = asking == 0 ? nil : asking == 1 ? "1 has a question" : "\(asking) have questions"
        return [done, ask].compactMap { $0 }.joined(separator: ", ") + "."
    }
}
