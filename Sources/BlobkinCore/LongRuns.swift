import Foundation

/// A stopwatch for every piece of work. It stands still while the Mac sleeps and while a session waits for an answer.
public struct LongRuns: Sendable {
    public enum News: Equatable, Sendable {
        /// Still running after this long.
        case long(Session, Millis)
        /// Nothing was heard from it for this long. It may be fine, so this is only a question.
        case silent(Session, Millis)
        /// Several long ones, the longest first in line.
        case many(Int, longest: Session, Millis)
    }
    private struct Run { var began: Millis, ran: Millis, last: Millis, silence: Millis, told = 0.0, toldSilence = false, working: Bool }
    private var runs: [String: Run] = [:], awake: Millis?, spoke: Millis?

    public static let silent: Millis = 10 * minute
    /// Several tasks that get long one after another share a bubble.
    static let pause: Millis = 5 * minute
    public init() {}

    /// When to speak up: first after `first`, then after half an hour, then every hour.
    static func mark(_ ran: Millis, first: Millis) -> Millis {
        ran < first ? 0 : ran >= hour ? (ran / hour).rounded(.down) * hour : ran >= 30 * minute ? 30 * minute : first
    }

    /// Notes how long each session has worked and writes it into the list. `awake` is a clock that stops while the Mac sleeps.
    public mutating func look(_ sessions: inout [Session], now: Millis, awake: Millis) {
        let step = max(0, awake - (self.awake ?? awake))
        self.awake = awake
        var next: [String: Run] = [:]
        for i in sessions.indices {
            let s = sessions[i]
            guard s.state == .working || s.state == .needs else { continue }
            let old = runs[s.id], began = s.began ?? (s.state == .working ? s.since : old?.began ?? s.since)
            var r: Run
            // A question resets `since`, so without a known start the run goes on after the answer.
            if let old, old.began == began || s.began == nil && !old.working {
                r = old; r.began = began
                if s.state == .working, old.working { r.ran += step; r.silence += step }
                if s.last != old.last || !old.working { r.silence = 0; r.toldSilence = false }
                r.last = s.last
            } else {
                r = Run(began: began, ran: max(0, (s.state == .working ? now : s.since) - began), last: s.last, silence: max(0, now - s.last), working: true)
            }
            r.working = s.state == .working
            next[s.id] = r
            sessions[i].ran = r.ran
        }
        runs = next
    }

    /// What is worth saying now, if anything. `sessions` are those someone wants to hear about. It counts as said.
    public mutating func news(_ sessions: [Session], first: Millis) -> News? {
        guard first > 0, let awake else { return nil }
        let working = sessions.filter { $0.state == .working && runs[$0.id] != nil }
        if let s = working.first(where: { runs[$0.id]!.silence >= Self.silent && !runs[$0.id]!.toldSilence }) {
            let r = runs[s.id]!
            runs[s.id]!.toldSilence = true
            runs[s.id]!.told = max(r.told, Self.mark(r.ran, first: first)) // one bubble for both
            return .silent(s, r.silence)
        }
        guard awake - (spoke ?? -.infinity) >= Self.pause else { return nil }
        let long = working.filter { runs[$0.id]!.ran >= first }.sorted { runs[$0.id]!.ran > runs[$1.id]!.ran }
        guard let top = long.first, long.contains(where: { Self.mark(runs[$0.id]!.ran, first: first) > runs[$0.id]!.told }) else { return nil }
        for s in long { runs[s.id]!.told = Self.mark(runs[s.id]!.ran, first: first) }
        spoke = awake
        return long.count > 1 ? .many(long.count, longest: top, runs[top.id]!.ran) : .long(top, runs[top.id]!.ran)
    }
}

extension LongRuns.News {
    public var session: Session? { switch self { case .long(let s, _), .silent(let s, _): s; case .many: nil } }
    public var title: String { switch self { case .long(let s, _), .silent(let s, _): s.name; case .many(let n, _, _): "\(n) tasks are still running" } }
    public var text: String {
        switch self {
        case .long(_, let t): "Still at it after \(ago(0, now: t))."
        case .silent(_, let t): "I’ve heard nothing for \(ago(0, now: t)). It may just be busy. Want to look?"
        case .many(_, let s, let t): "The longest: \(s.name), \(ago(0, now: t))."
        }
    }
}
