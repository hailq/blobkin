import XCTest
@testable import PipCore

final class PipCoreTests: XCTestCase {
    var home: URL!
    let t0 = 1_798_000_000_000.0 // a fixed moment, so nothing depends on the clock

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for d in ["claude/projects/a", "codex/sessions", "helper/events", "helper/status"] {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(d), withIntermediateDirectories: true)
        }
    }
    override func tearDown() { try? FileManager.default.removeItem(at: home) }

    func engine() -> Engine {
        Engine(.init(env: ["CLAUDE_CONFIG_DIR": home.path + "/claude", "CODEX_HOME": home.path + "/codex", "COCKPIT_HOME": home.path + "/helper"]))
    }
    func stamp(_ t: Millis) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date(timeIntervalSince1970: t / 1000))
    }
    func append(_ path: String, _ lines: [Any], raw: String = "") throws {
        let url = home.appendingPathComponent(path)
        let text = try lines.map { String(data: try JSONSerialization.data(withJSONObject: $0, options: .withoutEscapingSlashes), encoding: .utf8)! + "\n" }.joined() + raw
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (old + text).write(to: url, atomically: false, encoding: .utf8)
    }
    func reply(_ t: Millis, id: String, output: Int, stop: String? = nil, session: String = "s1") -> JSON {
        ["type": "assistant", "sessionId": session, "timestamp": stamp(t), "cwd": "/x/storefront", "entrypoint": "claude-desktop",
         "message": ["id": id, "model": "claude-opus-5-6", "stop_reason": stop as Any? ?? NSNull(), "usage": ["output_tokens": output, "input_tokens": 1000]]]
    }
    func event(_ t: Millis, _ e: String, _ more: JSON = [:]) -> JSON { ["t": t, "e": e, "s": "s1", "p": "storefront"].merging(more) { $1 } }
    func limit(_ used: Double, _ p: Provider = .claude, resets: Millis? = nil) -> Limit {
        Limit(provider: p, label: "5 hours", used: used, resetsAt: resets ?? t0 + hour, window: 5 * hour, at: t0)
    }
    func snapshot(_ states: [Session.State] = [], _ limits: [Limit] = [], since: Millis? = nil) -> Snapshot {
        Snapshot(at: t0, sessions: states.enumerated().map { Session(id: "\($0)", provider: .claude, project: "p", state: $1, detail: "", since: since ?? t0, last: t0) },
                 limits: limits, week: [], projects: [], active: Array(Set(limits.map(\.provider))))
    }

    func testTimestampAndNames() {
        XCTAssertEqual(millis("2026-12-23T08:25:58.123Z"), 1_798_014_358_123)
        XCTAssertEqual(millis("2026-12-23T08:25:58Z"), 1_798_014_358_000)
        XCTAssertNil(millis("yesterday"))
        XCTAssertEqual(projectName("/Users/me/code/shop/.claude/worktrees/x"), "shop")
        XCTAssertEqual(projectName("/a/scratch-workspaces/1/scratch-2026-12-22-bc7b71/sub"), "No folder (7b71)")
        XCTAssertEqual(projectName(nil), "Unknown")
    }

    func testRepliesCountOnceAndHalfLinesWait() throws {
        let e = engine(), log = "claude/projects/a/s1.jsonl"
        let half = String(data: try JSONSerialization.data(withJSONObject: reply(t0, id: "m2", output: 7)), encoding: .utf8)!
        try append(log, [reply(t0, id: "m1", output: 10), reply(t0 + 1, id: "m1", output: 50)], raw: String(half.prefix(60)))
        XCTAssertEqual(e.collect(now: t0 + 1000).week.last?.claude, 50)
        try append(log, [], raw: String(half.dropFirst(60)) + "\n")
        XCTAssertEqual(e.collect(now: t0 + 2000).week.last?.claude, 57)
    }

    func testSessionFromLogsAndInterrupt() throws {
        let e = engine(), log = "claude/projects/a/s1.jsonl"
        try append(log, [reply(t0, id: "m1", output: 1)])
        var s = e.collect(now: t0 + 1000).sessions
        XCTAssertEqual(s.first?.state, .working); XCTAssertEqual(s.first?.project, "storefront"); XCTAssertEqual(s.first?.place, .claudeApp)
        try append(log, [reply(t0 + 5000, id: "m2", output: 1, stop: "end_turn")])
        s = e.collect(now: t0 + 6000).sessions
        XCTAssertEqual(s.first?.state, .finished)
        try append(log, [["type": "user", "sessionId": "s1", "timestamp": stamp(t0 + 9000), "message": ["content": [["type": "text", "text": "[Request interrupted by user]"]]]]])
        XCTAssertTrue(e.collect(now: t0 + 9500).sessions.isEmpty)
    }

    func testTitles() throws {
        let e = engine(), log = "claude/projects/a/s1.jsonl"
        try append(log, [reply(t0, id: "m1", output: 1)])
        XCTAssertEqual(e.collect(now: t0 + 1).sessions[0].name, "storefront")
        try append(log, [["type": "ai-title", "sessionId": "s1", "aiTitle": "Fix the cart"]])
        XCTAssertEqual(e.collect(now: t0 + 1).sessions[0].name, "Fix the cart")
        try append(log, [["type": "custom-title", "sessionId": "s1", "customTitle": "Cart"], ["type": "ai-title", "sessionId": "s1", "aiTitle": "Other"]])
        XCTAssertEqual(e.collect(now: t0 + 1).sessions[0].name, "Cart")
    }

    func testEventsAskAndAnswer() throws {
        let e = engine(), f = "helper/events/a.jsonl"
        try append(f, [event(t0, "UserPromptSubmit"), event(t0 + 1, "PermissionRequest", ["tool": "Bash"])])
        var s = e.collect(now: t0 + 10).sessions[0]
        XCTAssertEqual(s.state, .needs); XCTAssertEqual(s.detail, "Wants to run a command")
        try append(f, [event(t0 + 20, "PostToolUse", ["tool": "Read"])]) // a parallel tool is not the answer
        XCTAssertEqual(e.collect(now: t0 + 30).sessions[0].state, .needs)
        try append(f, [event(t0 + 40, "PostToolUse", ["tool": "Bash"])])
        s = e.collect(now: t0 + 50).sessions[0]
        XCTAssertEqual(s.state, .working)
        try append(f, [event(t0 + 60, "StopFailure", ["err": "rate_limit"])])
        XCTAssertTrue(e.collect(now: t0 + 70).sessions[0].limitReached)
        try append(f, [event(t0 + 80, "SessionEnd")])
        XCTAssertTrue(e.collect(now: t0 + 90).sessions.isEmpty)
    }

    func testCodexCountsDifferencesAndLimits() throws {
        let e = engine()
        func count(_ t: Millis, _ output: Int) -> JSON {
            ["timestamp": stamp(t), "type": "event_msg", "payload": ["type": "token_count",
              "rate_limits": ["primary": ["used_percent": 30, "window_minutes": 300, "resets_at": (t0 + hour) / 1000]],
              "info": ["total_token_usage": ["input_tokens": output * 2, "cached_input_tokens": 0, "output_tokens": output, "total_tokens": output * 3],
                       "last_token_usage": ["output_tokens": output]]]]
        }
        try append("codex/sessions/r.jsonl", [
            ["timestamp": stamp(t0), "type": "session_meta", "payload": ["id": "c1", "cwd": "/x/docs", "originator": "Codex Desktop"]],
            ["timestamp": stamp(t0), "type": "event_msg", "payload": ["type": "task_started"]],
            count(t0 + 1, 10), count(t0 + 2, 10), count(t0 + 3, 25)])
        let s = e.collect(now: t0 + 1000)
        XCTAssertEqual(s.week.last?.codex, 25)
        XCTAssertEqual(s.sessions.first?.place, .codexApp); XCTAssertEqual(s.sessions.first?.project, "docs")
        XCTAssertEqual(s.limits, [Limit(provider: .codex, label: "5 hours", used: 30, resetsAt: t0 + hour, window: 5 * hour, at: t0 + 3)])
        XCTAssertEqual(s.active, [.codex])
    }

    func testLimitsMergeAndEstimate() {
        let end = t0 + hour
        let r = [Reading(t: t0, windows: ["five_hour": (20, end)]), Reading(t: t0 + 9000, windows: ["five_hour": (12, end)])]
        let uses = [Spend(t: t0 - minute, cost: 2), Spend(t: t0 + 10 * minute, cost: 1)]
        let merged = mergeLimits(r) { t in uses.contains { $0.t > t } }
        XCTAssertEqual(merged[0].used, 20); XCTAssertTrue(merged[0].usedSince)
        let g = estimate(merged, r, uses, now: t0 + 20 * minute)[0]
        XCTAssertEqual(g.used, 30, accuracy: 0.001); XCTAssertTrue(g.estimated)
        let after = estimate(merged, r, uses, now: end + minute)[0] // nothing used since the reset
        XCTAssertEqual(after.used, 0)
        let huge = estimate(merged, r, uses + [Spend(t: t0 + 11 * minute, cost: 500)], now: t0 + 20 * minute)[0]
        XCTAssertEqual(huge.used, 99) // a guess never says empty
    }

    func testJarShowsTheMovingLimit() {
        func week(_ used: Double) -> Limit { Limit(provider: .claude, label: "Week", used: used, resetsAt: t0 + 3 * day, window: 7 * day, at: t0) }
        XCTAssertEqual(snapshot([], [limit(6), week(60)]).jar(.claude, at: t0)?.label, "5 hours")
        XCTAssertEqual(snapshot([], [limit(6), week(100)]).jar(.claude, at: t0)?.label, "Week")
        XCTAssertEqual(snapshot([], [limit(100), week(60)]).jar(.claude, at: t0)?.left(at: t0), 0)
        XCTAssertEqual(snapshot([], [limit(100), week(60)]).jar(.claude, at: t0 + 2 * hour)?.left(at: t0 + 2 * hour), 100)
        XCTAssertNil(snapshot().jar(.codex, at: t0))
    }

    func testMoods() {
        XCTAssertEqual(Mood(snapshot(), now: t0), .happy)
        XCTAssertEqual(Mood(snapshot([.working], [limit(40)]), now: t0), .focus)
        XCTAssertEqual(Mood(snapshot([.working], [limit(85)]), now: t0), .hungry)
        XCTAssertEqual(Mood(snapshot([.working, .needs], [limit(100)]), now: t0), .wave)
        XCTAssertEqual(Mood(snapshot([], [limit(100)]), now: t0), .nap)
        XCTAssertEqual(Mood(snapshot([], [limit(100)]), now: t0 + 2 * hour), .happy) // refilled
        XCTAssertEqual(Mood(snapshot([], [limit(100), limit(10, .codex)]), now: t0), .hungry) // one of two still has some
        XCTAssertEqual(Mood(snapshot([.finished]), now: t0 + minute), .cheer)
        XCTAssertEqual(Mood(snapshot([.finished]), now: t0 + hour), .happy)
    }
}
