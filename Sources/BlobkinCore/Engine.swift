import Foundation
import BlobkinNotes

/// Turns the files on this Mac into one snapshot. Reads only, never writes, never uses the network.
/// Not thread-safe: call it from one queue.
public final class Engine {
    public struct Places {
        public var claude: String, codex: String
        /// Blobkin's own folder, AI Cockpit's folder, and Claude Code's settings.
        public var own: String, cockpit: String, settings: String
        /// What the Claude app notes about each session.
        public var records: String
        public init(env: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()) {
            claude = (env["CLAUDE_CONFIG_DIR"] ?? home + "/.claude") + "/projects"
            codex = (env["CODEX_HOME"] ?? home + "/.codex") + "/sessions"
            own = env["BLOBKIN_HOME"] ?? home + "/Library/Application Support/Blobkin"
            cockpit = env["COCKPIT_HOME"] ?? home + "/.ai-cockpit"
            settings = (env["CLAUDE_CONFIG_DIR"] ?? home + "/.claude") + "/settings.json"
            records = env["CLAUDE_APP_RECORDS"] ?? home + "/Library/Application Support/Claude/claude-code-sessions"
        }
        public var watched: [String] { [claude, codex, records] + [own, cockpit].flatMap { [Notes(folder: $0).events, Notes(folder: $0).limits] } }
        /// AI Cockpit's helper is at work here, so Blobkin hears questions without its own.
        public var hasCockpit: Bool { FileManager.default.fileExists(atPath: Notes(folder: cockpit).events) }
    }

    private let claude: ClaudeLogs, codex: CodexLogs, faraway: Faraway, tracker = Tracker(), events = Tail(), places: Places, eventFolder: String

    public init(_ places: Places = Places()) {
        self.places = places
        // Never both: the same question noted twice would count as two.
        eventFolder = Notes(folder: Helper(places).isOn ? places.own : places.cockpit).events
        claude = ClaudeLogs(folder: places.claude)
        codex = CodexLogs(folder: places.codex)
        faraway = Faraway(folder: places.records)
    }

    public func collect(now: Millis = Date().timeIntervalSince1970 * 1000) -> Snapshot {
        // Three weeks are enough for the week view and for learning how fast limits fill.
        let since = Date(timeIntervalSince1970: (now - 22 * day) / 1000)
        claude.scan(since: since)
        codex.scan(since: since)
        faraway.scan(since: Date(timeIntervalSince1970: (now - 12 * hour) / 1000))
        for f in logFiles(in: eventFolder) { events.read(f.path, size: f.size) { if let e = parse($0) { tracker.apply(e) } } }
        for (id, s) in claude.logs where s.stopped { tracker.interrupted(id, at: s.last) }

        let known = tracker.known
        var sessions = tracker.list(now: now).map { s in var s = s; s.place = claude.logs[s.id]?.place; return s }
        sessions += claude.sessions(now: now).filter { !known.contains($0.id) } + codex.sessions(now: now)
        for i in sessions.indices where sessions[i].provider == .claude {
            sessions[i].title = claude.title(sessions[i].id)
            // Answers and subagents are only in the logs, so those count as signs of life, too.
            if let l = claude.logs[sessions[i].id] { sessions[i].last = max(sessions[i].last, l.last, l.stirred) }
        }
        // A session that also has a log here moved to the other computer, or that computer is this Mac. The newer one is right.
        for s in faraway.sessions(now: now) {
            if let i = sessions.firstIndex(where: { $0.id == s.id }) { if sessions[i].last < s.since { sessions[i] = s } } else { sessions.append(s) }
        }
        let order: [Session.State: Int] = [.needs: 0, .working: 1, .finished: 2, .idle: 3]
        sessions.sort { (order[$0.state]!, -$0.since, $0.id) < (order[$1.state]!, -$1.since, $1.id) }

        let starts = (0...6).reversed().map { startOfDay(now, back: $0) }
        var week = starts.map { DayTokens(start: $0, claude: 0, codex: 0) }, projects: [String: Double] = [:], active = Set<Provider>()
        func add(_ u: Use) {
            if u.t > now - day { active.insert(u.provider) }
            guard let i = starts.lastIndex(where: { u.t >= $0 }) else { return }
            if u.provider == .claude { week[i].claude += u.output } else { week[i].codex += u.output }
            projects[u.project, default: 0] += u.output
        }
        claude.uses.values.forEach(add)
        codex.uses.forEach(add)

        let spend = claude.uses.values.map { Spend(t: $0.t, cost: $0.cost) }
        let read = [places.own, places.cockpit].flatMap { readings(in: Notes(folder: $0).limits) }
        let merged = mergeLimits(read) { t in spend.contains { $0.t > t } }
        return Snapshot(
            at: now, sessions: sessions, limits: estimate(merged, read, spend, now: now) + codex.currentLimits(), week: week,
            projects: projects.map { ProjectTokens(name: $0.key, output: $0.value) }.filter { $0.output > 0 }
                .sorted { ($0.output, $1.name) > ($1.output, $0.name) }.prefix(4).map { $0 },
            active: [.claude, .codex].filter(active.contains))
    }
}
