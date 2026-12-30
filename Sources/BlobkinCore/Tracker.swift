import Foundation

/// Follows sessions through the small events the Claude Code helper writes down.
final class Tracker {
    private struct Entry { var session: Session; var pending: String?; var asked: Millis? }
    private var entries: [String: Entry] = [:]

    private static let tools = [
        "Bash": "Running commands", "Edit": "Editing files", "Write": "Editing files", "NotebookEdit": "Editing files",
        "Read": "Reading files", "Grep": "Searching", "Glob": "Searching", "WebSearch": "Searching the web", "WebFetch": "Reading the web",
        "Agent": "Using a subagent", "Task": "Using a subagent",
    ]
    private static let asks = ["AskUserQuestion": "Has a question for you", "ExitPlanMode": "Wants you to approve a plan"]

    var known: Set<String> { Set(entries.keys) }

    func apply(_ e: JSON) {
        guard let id = e.text("s"), let event = e.text("e"), e.number("t") > 0 else { return }
        let t = e.number("t"), tool = e.text("tool")
        if event == "SessionEnd" { entries[id] = nil; return }
        var entry = entries[id] ?? Entry(session: Session(id: id, provider: .claude, project: e.text("p") ?? "Unknown", state: .idle, detail: "Open", since: t, last: t))
        defer { entries[id] = entry }
        entry.session.last = max(entry.session.last, t)
        func set(_ state: Session.State, _ detail: String, pending: String? = nil, limit: Bool = false) {
            if entry.session.state != state || state == .needs { entry.session.since = t }
            entry.session.state = state; entry.session.detail = detail; entry.session.limitReached = limit; entry.pending = pending
            if state != .finished { entry.session.took = nil }
        }
        let ask = tool.flatMap { Self.asks[$0] }
        switch event {
        case "UserPromptSubmit":
            // More words while it works belong to the same work.
            if entry.asked == nil || entry.session.state != .working { entry.asked = t }
            set(.working, "Thinking")
        case "PreToolUse": if let ask { set(.needs, ask, pending: tool) }
        case "PermissionRequest": set(.needs, ask ?? (tool == "Bash" ? "Wants to run a command" : tool?.hasPrefix("mcp__") == true ? "Wants to use a connector" : "Asks for permission"), pending: tool)
        case "PostToolUse", "PostToolUseFailure":
            // Another tool finishing in parallel does not answer the pending question.
            if entry.session.state == .needs, let p = entry.pending, p != tool { return }
            set(.working, tool.flatMap { Self.tools[$0] } ?? (tool?.hasPrefix("mcp__") == true ? "Using a connector" : "Working"))
        case "Notification":
            if let n = e.text("nt"), n == "elicitation_dialog" || n == "elicitation_url_dialog" { set(.needs, "A connector needs your input") }
        case "Stop":
            set(.finished, "Finished")
            if let a = entry.asked { entry.session.took = t - a; entry.asked = nil }
        case "StopFailure":
            let limit = e.text("err") == "rate_limit"
            set(.needs, limit ? "Out of cookies" : "Stopped by an error", limit: limit)
        default: break
        }
    }

    /// Claude Code reports nothing when the user interrupts, so that comes from the logs.
    func interrupted(_ id: String, at t: Millis) {
        guard var e = entries[id], e.session.state != .idle, t >= e.session.last - 2000 else { return }
        e.session.state = .idle; e.session.detail = "Interrupted"; e.session.since = t; e.session.limitReached = false; e.session.took = nil; e.pending = nil; e.asked = nil
        entries[id] = e
    }

    func list(now: Millis) -> [Session] {
        entries.values.map { e in var s = e.session; s.began = e.asked; return s }.filter { now - $0.last < ($0.state == .working ? 2 : 12) * hour }
    }
}
