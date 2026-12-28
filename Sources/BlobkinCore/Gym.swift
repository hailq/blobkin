import Foundation

/// What Pip does while a session works.
public enum Workout: String, CaseIterable, Sendable {
    case run, lift, bike
    public var title: String { switch self { case .run: "Running"; case .lift: "Lifting"; case .bike: "Cycling" } }
}

/// Picks the workout that fits what the busiest session is doing, and stays with it for a while.
public struct Coach: Sendable {
    /// Sessions change what they do every few seconds. Nobody changes machines that often.
    public static let stay: TimeInterval = 30, turns: TimeInterval = 300
    private var now: Workout?, since: Date?
    public init() {}

    /// Nil means the desk: the laptop and the glasses.
    public mutating func pick(_ sessions: [Session], at t: Date) -> Workout? {
        guard let s = sessions.filter({ $0.state == .working }).max(by: { ($0.last, $0.id) < ($1.last, $1.id) }) else { now = nil; since = nil; return nil }
        if let since, (0..<Self.stay).contains(t.timeIntervalSince(since)) { return now }
        let next = Self.fitting(s, at: t)
        if next != now || since == nil { now = next; since = t }
        return now
    }
    static func fitting(_ s: Session, at t: Date) -> Workout? {
        switch s.detail {
        case "Running commands": return .run
        case "Editing files": return .lift
        case "Searching", "Searching the web": return .bike
        case "Thinking", "Reading files", "Reading the web": return nil
        default:
            // Codex does not say more than "Working", so everyone gets a turn.
            let n = s.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } + Int(t.timeIntervalSince1970 / Self.turns)
            return Workout.allCases[n % Workout.allCases.count]
        }
    }
}

/// How strong Pip looks.
public enum Build: Int, CaseIterable, Codable, Comparable, Identifiable, Sendable {
    case soft, toned, strong, mighty
    public var id: Int { rawValue }
    public var title: String { ["Soft", "Toned", "Strong", "Mighty"][rawValue] }
    /// Workouts it takes.
    public var needs: Int { [0, 3, 10, 25][rawValue] }
    public static func < (a: Build, b: Build) -> Bool { a.rawValue < b.rawValue }
    public static func after(_ workouts: Int) -> Build { allCases.last { $0.needs <= workouts } ?? .soft }
}

/// Counts long pieces of work, never tokens. Every whole day without a workout costs one.
public struct Muscle: Codable, Equatable, Sendable {
    /// This long is a workout, and so many count in a day.
    public static let long: Millis = 10 * minute, daily = 3
    public private(set) var workouts = 0
    private var day: Millis = 0, count = 0
    /// The last day off that is already paid for. Missing in the first previews.
    private var rested: Millis?
    /// A build was lost, and Pip has not said so yet.
    private var faded: Bool?
    /// When each session last finished, so nothing counts twice.
    private var seen: [String: Millis] = [:]
    /// The build Pip has already shown off.
    public private(set) var shown = Build.soft
    public init(workouts: Int = 0) { self.workouts = workouts; shown = .after(workouts) }

    public var build: Build { .after(workouts) }
    public func today(at now: Millis) -> Int { day == startOfDay(now, back: 0) ? count : 0 }
    /// How many more until the next build. Nil for the last one.
    public var missing: Int? { Build(rawValue: build.rawValue + 1).map { $0.needs - workouts } }

    /// `met`: work from before Pip came does not count.
    public mutating func train(_ sessions: [Session], met: Millis, at now: Millis) {
        let today = startOfDay(now, back: 0)
        for s in sessions.sorted(by: { $0.since < $1.since }) where Self.counts(s) && s.since > met {
            // The logs and the helper can differ by a moment about the same end.
            if let last = seen[s.id], s.since - last < Self.long - minute { continue }
            seen[s.id] = s.since
            // It belongs to the day it ended on, also when Blobkin only hears of it the next morning.
            let ended = max(day, min(today, startOfDay(s.since, back: 0)))
            rest(until: ended)
            if day != ended { day = ended; count = 0 }
            if count < Self.daily { count += 1; workouts += 1 }
        }
        rest(until: today)
        if seen.values.contains(where: { now - $0 > 2 * BlobkinCore.day }) { seen = seen.filter { now - $0.value <= 2 * BlobkinCore.day } }
    }
    /// Takes one workout for every whole day between the last one and `today`.
    private mutating func rest(until today: Millis) {
        let last = max(day, rested ?? 0)
        guard last > 0 else { return }
        // Rounded, because a day can have 23 or 25 hours.
        let off = Int(((today - last) / BlobkinCore.day).rounded()) - 1
        guard off > 0 else { return }
        workouts = max(0, workouts - off)
        if build < shown { faded = true }
        rested = startOfDay(today, back: 1)
        shown = min(shown, build) // so it is news again when it comes back
    }
    public static func counts(_ s: Session) -> Bool { s.state == .finished && (s.took ?? 0) >= long }

    /// The new build, until Pip has shown it.
    public var news: Build? { build > shown ? build : nil }
    /// The smaller build Pip is back to, until it has said so.
    public var loss: Build? { faded == true && news == nil ? build : nil }
    public mutating func show() { shown = build; faded = nil }
    /// The build that is left tomorrow when nothing long happens today. Nil when no build is at stake.
    public func risk(at now: Millis) -> Build? {
        guard workouts > 0, day < startOfDay(now, back: 0) else { return nil }
        let after = Build.after(workouts - 1)
        return after < build ? after : nil
    }
}
