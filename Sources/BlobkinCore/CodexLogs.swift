import Foundation
import BlobkinNotes

final class CodexLogs {
    struct File {
        var id: String, project = "Unknown", model = "codex", total: JSON? = nil, last: Millis, since: Millis
        var state = Session.State.idle, place: Session.Place? = nil, took: Millis? = nil
    }
    private(set) var uses: [Use] = []
    private(set) var limits: [Limit] = []
    private var files: [String: File] = [:], seen = Set<String>(), limitsAt = 0.0
    private let tail = Tail(), folder: String

    init(folder: String) { self.folder = folder }

    func scan(since: Date) {
        for f in logFiles(in: folder, since: since) { tail.read(f.path, size: f.size) { line($0, file: f.path) } }
    }

    func line(_ raw: UnsafeRawBufferPointer, file: String) {
        guard contains(raw, "\"type\":\"token_count\"") || contains(raw, "\"type\":\"task_started\"") || contains(raw, "\"type\":\"task_complete\"")
            || contains(raw, "\"type\":\"turn_aborted\"") || contains(raw, "\"type\":\"turn_context\"") || contains(raw, "\"type\":\"session_meta\"") else { return }
        autoreleasepool {
            guard let d = parse(raw), let p = d.object("payload"), let t = millis(d["timestamp"]) else { return }
            var f = files[file] ?? File(id: file, last: t, since: t)
            defer { files[file] = f }
            f.last = max(f.last, t)
            switch (d.text("type"), p.text("type")) {
            case ("session_meta", _):
                guard f.id == file else { return }
                f.id = p.text("id") ?? file
                f.project = projectName(p.text("cwd"))
                f.place = p.text("originator")?.contains("Desktop") == true ? .codexApp : .terminal
            case ("turn_context", _): f.model = p.text("model") ?? f.model
            case (_, "task_started"): f.state = .working; f.since = t
            case (_, "task_complete"): f.took = f.state == .working ? t - f.since : nil; f.state = .finished; f.since = t
            case (_, "turn_aborted"): f.state = .idle; f.since = t
            case (_, "token_count"): count(p, t, &f)
            default: break
            }
        }
    }

    private func count(_ p: JSON, _ t: Millis, _ f: inout File) {
        let windows = ["primary", "secondary"].compactMap { p.object("rate_limits")?.object($0) }.filter { $0.number("resets_at") > 0 }
        if !windows.isEmpty, t >= limitsAt {
            limitsAt = t
            limits = windows.map {
                let minutes = $0.number("window_minutes")
                let label = abs(minutes - 10080) < 60 ? "Week" : minutes < 1440 ? "\(Int((minutes / 60).rounded())) hours" : "\(Int((minutes / 1440).rounded())) days"
                return Limit(provider: .codex, label: label, used: $0.number("used_percent"), resetsAt: $0.number("resets_at") * 1000, window: minutes * minute, at: t)
            }
        }
        guard let info = p.object("info"), let total = info.object("total_token_usage") else { return }
        let last = info.object("last_token_usage") ?? [:], before = f.total
        f.total = total
        // Repeated, or copied from a forked session.
        let key = ["input_tokens", "cached_input_tokens", "output_tokens"].map { String(total.number($0)) }.joined(separator: ":")
        guard seen.insert(key).inserted else { return }
        // Totals are cumulative, so use the difference. After a restart, use the last reply.
        var output = last.number("output_tokens")
        if let before, total.number("total_tokens") >= before.number("total_tokens") { output = total.number("output_tokens") - before.number("output_tokens") }
        uses.append(Use(t: t, session: f.id, provider: .codex, model: f.model, project: f.project, output: output, cost: 0))
    }

    func currentLimits() -> [Limit] {
        limits.map { l in var l = l; l.usedSince = uses.contains { $0.t > l.at + 5000 }; return l }
    }

    func sessions(now: Millis) -> [Session] {
        files.values.filter { $0.state != .idle && now - $0.last < ($0.state == .working ? 0.5 : 8) * hour }.map {
            Session(id: $0.id, provider: .codex, project: $0.project, state: $0.state,
                    detail: $0.state == .finished ? "Finished" : "Working", since: $0.since, last: $0.last, place: $0.place, took: $0.state == .finished ? $0.took : nil)
        }
    }
}
