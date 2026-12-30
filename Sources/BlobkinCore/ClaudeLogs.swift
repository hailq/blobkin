import Foundation
import BlobkinNotes

/// Reads Claude Code's own logs. Only names, times and token counts are kept.
final class ClaudeLogs {
    struct Log { var project: String; var last = 0.0; var turnStart: Millis; var done = false; var stopped = false; var place: Session.Place?; var stirred = 0.0 }
    private(set) var uses: [String: Use] = [:]
    private(set) var logs: [String: Log] = [:]
    private var projects: [String: String] = [:], titles: [String: (text: String, custom: Bool)] = [:]
    private let tail = Tail(), folder: String

    init(folder: String) { self.folder = folder }

    func scan(since: Date) {
        for f in logFiles(in: folder, since: since) { tail.read(f.path, size: f.size) { line($0, file: f.path) } }
    }

    func line(_ raw: UnsafeRawBufferPointer, file: String) {
        if raw.count < 2000, contains(raw, "itle\""), let d = parse(raw), let id = d.text("sessionId") {
            // A name the user typed wins over a generated one.
            if let t = d.text("customTitle"), !t.isEmpty { titles[id] = (t, true) }
            else if let t = d.text("aiTitle"), !t.isEmpty, titles[id]?.custom != true { titles[id] = (t, false) }
        }
        guard contains(raw, "\"type\":\"assistant\"") || contains(raw, "\"type\":\"user\"") else { return }
        autoreleasepool {
            guard let d = parse(raw), let type = d.text("type"), type == "assistant" || type == "user",
                  let id = d.text("sessionId"), let t = millis(d["timestamp"]) else { return }
            if projects[file] == nil, let cwd = d.text("cwd") { projects[file] = projectName(cwd) }
            let project = projects[file] ?? "Unknown"
            let m = d.object("message") ?? [:], model = m.text("model") ?? ""
            if type == "assistant", let u = m.object("usage"), let reply = m.text("id"), model != "<synthetic>" {
                // One reply is logged several times. Count it once and keep the largest output figure.
                var use = uses[reply] ?? Use(t: t, session: id, provider: .claude, model: model, project: project, output: 0, cost: 0)
                use.output = max(use.output, u.number("output_tokens"))
                use.cost = max(use.cost, weigh(model, u))
                uses[reply] = use
            }
            if d["isSidechain"] as? Bool == true { logs[id]?.stirred = t } // a busy subagent is a sign of life
            if d["isSidechain"] as? Bool == true || d["isMeta"] as? Bool == true { return }
            var s = logs[id] ?? Log(project: project, turnStart: t)
            if t < s.last { return }
            if s.done || s.stopped { s.turnStart = t }
            s.last = t
            s.stopped = type == "user" && contains(raw, "\"text\":\"[Request interrupted by user")
            s.done = type == "assistant" && (m.text("stop_reason") == "end_turn" || model == "<synthetic>")
            if let e = d.text("entrypoint") { s.place = e == "claude-desktop" ? .claudeApp : e == "cli" ? .terminal : nil }
            logs[id] = s
        }
    }

    func title(_ id: String) -> String? { titles[id]?.text }

    /// Best guess from logs, for sessions the helper has not reported.
    func sessions(now: Millis) -> [Session] {
        logs.compactMap { id, s in
            let quiet = now - s.last
            if quiet > 8 * hour || s.stopped || (!s.done && quiet > 30 * minute) { return nil }
            var out = Session(id: id, provider: .claude, project: s.project, state: s.done ? .finished : .working,
                              detail: s.done ? "Finished" : "Working", since: s.done ? s.last : s.turnStart, last: s.last, place: s.place, took: s.done ? s.last - s.turnStart : nil)
            out.began = s.turnStart
            return out
        }
    }
}

/// Anthropic's list prices in USD per million tokens: input, cache read, output (December 2026).
/// Only used to weigh tokens against each other when estimating limits. It is not a bill.
private let prices: [([String], Double, Double, Double)] = [
    (["fable-5-2", "fable-5-3", "fable-5-4", "mythos-5-2", "mythos-5-3", "mythos-5-4"], 8, 0.2, 40),
    (["fable-5-1", "mythos-5-1"], 10, 0.25, 50), (["fable", "mythos"], 10, 1, 50),
    (["opus-5-5", "opus-5-6", "opus-5-7", "opus-5-8", "opus-5-9"], 4, 0.2, 20), (["opus"], 5, 0.5, 25),
    (["sonnet-5-5", "sonnet-5-6", "sonnet-5-7", "sonnet-5-8", "sonnet-5-9"], 2, 0.1, 10), (["sonnet-5"], 2, 0.2, 10), (["sonnet"], 3, 0.3, 15),
    (["haiku-5"], 0.1, 0.01, 0.5), (["haiku"], 1, 0.1, 5),
]

func weigh(_ model: String, _ u: JSON) -> Double {
    let p = prices.first { $0.0.contains { model.contains($0) } } ?? ([], 4, 0.2, 20)
    let fresh = u.number("input_tokens"), cached = u.number("cache_read_input_tokens"), write = u.number("cache_creation_input_tokens")
    let long = min(write, u.object("cache_creation")?.number("ephemeral_1h_input_tokens") ?? 0)
    var k: Double = u.text("speed") == "fast" ? 2 : 1
    if model.contains("haiku-5"), fresh + cached + write > 100_000 { k *= 5 }
    let input = fresh * p.1 + (write - long) * p.1 * 1.25 + long * p.1 * 2
    return k * (input + cached * p.2 + u.number("output_tokens") * p.3) / 1e6
}
