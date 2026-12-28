import Foundation

/// What Pip does when nothing works and nothing waits.
public enum Pastime: String, CaseIterable, Sendable {
    case read, water, yoyo, dance, doze
    /// After a long session: a towel and something to drink.
    case rest
    public var title: String { switch self { case .read: "Reading"; case .water: "Watering a Plant"; case .yoyo: "Playing Yo-Yo"; case .dance: "Dancing"; case .doze: "Dozing"; case .rest: "After the Gym" } }
}

/// Decides what Pip does with its free time. It stands around in between, so every activity stays a small surprise.
public struct Leisure: Sendable {
    /// Seconds of calm before it starts, and how long it does something and nothing.
    public static let wait: TimeInterval = 60, stay: TimeInterval = 180, pause: TimeInterval = 90
    /// Pip shows its muscles first, and then catches its breath until so long after the session ended.
    public static let flex: Millis = minute, breath: Millis = 4 * minute
    static let fun: [Pastime] = [.read, .water, .yoyo, .dance]
    private var since: Date?
    public init() {}

    public mutating func pick(calm: Bool, at t: Date, hour: Int) -> Pastime? {
        guard calm else { since = nil; return nil }
        let start = since ?? t
        since = start
        let e = t.timeIntervalSince(start) - Self.wait
        guard e >= 0 else { return nil }
        let round = Int(e / (Self.stay + Self.pause))
        guard e - Double(round) * (Self.stay + Self.pause) < Self.stay else { return nil }
        // Late in the evening it nods off every other time.
        if hour >= 22 || hour < 6, round % 2 == 0 { return .doze }
        // Not always the same one first.
        return Self.fun[(Int(start.timeIntervalSince1970 / 60) + round) % Self.fun.count]
    }
    /// Whether Pip still catches its breath: a workout ended, nothing else runs, and the flexing is over.
    public static func rests(_ sessions: [Session], at now: Millis, cheering: Bool) -> Bool {
        guard !sessions.contains(where: { $0.state == .working }), let end = sessions.filter(Muscle.counts).map(\.since).max() else { return false }
        // While the finished session still waits to be seen there is no need to hurry.
        return cheering ? (flex..<Mood.celebration).contains(now - end) : (0..<breath).contains(now - end)
    }
}
