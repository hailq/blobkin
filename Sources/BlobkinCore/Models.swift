import Foundation

public enum Provider: String, Codable, Sendable { case claude, codex
    public var name: String { self == .claude ? "Claude" : "Codex" }
}

public struct Session: Codable, Identifiable, Equatable, Sendable {
    public enum State: String, Codable, Sendable { case needs, working, finished, idle }
    /// The name the app gives the session, if it has one.
    public var title: String?
    public var name: String { title ?? project }
    /// Where the session runs, so Blobkin can bring that app forward.
    public enum Place: String, Codable, Sendable { case claudeApp, codexApp, terminal }
    public var id: String, provider: Provider, project: String, state: State, detail: String
    public var since: Millis, last: Millis
    public var place: Place?
    /// Runs on another computer.
    public var away = false
    /// Stopped because a limit is used up. Waiting helps, the user cannot.
    public var limitReached = false
    /// How long the work took, for a finished session. Nil when the start was not seen.
    public var took: Millis?
    /// When the work was asked for. `since` starts again after every question.
    public var began: Millis?
    /// How long it has worked, without the time it waited for an answer or the Mac slept.
    public var ran: Millis?
    /// "Working, 12 min", or how long ago it finished or asked.
    public func age(at now: Millis) -> String { state == .working && ran != nil ? ago(0, now: ran!) : ago(since, now: now) }
    /// "is finished! It took 12 min."
    public var doneWords: String { (took ?? 0) >= minute ? "is finished! It took \(ago(0, now: took!))." : "is finished!" }

    public init(id: String, provider: Provider, project: String, state: State, detail: String, since: Millis, last: Millis, place: Place? = nil, limitReached: Bool = false, took: Millis? = nil) {
        self.id = id; self.provider = provider; self.project = project; self.state = state; self.detail = detail
        self.since = since; self.last = last; self.place = place; self.limitReached = limitReached; self.took = took
    }
}

public struct Limit: Codable, Equatable, Sendable {
    public var provider: Provider, label: String, used: Double, resetsAt: Millis, window: Millis, at: Millis
    public var usedSince = false, estimated = false

    public init(provider: Provider, label: String, used: Double, resetsAt: Millis, window: Millis, at: Millis, usedSince: Bool = false, estimated: Bool = false) {
        self.provider = provider; self.label = label; self.used = used; self.resetsAt = resetsAt
        self.window = window; self.at = at; self.usedSince = usedSince; self.estimated = estimated
    }
    /// What is left right now. A window that has reset is full again.
    public func left(at now: Millis) -> Double { now >= resetsAt ? 100 : max(0, 100 - used) }
}

/// One answer from a model.
struct Use {
    var t: Millis, session: String, provider: Provider, model: String, project: String, output: Double, cost: Double
}

public struct DayTokens: Codable, Equatable, Sendable {
    public var start: Millis, claude: Double, codex: Double
    public var total: Double { claude + codex }
    public init(start: Millis, claude: Double, codex: Double) { self.start = start; self.claude = claude; self.codex = codex }
}

public struct ProjectTokens: Codable, Equatable, Sendable {
    public var name: String, output: Double
    public init(name: String, output: Double) { self.name = name; self.output = output }
}

public struct Snapshot: Codable, Equatable, Sendable {
    public var at: Millis
    public var sessions: [Session], limits: [Limit]
    /// Seven days, the last one is today. Counts what the models wrote (output tokens).
    public var week: [DayTokens]
    public var projects: [ProjectTokens]
    /// Providers used in the last 24 hours. Only these influence the mood.
    public var active: [Provider]

    public init(at: Millis, sessions: [Session], limits: [Limit], week: [DayTokens], projects: [ProjectTokens], active: [Provider]) {
        self.at = at; self.sessions = sessions; self.limits = limits; self.week = week; self.projects = projects; self.active = active
    }
    /// What the cookie jar shows: the short window, which moves as you work. Once any limit is used up,
    /// that one, because nothing else counts until it refills.
    public func jar(_ p: Provider, at now: Millis) -> Limit? {
        let mine = limits.filter { $0.provider == p }
        return mine.filter { $0.left(at: now) < 1 }.max { $0.resetsAt < $1.resetsAt } ?? mine.min { $0.window < $1.window }
    }
    /// Who has the fewest cookies left, when it is only a few. Goes by the jar on screen, so a week that runs
    /// low does not make a full jar look empty: the week has its own warning.
    public func hungriest(at now: Millis) -> (provider: Provider, left: Double)? {
        active.compactMap { p in jar(p, at: now).map { (p, $0.left(at: now)) } }.filter { $0.1 < 20 }.min { $0.1 < $1.1 }
    }
    /// The limit that runs out first for a provider.
    public func tightest(_ p: Provider, at now: Millis) -> Limit? {
        limits.filter { $0.provider == p }.min { $0.left(at: now) < $1.left(at: now) }
    }
}

public enum Mood: String, CaseIterable, Sendable {
    case happy, focus, wave, cheer, hungry, nap

    /// How long Blobkin celebrates a finished session.
    public static let celebration: Millis = 10 * minute
    /// Shorter while others still work, so Pip goes back to training.
    public static let quickCheer: Millis = 20_000

    public init(_ s: Snapshot, now: Millis) {
        let cheer = s.sessions.contains { $0.state == .working } ? Self.quickCheer : Self.celebration
        let left = s.active.compactMap { s.tightest($0, at: now)?.left(at: now) }
        if s.sessions.contains(where: { $0.state == .needs && !$0.limitReached }) { self = .wave }
        else if !left.isEmpty, left.allSatisfy({ $0 < 1 }) { self = .nap }
        else if s.sessions.contains(where: { $0.state == .finished && now - $0.since < cheer }) { self = .cheer }
        else if s.hungriest(at: now) != nil { self = .hungry }
        else if s.sessions.contains(where: { $0.state == .working }) { self = .focus }
        else { self = .happy }
    }
}
