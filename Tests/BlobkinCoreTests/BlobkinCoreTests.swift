import XCTest
@testable import BlobkinCore
import BlobkinNotes

final class BlobkinCoreTests: XCTestCase {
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
        Engine(.init(env: ["CLAUDE_CONFIG_DIR": home.path + "/claude", "CODEX_HOME": home.path + "/codex", "CLAUDE_APP_RECORDS": home.path + "/records", "COCKPIT_HOME": home.path + "/helper", "BLOBKIN_HOME": home.path + "/own"]))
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

    // MARK: The helper

    var settings: URL { home.appendingPathComponent("claude/settings.json") }
    var helper: Helper { Helper(.init(env: ["CLAUDE_CONFIG_DIR": home.path + "/claude", "BLOBKIN_HOME": home.path + "/it's own", "CLAUDE_APP_RECORDS": home.path + "/records", "COCKPIT_HOME": home.path + "/helper"])) }
    /// The real program, built next to the tests.
    var program: String { Bundle(for: Self.self).bundleURL.deletingLastPathComponent().path + "/blobkin-helper" }
    func text() throws -> String { try String(contentsOf: settings, encoding: .utf8) }
    func commands(_ event: String) throws -> [String] {
        let s = try JSONSerialization.jsonObject(with: Data(contentsOf: settings)) as! JSON
        if event == "statusLine" { return [s.object("statusLine")?.text("command")].compactMap { $0 } }
        return (s.object("hooks")?[event] as? [JSON] ?? []).flatMap { ($0["hooks"] as! [JSON]).compactMap { $0.text("command") } }
    }
    func run(_ command: String, _ input: String) throws -> (Int32, String) {
        let p = Process(), i = Pipe(), o = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", command]; p.standardInput = i; p.standardOutput = o; p.standardError = o
        try p.run(); i.fileHandleForWriting.write(Data(input.utf8)); try i.fileHandleForWriting.close()
        let out = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return (p.terminationStatus, String(data: out, encoding: .utf8)!)
    }

    func testHelperLeavesNoTrace() throws {
        let mine = """
        {
          "zebra": 1,
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "say 'done' && echo ü"
                  }
                ]
              }
            ],
            "PreCompact": []
          },
          "statusLine": {
            "type": "command",
            "command": "cat | wc -c; echo hi # note",
            "padding": 2
          },
          "apple": 1.5
        }

        """
        for start in [mine, mine.replacingOccurrences(of: "  ", with: "\t"), "{}", "{\n  \"model\": \"opus\"\n}"] {
            try start.write(to: settings, atomically: true, encoding: .utf8)
            XCTAssertEqual(chmod(settings.path, 0o640), 0)
            XCTAssertFalse(helper.isOn)
            try helper.add(from: program)
            XCTAssertTrue(helper.isOn); XCTAssertFalse(helper.heard)
            let once = try text()
            try helper.add(from: program)
            XCTAssertEqual(try text(), once, "adding twice changes nothing")
            try helper.remove()
            XCTAssertEqual(try text(), start)
            XCTAssertFalse(helper.isOn)
            XCTAssertFalse(FileManager.default.fileExists(atPath: home.path + "/it's own"))
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: settings.path)[.posixPermissions] as? Int, 0o640)
        }
    }

    func testHelperRefusesWhatItDoesNotUnderstand() throws {
        for odd in ["{ // a comment\n}", "[]", #"{"hooks": []}"#, #"{"hooks": {"Stop": "x"}}"#] {
            try odd.write(to: settings, atomically: true, encoding: .utf8)
            XCTAssertThrowsError(try helper.add(from: program))
            XCTAssertEqual(try text(), odd)
            XCTAssertFalse(FileManager.default.fileExists(atPath: home.path + "/it's own"))
        }
        try "{}".write(to: settings, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try helper.add(from: "/nowhere"))
        XCTAssertEqual(try text(), "{}")
    }

    func testHelperFollowsLinksAndNewFiles() throws {
        try helper.add(from: program) // no settings file yet
        XCTAssertTrue(helper.isOn)
        let real = home.appendingPathComponent("dotfiles.json")
        try FileManager.default.moveItem(at: settings, to: real)
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: real)
        try helper.remove()
        XCTAssertEqual(try String(contentsOf: real, encoding: .utf8), "{}\n")
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path))
    }

    func testHelperWritesOnlyNamesAndStates() throws {
        try #"{"statusLine": {"type": "command", "command": "cat | wc -c | tr -d ' '; echo mine # note"}}"#.write(to: settings, atomically: true, encoding: .utf8)
        try helper.add(from: program)
        let input = #"{"hook_event_name":"PermissionRequest","session_id":"s9","cwd":"/secret/place/shop","tool_name":"Bash","tool_input":{"command":"private words"},"prompt":"private words"}"#
        let hook = try commands("PermissionRequest")[0]
        var r = try run(hook, input)
        XCTAssertEqual(r.0, 0); XCTAssertEqual(r.1, "")
        let folder = Notes(folder: home.path + "/it's own"), files = try FileManager.default.contentsOfDirectory(atPath: folder.events)
        let note = try String(contentsOfFile: folder.events + "/" + files[0], encoding: .utf8)
        XCTAssertFalse(note.contains("private")); XCTAssertFalse(note.contains("secret")); XCTAssertTrue(helper.heard)
        let places = Engine.Places(env: ["CLAUDE_CONFIG_DIR": home.path + "/claude", "CODEX_HOME": home.path + "/codex", "BLOBKIN_HOME": home.path + "/it's own", "CLAUDE_APP_RECORDS": home.path + "/records", "COCKPIT_HOME": home.path + "/helper"])
        let e = Engine(places)
        XCTAssertEqual(e.collect().sessions.map(\.detail), ["Wants to run a command"]); XCTAssertEqual(e.collect().sessions[0].project, "shop")

        let line = #"{"session_id":"s9","model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":5},"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":4000000000}}}"#
        r = try run(commands("statusLine")[0], line)
        XCTAssertEqual(r.1, "\(line.utf8.count)\nmine\n", "their own line gets the same input and shows the same text")
        XCTAssertEqual(e.collect().limits.first?.used, 42)

        // Rubbish in, or the helper gone: still quiet, and their line still works.
        r = try run(hook, "not json"); XCTAssertEqual(r.0, 0); XCTAssertEqual(r.1, "")
        try FileManager.default.removeItem(atPath: folder.folder)
        r = try run(hook, input); XCTAssertEqual(r.0, 0); XCTAssertEqual(r.1, "")
        XCTAssertEqual(try run(commands("statusLine")[0], line).1, "\(line.utf8.count)\nmine\n")
    }

    func testHelperLeavesAICockpitAlone() throws {
        let c = #""/opt/node" "/Users/me/.ai-cockpit/bin/statusline.mjs""#
        try JSONSerialization.data(withJSONObject: ["statusLine": ["type": "command", "command": c]]).write(to: settings)
        try helper.add(from: program)
        XCTAssertEqual(try commands("statusLine"), [c])
    }

    func testStatusLineAndOldNotes() throws {
        let n = Notes(folder: home.path + "/own"), now = Date(timeIntervalSince1970: t0 / 1000)
        func line(_ api: Int) -> Data { Data(#"{"session_id":"a/../s1","model":{"display_name":"Opus"},"context_window":{"used_percentage":12.4},"cost":{"total_api_duration_ms":\#(api)},"rate_limits":{"five_hour":{"used_percentage":6}}}"#.utf8) }
        XCTAssertEqual(n.status(line(1), now: now), "Opus · context 12% · 5h 6%")
        n.status(line(1), now: now + 60)
        XCTAssertEqual(readings(in: n.limits).map(\.t), [t0], "a redraw is not a new reading")
        n.status(line(2), now: now + 60)
        XCTAssertEqual(readings(in: n.limits).map(\.t), [t0 + 60_000])
        let e = Data(#"{"hook_event_name":"Stop","session_id":"s1"}"#.utf8)
        n.event(e, projectFolder: nil, now: now)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: n.events + "/" + FileManager.default.contentsOfDirectory(atPath: n.events)[0])
        n.event(e, projectFolder: nil, now: now + 5 * 86_400)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: n.events).count, 1)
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

    func testWeather() {
        let found = OpenMeteo.cities(Data(#"{"results":[{"name":"London","latitude":51.50853,"longitude":-0.12574,"country":"United Kingdom","admin1":"England"},{"name":"Singapore","latitude":1.29,"longitude":103.85,"country":"Singapore"},{"name":"Singapore","latitude":1.3,"longitude":103.8,"country":"Singapore"}]}"#.utf8))
        XCTAssertEqual(found, [City(name: "London", region: "England, United Kingdom", lat: 51.51, lon: -0.13), City(name: "Singapore", region: "", lat: 1.29, lon: 103.85)])
        XCTAssertEqual(OpenMeteo.cities(Data(#"{"generationtime_ms":0.1}"#.utf8)), [])
        XCTAssertNil(OpenMeteo.cities(Data("<html>".utf8)))
        XCTAssertEqual(OpenMeteo.searchURL("São Paulo & co").query(percentEncoded: true)?.contains("name=S%C3%A3o%20Paulo%20%26%20co"), true)
        let at = Date(timeIntervalSince1970: 0)
        let w = OpenMeteo.weather(Data(#"{"current":{"temperature_2m":11.3,"weather_code":61,"is_day":0}}"#.utf8), at: at)
        XCTAssertEqual(w, Weather(kind: .rain, celsius: 11.3, day: false, at: at, strength: 0.3))
        XCTAssertEqual(w?.words(fahrenheit: false), "11°, bring an umbrella"); XCTAssertEqual(w?.words(fahrenheit: true), "52°, bring an umbrella")
        let full = OpenMeteo.weather(Data(#"{"current":{"temperature_2m":20.4,"apparent_temperature":21.3,"weather_code":3,"is_day":1},"daily":{"temperature_2m_max":[20.5],"temperature_2m_min":[15.1],"precipitation_probability_max":[4]}}"#.utf8), at: at)
        XCTAssertEqual(full?.more(fahrenheit: false), "Feels like 21°, today 15° to 21°, rain 4%"); XCTAssertEqual(w?.more(fahrenheit: false), "")
        XCTAssertEqual(OpenMeteo.air(Data(#"{"current":{"us_aqi":96}}"#.utf8), at: at), Air(aqi: 96, at: at))
        XCTAssertNil(OpenMeteo.air(Data(#"{"current":{"us_aqi":null}}"#.utf8), at: at))
        XCTAssertEqual([0, 50, 51, 100, 101, 150, 151, 200, 201, 300, 301, 500].map { Air(aqi: $0, at: at).level.rawValue }, [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5])
        XCTAssertEqual(Weather(kind: .sun, celsius: 30, day: true, at: at, air: Air(aqi: 151, at: at)).words(fahrenheit: false), "30°, wear a mask")
        XCTAssertNil(OpenMeteo.weather(Data(#"{"error":true}"#.utf8), at: at))
        XCTAssertEqual([0, 3, 45, 65, 75, 82, 86, 95].map(OpenMeteo.kind), [.sun, .cloud, .fog, .rain, .snow, .rain, .snow, .storm])
    }

    func testScenery() {
        let at = Date(timeIntervalSince1970: 0)
        let hanoi = OpenMeteo.weather(Data(#"{"current":{"temperature_2m":20.5,"apparent_temperature":21.7,"relative_humidity_2m":72,"weather_code":3,"cloud_cover":100,"wind_speed_10m":4.0,"is_day":1}}"#.utf8), at: at)!
        XCTAssertEqual(hanoi.air(miles: false), "Humidity 72%, wind 4 km/h"); XCTAssertEqual(hanoi.words(fahrenheit: false), "21°, cloudy")
        XCTAssertEqual(Scenery(hanoi).gray, 1); XCTAssertEqual(Scenery(hanoi).mist, 0); XCTAssertEqual(Scenery(hanoi).wind, 0)
        func w(_ k: Weather.Kind, _ feels: Double = 20, humidity: Double = 50, cover: Double? = nil, wind: Double = 5, aqi: Int = 20) -> Weather {
            Weather(kind: k, celsius: feels, day: true, at: at, feels: feels, humidity: humidity, cover: cover, wind: wind, air: Air(aqi: aqi, at: at))
        }
        XCTAssertEqual(Scenery(w(.sun)).gray, 0); XCTAssertEqual(Scenery(w(.cloud)).gray, 1) // no cloud cover reported
        XCTAssertLessThan(Scenery(w(.cloud, cover: 50)).gray, 0.4); XCTAssertGreaterThanOrEqual(Scenery(w(.rain, cover: 20)).gray, 0.8)
        XCTAssertGreaterThan(Scenery(w(.cloud, humidity: 95)).mist, 0.4); XCTAssertEqual(Scenery(w(.fog)).mist, 1)
        XCTAssertEqual(Scenery(w(.sun, 40)).heat, 1); XCTAssertEqual(Scenery(w(.sun, 20)).heat, 0); XCTAssertEqual(Scenery(w(.sun, 20)).cold, 0); XCTAssertEqual(Scenery(w(.sun, -5)).cold, 1)
        XCTAssertEqual(Scenery(w(.sun, aqi: 250)).smog, 1); XCTAssertEqual(Scenery(w(.sun, wind: 60)).wind, 1)
        XCTAssertEqual([w(.fog), w(.cloud, cover: 50), w(.cloud, wind: 40), w(.sun, 36), w(.sun, 2), w(.cloud, humidity: 95), w(.storm), w(.fog, aqi: 170)].map { $0.words(fahrenheit: false).components(separatedBy: ", ")[1] },
                       ["foggy", "partly cloudy", "hold your hat", "very hot", "scarf weather", "gray and damp", "thunderstorm", "wear a mask"])
    }

    func testMoods() {
        XCTAssertEqual(Mood(snapshot(), now: t0), .happy)
        XCTAssertEqual(Mood(snapshot([.working], [limit(40)]), now: t0), .focus)
        XCTAssertEqual(Mood(snapshot([.working], [limit(85)]), now: t0), .hungry)
        XCTAssertEqual(Mood(snapshot([.working, .needs], [limit(100)]), now: t0), .wave)
        XCTAssertEqual(Mood(snapshot([], [limit(100)]), now: t0), .nap)
        XCTAssertEqual(Mood(snapshot([], [limit(100)]), now: t0 + 2 * hour), .happy) // refilled
        XCTAssertEqual(Mood(snapshot([], [limit(100), limit(10, .codex)]), now: t0), .hungry) // one of two still has some
        // A full jar with a week that runs low: not hungry, the week row warns instead. An empty week is empty.
        func week(_ used: Double) -> Limit { Limit(provider: .codex, label: "Week", used: used, resetsAt: t0 + 4 * day, window: 7 * day, at: t0) }
        let refilled = limit(100, .codex, resets: t0 - minute)
        XCTAssertEqual(Mood(snapshot([.working], [limit(2), refilled, week(89)]), now: t0), .focus)
        let empty = snapshot([.working], [limit(2), refilled, week(100)])
        XCTAssertEqual(Mood(empty, now: t0), .hungry); XCTAssertEqual(empty.hungriest(at: t0)?.provider, .codex); XCTAssertEqual(empty.hungriest(at: t0)?.left, 0)
        XCTAssertEqual(Mood(snapshot([.finished]), now: t0 + minute), .cheer)
        // While others work, the cheer is short.
        XCTAssertEqual(Mood(snapshot([.finished, .working]), now: t0 + 19_000), .cheer); XCTAssertEqual(Mood(snapshot([.finished, .working]), now: t0 + 21_000), .focus)
        XCTAssertEqual(Mood(snapshot([.finished]), now: t0 + 11 * minute), .happy)
        XCTAssertEqual(Mood(snapshot([.finished]), now: t0 + hour), .happy)
    }

    func testSmalltalkTellsTheMostUsefulThingFirst() {
        let now: Millis = 1_700_000_000_000
        func session(_ name: String, _ state: Session.State, _ detail: String, _ minutes: Double, limit: Bool = false) -> Session {
            Session(id: name, provider: .claude, project: name, state: state, detail: detail, since: now - minutes * 60_000, last: now, limitReached: limit)
        }
        func jar(_ p: Provider, _ used: Double, _ inMinutes: Double = 60) -> Limit { Limit(provider: p, label: "5 hours", used: used, resetsAt: now + inMinutes * 60_000, window: 5 * 3_600_000, at: now) }
        func facts(_ sessions: [Session], _ limits: [Limit], week: Double = 0, weather: Weather? = nil) -> [Fact] {
            Smalltalk.facts(Snapshot(at: now, sessions: sessions, limits: limits, week: week == 0 ? [] : [DayTokens(start: now, claude: week, codex: 0)], projects: [], active: limits.map(\.provider)), now: now, weather: weather) { _ in "15:40" }
        }
        let all = facts([session("docs", .working, "Editing files", 6), session("api", .working, "Working", 21), session("app", .finished, "Finished", 1), session("shop", .needs, "Wants to run a command", 3)],
                        [jar(.claude, 42), jar(.codex, 86)], week: 1_250_000, weather: Weather(kind: .sun, celsius: 20, day: true, at: Date(), rain: 70))
        XCTAssertEqual(all.map { [$0.title, $0.text].compactMap { $0 }.joined(separator: ": ") }, [
            "shop: Wants to run a command", "app: is finished!", "Codex: 1 cookie left, more at 15:40", "2 are busy: api: working, 21 min",
            "Claude: 6 cookies left, more at 15:40", "This week: 1.2M tokens written, 1.2M today", "20°, sunny. Rain today: 70%"])
        XCTAssertEqual(all.map(\.offer), [.show, .show, .open, .open, .open, .open, nil])
        // A calm day starts with the weather, and without anything to tell there is only the giggle.
        XCTAssertEqual(facts([], [jar(.claude, 0)], weather: Weather(kind: .rain, celsius: 14, day: true, at: Date(), rain: 90)).map(\.text), ["14°, bring an umbrella", "The cookie jar is full"])
        XCTAssertEqual(facts([], []), [])
        // One session is told by name. A session that waits for a refill asks nothing.
        XCTAssertEqual(facts([session("docs", .working, "Editing files", 6)], []).first, Fact(title: "docs", text: "Editing files, 6 min", offer: .open))
        XCTAssertEqual(facts([session("docs", .needs, "Limit reached", 6, limit: true)], [jar(.claude, 100)]).map(\.text), ["Out of cookies, more at 15:40"])
        XCTAssertEqual(facts([], [jar(.claude, 97), jar(.codex, 100, -5)]).map(\.text), ["Only crumbs left, more at 15:40", "The cookie jar is full"])
    }

    func testWindowOpensBesidePip() {
        let size = CGSize(width: 340, height: 560), area = CGRect(x: 0, y: 0, width: 1440, height: 870)
        XCTAssertEqual(Smalltalk.beside(CGRect(x: 1250, y: 20, width: 150, height: 171), size, in: area), CGPoint(x: 902, y: 20))
        XCTAssertEqual(Smalltalk.beside(CGRect(x: 30, y: 700, width: 150, height: 171), size, in: area), CGPoint(x: 188, y: 302))
        // A second screen left of the main one, and Pip in the middle of a narrow one.
        XCTAssertEqual(Smalltalk.beside(CGRect(x: -1900, y: 0, width: 150, height: 171), size, in: CGRect(x: -1920, y: 0, width: 1920, height: 1080)), CGPoint(x: -1742, y: 8))
        let tight = Smalltalk.beside(CGRect(x: 200, y: 0, width: 150, height: 171), size, in: CGRect(x: 0, y: 0, width: 600, height: 600))
        XCTAssertTrue(tight.x >= 8 && tight.x + 340 <= 592 && tight.y >= 8)
    }

    func testFocusTimer() {
        let start = Date(timeIntervalSince1970: 1_700_000_000), t = FocusTimer(minutes: 25, from: start)
        XCTAssertEqual([0, 1, 60, 1439, 1441, 1499].map { t.left(at: start + $0) }, [25, 25, 24, 2, 1, 1])
        XCTAssertEqual([0, 1, 60, 1499].map { t.nextChange(at: start + $0) }, [60, 59, 60, 1])
        XCTAssertEqual([1499, 1500, 2099, 2100].map { t.phase(at: start + $0) }, [.running, .finished, .finished, .missed])
        XCTAssertEqual(t.left(at: start + 5000), 0)
        // Focus comes after a question and before everything else.
        let now: Millis = 1_700_000_000_000
        func s(_ n: String, _ state: Session.State) -> Session { Session(id: n, provider: .claude, project: n, state: state, detail: "Working", since: now, last: now) }
        let f = Smalltalk.facts(Snapshot(at: now, sessions: [s("a", .finished), s("b", .needs)], limits: [], week: [], projects: [], active: []), now: now, focus: 18) { _ in "" }
        XCTAssertEqual(f.map(\.title), ["b", "Focusing", "a"])
        XCTAssertEqual(f[1].text, "18 min left")
    }

    func testSpecialDays() {
        let utc = TimeZone(identifier: "UTC")!
        func d(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }
        func on(_ s: String, _ born: String? = nil) -> SpecialDay? { SpecialDay.on(d(s), born: born.map(d), zone: utc) }
        XCTAssertEqual(["2026-12-23", "2026-12-24", "2026-12-26", "2026-12-27", "2026-12-31", "2027-01-01", "2027-02-14", "2026-10-31"].map { on($0) },
                       [nil, .christmas, .christmas, nil, .newYearsEve, .newYear, .valentine, .halloween])
        XCTAssertEqual(["2025-01-28", "2025-01-29", "2025-01-31", "2025-02-01", "2026-02-17", "2027-02-06"].map { on($0) }, [nil, .lunarNewYear, .lunarNewYear, nil, .lunarNewYear, .lunarNewYear])
        XCTAssertEqual(on("2027-12-25", "2026-12-25"), .birthday(years: 1)) // before Christmas
        XCTAssertEqual(on("2026-06-10", "2026-06-10"), nil)
        XCTAssertEqual(on("2025-02-28", "2024-02-29"), .birthday(years: 1))
        XCTAssertEqual(on("2028-02-29", "2024-02-29"), .birthday(years: 4))
        XCTAssertEqual(on("2026-04-10", "2026-01-01"), .hundredDays)
        // The day changes at midnight where the Mac is.
        let late = ISO8601DateFormatter().date(from: "2026-12-23T20:00:00Z")!
        XCTAssertEqual(SpecialDay.on(late, born: nil, zone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!), .christmas)
    }
    func testDizzy() {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        func run(_ gaps: [Double]) -> [Int] { var s = Spin(), at = t, out: [Int] = []; for (i, g) in gaps.enumerated() { at += g; if s.click(at: at) { out.append(i + 1) } }; return out }
        XCTAssertEqual(run(Array(repeating: 0.3, count: 16)), [8, 16])
        XCTAssertEqual(run(Array(repeating: 1.5, count: 30)), [])
        XCTAssertEqual(run([0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 2, 0.3, 0.3]), [])
    }

    func testTummy() {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        var tummy = Tummy()
        XCTAssertEqual([0, 10, 20, 30, 599, 600, 601, 610].map { tummy.offer(at: t + $0) }, [.yum(1), .yum(2), .yum(3), .full, .full, .yum(4), .full, .yum(5)])
        XCTAssertEqual(tummy.offer(at: t - 5000), .yum(6)) // the clock was set back
    }

    func testShake() {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        func run(_ xs: [CGFloat], every s: Double = 0.05, on: Bool = true) -> Bool { var k = Shake(); return xs.enumerated().contains { k.move($1, on: on, at: t + Double($0) * s) } }
        let wiggle: [CGFloat] = [0, 40, 0, 40, 0, 40, 0]
        XCTAssertTrue(run(wiggle))
        XCTAssertFalse(run(wiggle, every: 0.5)) // slowly
        XCTAssertFalse(run(wiggle, on: false)) // somewhere else
        XCTAssertFalse(run([0, 8, 0, 8, 0, 8, 0, 8, 0])) // a trembling hand
        XCTAssertFalse(run([0, 50, 100, 150, 100, 50, 0])) // there and back
    }
    func testCornerAndEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900), area = CGRect(x: 0, y: 70, width: 1440, height: 800)
        let pip = CGRect(x: 1250, y: 90, width: 150, height: 171), at = CGPoint(x: 1320, y: 150)
        // A window on the right half leaves the left side free, and the far corner wins.
        XCTAssertEqual(Shoo.corner(pip, in: area, window: CGRect(x: 720, y: 70, width: 720, height: 800), pointer: at), CGPoint(x: 8, y: 691))
        // Only the bottom left is free.
        XCTAssertEqual(Shoo.corner(pip, in: area, window: CGRect(x: 0, y: 300, width: 1440, height: 570), pointer: at), CGPoint(x: 8, y: 78))
        XCTAssertEqual(Shoo.corner(pip, in: area, window: area, pointer: at), CGPoint(x: 8, y: 691)) // full size: farthest
        XCTAssertEqual(Shoo.corner(pip, in: area, window: nil, pointer: at), CGPoint(x: 8, y: 691))
        XCTAssertEqual(Shoo.edge(pip, screen: screen, area: area, others: []), .right)
        XCTAssertEqual(Shoo.edge(pip, screen: screen, area: area, others: [CGRect(x: 1440, y: 0, width: 1920, height: 1080)]), .left)
        XCTAssertEqual(Shoo.edge(pip, screen: screen, area: CGRect(x: 0, y: 0, width: 1360, height: 870), others: []), .left) // Dock on the right
        XCTAssertNil(Shoo.edge(pip, screen: screen, area: area, others: [CGRect(x: 1440, y: 0, width: 1920, height: 1080), CGRect(x: -1920, y: 0, width: 1920, height: 1080)]))
    }

    func testWalk() {
        for (a, b) in [(CGPoint(x: 1300, y: 80), CGPoint(x: 8, y: 690)), (CGPoint(x: 0, y: 0), CGPoint(x: 30, y: 0)), (CGPoint(x: 5, y: 700), CGPoint(x: 5, y: 10))] {
            let w = Walk(from: a, to: b), all = stride(from: 0, through: w.seconds, by: 1.0 / 60).map(w.stance)
            XCTAssertEqual(w.stance(at: 0), Stance(at: a)); XCTAssertEqual(w.stance(at: w.seconds).at, b)
            XCTAssertEqual(w.stance(at: w.seconds).tall, 1, accuracy: 0.001)
            XCTAssertLessThan(w.seconds, 2.8)
            // No jumps in place or shape between two pictures.
            for (p, q) in zip(all, all.dropFirst()) {
                XCTAssertLessThan(hypot(p.at.x - q.at.x, p.at.y - q.at.y), 32); XCTAssertLessThan(abs(p.tall - q.tall), 0.06); XCTAssertLessThan(abs(p.turn - q.turn), 5)
            }
        }
        XCTAssertEqual(springy(0), 0, accuracy: 0.001); XCTAssertEqual(springy(1), 1, accuracy: 0.001)
    }
    func testSwing() {
        var s = Swing()
        for _ in 0..<30 { s.step(dx: 10, dt: 1.0 / 60) }
        XCTAssertGreaterThan(s.angle, 5); XCTAssertLessThanOrEqual(s.angle, 30)
        for _ in 0..<120 { s.step(dx: 0, dt: 1.0 / 60) }
        XCTAssertEqual(s.angle, 0, accuracy: 0.5)
    }
    func testPushed() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900), area = CGRect(x: 0, y: 70, width: 1440, height: 800)
        XCTAssertEqual([10, 31, 40, 700, 1400, 1420, 1500].map { Shoo.pushed($0, screen: screen, area: area, others: []) }, [.left, .left, nil, nil, nil, .right, .right])
        XCTAssertNil(Shoo.pushed(1430, screen: screen, area: area, others: [CGRect(x: 1440, y: 0, width: 1920, height: 1080)]))
    }

    func testTidings() {
        var t = Tidings()
        XCTAssertNil(t.next(finished: ["old"], low: nil)) // finished before Blobkin looked
        XCTAssertEqual(t.next(finished: ["old", "a", "b"], low: "few"), .finished("a"))
        XCTAssertEqual(t.next(finished: ["old", "a", "b"], low: "few"), .finished("b"))
        XCTAssertEqual(t.next(finished: ["old", "a", "b"], low: "few"), .low("few"))
        XCTAssertNil(t.next(finished: ["old", "a", "b"], low: "few"))
        XCTAssertEqual(t.next(finished: [], low: "out"), .low("out"))
        XCTAssertNil(t.next(finished: [], low: nil)) // refilled
        XCTAssertEqual(t.next(finished: [], low: "few"), .low("few"))
        t.know(finished: ["c"], low: "out")
        XCTAssertNil(t.next(finished: ["c"], low: "out"))
    }

    func testHowLongItTook() throws {
        // From the logs.
        var e = engine()
        let ask: JSON = ["type": "user", "sessionId": "s1", "timestamp": stamp(t0), "cwd": "/x/storefront", "message": ["content": "hi"]]
        try append("claude/projects/a/s1.jsonl", [ask, reply(t0 + 12 * minute, id: "m1", output: 1, stop: "end_turn")])
        var s = try XCTUnwrap(e.collect(now: t0 + 13 * minute).sessions.first)
        XCTAssertEqual(s.took, 12 * minute); XCTAssertEqual(s.doneWords, "is finished! It took 12 min.")
        s.took = 20_000; XCTAssertEqual(s.doneWords, "is finished!")
        s.took = nil; XCTAssertEqual(s.doneWords, "is finished!")
        s.took = 65 * minute; XCTAssertEqual(s.doneWords, "is finished! It took 1 h 5 min.")
        // From the helper: a second message in between belongs to the same work, a new one starts again.
        let t = Tracker()
        func took(_ all: [JSON]) -> Millis? { all.forEach(t.apply); return t.list(now: t0 + hour).first?.took }
        XCTAssertNil(took([event(t0, "Stop")])) // the start was not seen
        XCTAssertNil(took([event(t0 + minute, "UserPromptSubmit"), event(t0 + 2 * minute, "UserPromptSubmit")]))
        XCTAssertEqual(took([event(t0 + 6 * minute, "Stop")]), 5 * minute)
        XCTAssertNil(took([event(t0 + 20 * minute, "UserPromptSubmit")]))
        XCTAssertEqual(took([event(t0 + 23 * minute, "Stop")]), 3 * minute)
        // Codex writes both ends down.
        e = engine()
        func codex(_ at: Millis, _ type: String) -> JSON { ["timestamp": stamp(at), "type": "event_msg", "payload": ["type": type]] }
        try append("codex/sessions/c.jsonl", [codex(t0, "task_started"), codex(t0 + 4 * minute, "task_complete")])
        XCTAssertEqual(e.collect(now: t0 + 13 * minute).sessions.first { $0.provider == .codex }?.took, 4 * minute)
    }
    func testAbsence() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        var a = Absence()
        XCTAssertNil(a.look(idle: 3, at: t)); XCTAssertNil(a.look(idle: 200, at: t)); XCTAssertNil(a.look(idle: 2, at: t + 5))
        XCTAssertNil(a.look(idle: 400, at: t + 400)); XCTAssertNil(a.look(idle: 800, at: t + 800))
        XCTAssertEqual(a.look(idle: 1, at: t + 900), t) // since the last key, and only once
        XCTAssertNil(a.look(idle: 1, at: t + 901))
        a.leave(at: t); a.leave(at: t + 50); XCTAssertEqual(a.look(idle: 5, at: t + 3600), t) // slept
        a.leave(at: t); XCTAssertNil(a.look(idle: 5, at: t + 60)); XCTAssertNil(a.since) // only a nap
        XCTAssertEqual([(1, 0), (0, 1), (0, 0), (2, 1), (1, 1), (3, 0), (0, 2)].map { Absence.words(finished: $0.0, asking: $0.1) },
                       [nil, nil, nil, "2 are finished, 1 has a question.", "1 is finished, 1 has a question.", "3 are finished.", "2 have questions."])
    }

    func testDoorway() throws {
        let id = "f4571f99-c594-44ae-a616-4ec8dcad6ae2", folder = home.appendingPathComponent("records/a/b")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func write(_ own: String, _ cli: String, _ at: Double) throws { try JSONSerialization.data(withJSONObject: ["sessionId": own, "cliSessionId": cli, "lastActivityAt": at]).write(to: folder.appendingPathComponent("local_\(at).json")) }
        try write("local_old", id, 1); try write("local_new", id, 2); try write("local_other", "x", 3); try write("local_bad&q=1", id, 4)
        func link(_ id: String, _ p: Session.Place?) -> String? {
            Doorway.link(Session(id: id, provider: .claude, project: "p", state: .finished, detail: "", since: t0, last: t0, place: p), records: home.path + "/records")?.absoluteString
        }
        XCTAssertEqual(link(id, .claudeApp), "claude://code/continue?session=local_new")
        XCTAssertEqual(link(id, .codexApp), "codex://threads/" + id)
        XCTAssertNil(link("unknown", .claudeApp)); XCTAssertNil(link("/some/log.jsonl", .codexApp)); XCTAssertNil(link(id, .terminal)); XCTAssertNil(link(id, nil))
    }

    func testCoach() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        func s(_ id: String, _ detail: String, _ state: Session.State = .working, last: Millis = t0) -> Session { Session(id: id, provider: .claude, project: id, state: state, detail: detail, since: t0, last: last) }
        func pick(_ d: String) -> Workout? { var c = Coach(); return c.pick([s("a", d)], at: t) }
        XCTAssertEqual(["Running commands", "Editing files", "Searching", "Searching the web", "Reading files", "Thinking"].map(pick), [.run, .lift, .bike, .bike, nil, nil])
        var c = Coach()
        XCTAssertNil(c.pick([], at: t)); XCTAssertNil(c.pick([s("a", "Editing files", .finished)], at: t))
        XCTAssertEqual(c.pick([s("a", "Editing files")], at: t), .lift)
        XCTAssertEqual(c.pick([s("a", "Running commands")], at: t + 29), .lift); XCTAssertEqual(c.pick([s("a", "Running commands")], at: t + 31), .run)
        XCTAssertEqual(c.pick([s("a", "Reading files")], at: t + 40), .run); XCTAssertNil(c.pick([s("a", "Reading files")], at: t + 70)); XCTAssertNil(c.pick([s("a", "Editing files")], at: t + 80))
        // The session that moved last decides, and a pause starts afresh.
        c = Coach(); XCTAssertEqual(c.pick([s("a", "Editing files", last: t0), s("b", "Searching", last: t0 + 1)], at: t), .bike)
        XCTAssertNil(c.pick([], at: t + 1)); XCTAssertEqual(c.pick([s("a", "Editing files")], at: t + 2), .lift)
        // Codex only says "Working": all three come up over time, one for five minutes.
        XCTAssertEqual(Set((0..<3).compactMap { i in var c = Coach(); return c.pick([s("x", "Working")], at: t + Double(i) * 300) }).count, 3)
    }
    func testMuscle() throws {
        func s(_ id: String, _ end: Millis, took: Millis? = 10 * minute, _ state: Session.State = .finished) -> Session { Session(id: id, provider: .codex, project: id, state: state, detail: "", since: end, last: end, took: took) }
        let noon = startOfDay(t0, back: 0) + 12 * hour
        var m = Muscle()
        m.train([s("a", noon, took: 9 * minute), s("b", noon, took: nil), s("c", noon, .working), s("d", noon - hour)], met: noon - minute, at: noon)
        XCTAssertEqual(m.workouts, 0); XCTAssertEqual(m.missing, 3)
        m.train([s("a", noon)], met: 0, at: noon); m.train([s("a", noon)], met: 0, at: noon + 1); m.train([s("a", noon + 900)], met: 0, at: noon + 1000)
        XCTAssertEqual(m.workouts, 1) // the same end, told twice
        m.train([s("a", noon + 11 * minute)], met: 0, at: noon + 12 * minute); XCTAssertEqual(m.workouts, 2); XCTAssertNil(m.news)
        // Three a day. The ones after that do not come back tomorrow.
        let many = ["e", "f", "g"].map { s($0, noon + hour) }
        m.train(many, met: 0, at: noon + 2 * hour)
        XCTAssertEqual(m.workouts, 3); XCTAssertEqual(m.today(at: noon + 2 * hour), 3); XCTAssertEqual(m.build, .toned); XCTAssertEqual(m.news, .toned)
        m.show(); XCTAssertNil(m.news)
        XCTAssertEqual(m.today(at: noon + day), 0); m.train(many, met: 0, at: noon + day); XCTAssertEqual(m.workouts, 3)
        m.train([s("h", noon + day)], met: 0, at: noon + day); XCTAssertEqual(m.workouts, 4); XCTAssertEqual(m.today(at: noon + day), 1)
        // It survives a restart.
        let kept = try JSONDecoder().decode(Muscle.self, from: JSONEncoder().encode(m)); XCTAssertEqual(kept, m)
        // Today and the day after a workout are free. Then every whole day off costs one, once.
        for (after, left) in [(1.0, 4), (1.4, 4), (2, 4), (3, 3), (3.4, 3), (5, 1), (40, 0)] { m.train([], met: 0, at: noon + after * day); XCTAssertEqual(m.workouts, left, "\(after)") }
        XCTAssertEqual(m.build, .soft); XCTAssertEqual(m.shown, .soft)
        // A long break before a workout is paid first, and the build it reaches again is news again.
        var b = Muscle(workouts: 4)
        b.train([s("p", noon)], met: 0, at: noon); XCTAssertEqual(b.workouts, 5)
        b.train([s("q", noon + 4 * day)], met: 0, at: noon + 4 * day); XCTAssertEqual(b.workouts, 3); XCTAssertEqual(b.news, .toned)
        // Finished yesterday, heard of today: yesterday was no day off.
        b.train([s("r", noon + 5 * day)], met: 0, at: noon + 6 * day); XCTAssertEqual(b.workouts, 4); XCTAssertEqual(b.today(at: noon + 6 * day), 0)
        // Saved by the first preview, without the field for days off.
        XCTAssertEqual(try JSONDecoder().decode(Muscle.self, from: Data(#"{"day":1,"shown":0,"count":1,"seen":{},"workouts":1}"#.utf8)).workouts, 1)
        XCTAssertEqual([0, 2, 3, 9, 10, 24, 25, 900].map(Build.after), [.soft, .soft, .toned, .toned, .strong, .strong, .mighty, .mighty]); XCTAssertNil(Muscle(workouts: 25).missing)
    }
    func testStickersFromLookingAround() {
        XCTAssertEqual(Sticker.allCases.count, 32)
        XCTAssertEqual(Sticker.Group.allCases.flatMap(Sticker.all), Sticker.allCases)
        XCTAssertEqual(Set(Sticker.allCases.map(\.title)).count, 32)
        let met = Date(timeIntervalSince1970: t0 / 1000)
        func s(_ id: String, _ state: Session.State, at: Millis = t0 + hour, took: Millis? = nil) -> Session { Session(id: id, provider: .claude, project: id, state: state, detail: "", since: at, last: at, took: took) }
        func look(_ all: [Session] = [], week: [(Double, Double)] = Array(repeating: (1, 0), count: 7), days: Int = 1, _ change: (inout Sticker.Scene) -> Void = { _ in }) -> Set<Sticker> {
            let w = week.map { DayTokens(start: 0, claude: $0.0, codex: $0.1) }
            var x = Sticker.Scene(snapshot: Snapshot(at: t0 + 2 * hour, sessions: all, limits: [], week: w, projects: [], active: []), days: days, met: met)
            change(&x)
            return Sticker.seen(in: x).subtracting([.hello])
        }
        XCTAssertEqual(look(), []); XCTAssertEqual(look(week: []), [])
        // Work from before the first day does not count.
        XCTAssertEqual(look([s("a", .finished, at: t0 - 1, took: 2 * hour)]), [])
        XCTAssertEqual(look([s("a", .finished, took: 59 * minute)]), [.done]); XCTAssertEqual(look([s("a", .finished, took: hour)]), [.done, .long])
        XCTAssertEqual(look([s("a", .working), s("b", .working), s("c", .needs)]), []); XCTAssertEqual(look([s("a", .working), s("b", .working), s("c", .working)]), [.trio])
        // Both today, not one today and one yesterday.
        let one = (1.0, 0.0), other = (0.0, 1.0), none = (0.0, 0.0)
        XCTAssertEqual(look(week: [one, one, one, one, one, other, one]), []); XCTAssertEqual(look(week: [one, one, one, one, one, one, (1, 1)]), [.both])
        // A day off is yesterday, between days of work, and after we met. Today is not over yet.
        XCTAssertEqual(look(week: [one, one, one, one, one, none, none], days: 3), [.dayOff]); XCTAssertEqual(look(week: [one, one, one, one, one, one, none], days: 3), [])
        XCTAssertEqual(look(week: [one, one, one, one, one, none, one], days: 2), []); XCTAssertEqual(look(week: Array(repeating: none, count: 7), days: 5), [])
        XCTAssertEqual(look(days: 6), []); XCTAssertEqual(look(days: 7), [.week]); XCTAssertEqual(look(days: 100), [.week, .month, .hundred]); XCTAssertEqual(look(days: 366), [.week, .month, .hundred, .year])
        XCTAssertEqual(look { $0.focused = 25 }, [.focus]); XCTAssertEqual(look { $0.focused = 50 }, [.focus, .deep])
        XCTAssertEqual(Workout.allCases.map { w in look { $0.training = w } }, [[.run], [.lift], [.bike]])
        XCTAssertEqual(look { $0.muscle = Muscle(workouts: 1) }, [.sweat]); XCTAssertEqual(look { $0.muscle = Muscle(workouts: 10) }, [.sweat, .toned, .strong]); XCTAssertEqual(look { $0.muscle = Muscle(workouts: 25) }, [.sweat, .toned, .strong, .mighty])
        XCTAssertEqual(look { $0.muscle.train(["x", "y", "z"].map { s($0, .finished, took: hour) }, met: 0, at: t0 + 2 * hour) }, [.sweat, .three, .toned])
        XCTAssertEqual(look { $0.friends = 2 }, []); XCTAssertEqual(look { $0.friends = 3; $0.wet = true; $0.hat = true; $0.holiday = true }, [.friends, .rain, .hat, .holiday])
    }
    func testAnsweredQuestions() {
        func s(_ id: String, _ state: Session.State, limit: Bool = false) -> Session { Session(id: id, provider: .claude, project: id, state: state, detail: "", since: t0, last: t0, limitReached: limit) }
        var q = Questions()
        XCTAssertFalse(q.answered([s("a", .working)])); XCTAssertFalse(q.answered([s("a", .needs)])); XCTAssertFalse(q.answered([s("a", .needs), s("b", .working)]))
        XCTAssertTrue(q.answered([s("a", .working)])); XCTAssertFalse(q.answered([s("a", .working)]))
        XCTAssertFalse(q.answered([s("a", .needs)])); XCTAssertFalse(q.answered([s("a", .idle)])) // interrupted
        XCTAssertFalse(q.answered([s("a", .needs, limit: true)])); XCTAssertFalse(q.answered([s("a", .working)])) // a refill, not an answer
        XCTAssertFalse(q.answered([s("a", .needs)])); XCTAssertFalse(q.answered([])) // closed
    }
    func testAlbum() throws {
        var c = Collection()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(c.news); XCTAssertNil(c.latest)
        XCTAssertTrue(c.add([.hello, .hat], at: t)); XCTAssertFalse(c.add([.hello], at: t + 9)); XCTAssertEqual(c.date(.hello), t) // the first time counts
        XCTAssertEqual(c.news?.title, "I made a sticker album!"); XCTAssertEqual(c.news?.text, "2 stickers are in it already.")
        c.tell(); XCTAssertNil(c.news); XCTAssertEqual(c.new, [.hat, .hello])
        c.add([.boop], at: t + 5); XCTAssertEqual(c.news?.text, "“Boop!” is in our album."); XCTAssertEqual(c.latest, .boop)
        c.add([.dizzy], at: t + 6); XCTAssertEqual(c.news?.title, "2 new stickers!")
        // Seen in the album before Pip could tell.
        c.look(); XCTAssertNil(c.news); XCTAssertEqual(c.new, []); XCTAssertEqual(c.count, 4)
        // A sticker from a newer Blobkin stays, but is not counted here.
        let later = try JSONDecoder().decode(Collection.self, from: Data(String(data: JSONEncoder().encode(c), encoding: .utf8)!.replacingOccurrences(of: "dizzy", with: "moonwalk").utf8))
        XCTAssertEqual(later.count, 3); XCTAssertNotNil(later.got["moonwalk"]); XCTAssertNil(later.news)
        XCTAssertEqual(try JSONDecoder().decode(Collection.self, from: JSONEncoder().encode(later)), later)
    }
    func testLeisure() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        var l = Leisure()
        // Nothing at first, then something for three minutes, then a break, then something else.
        XCTAssertNil(l.pick(calm: true, at: t, hour: 12)); XCTAssertNil(l.pick(calm: true, at: t + 59, hour: 12))
        let one = l.pick(calm: true, at: t + 60, hour: 12); XCTAssertNotNil(one)
        XCTAssertEqual(l.pick(calm: true, at: t + 239, hour: 12), one); XCTAssertNil(l.pick(calm: true, at: t + 241, hour: 12)); XCTAssertNil(l.pick(calm: true, at: t + 329, hour: 12))
        let two = l.pick(calm: true, at: t + 331, hour: 12); XCTAssertNotNil(two); XCTAssertNotEqual(one, two)
        // Work ends it at once, and the next calm starts afresh.
        XCTAssertNil(l.pick(calm: false, at: t + 340, hour: 12)); XCTAssertNil(l.pick(calm: true, at: t + 350, hour: 12)); XCTAssertNotNil(l.pick(calm: true, at: t + 411, hour: 12))
        // All of them come up, dozing only at night and never the towel.
        func all(_ hour: Int) -> Set<Pastime> { var l = Leisure(); _ = l.pick(calm: true, at: t, hour: hour); return Set((0..<8).compactMap { l.pick(calm: true, at: t + 61 + Double($0) * 270, hour: hour) }) }
        XCTAssertEqual(all(12), [.read, .water, .yoyo, .dance]); XCTAssertTrue(all(23).contains(.doze)); XCTAssertTrue(all(2).contains(.doze)); XCTAssertGreaterThan(all(23).count, 1); XCTAssertFalse(all(21).contains(.doze))
    }
    func testAfterTheGym() {
        func s(_ state: Session.State = .finished, took: Millis? = 12 * minute) -> Session { Session(id: "a\(state)", provider: .claude, project: "a", state: state, detail: "", since: t0, last: t0, took: took) }
        func rests(_ all: [Session], _ after: Millis, cheering: Bool = false) -> Bool { Leisure.rests(all, at: t0 + after, cheering: cheering) }
        XCTAssertTrue(rests([s()], minute)); XCTAssertFalse(rests([s()], 5 * minute)); XCTAssertFalse(rests([], 0)); XCTAssertFalse(rests([s(took: 9 * minute)], minute)); XCTAssertFalse(rests([s(), s(.working)], minute))
        // First the muscles, then the towel for as long as the cheer.
        XCTAssertFalse(rests([s()], 30_000, cheering: true)); XCTAssertTrue(rests([s()], minute, cheering: true)); XCTAssertTrue(rests([s()], 9 * minute, cheering: true)); XCTAssertFalse(rests([s()], 10 * minute, cheering: true))
    }
    func testMuscleAtStake() throws {
        let noon = startOfDay(t0, back: 0) + 12 * hour
        func s(_ id: String, _ end: Millis) -> Session { Session(id: id, provider: .codex, project: id, state: .finished, detail: "", since: end, last: end, took: 10 * minute) }
        var m = Muscle(workouts: 2)
        XCTAssertNil(m.risk(at: noon)) // two or one, still soft
        m.train([s("a", noon)], met: 0, at: noon); m.show(); XCTAssertEqual(m.build, .toned)
        XCTAssertNil(m.risk(at: noon + hour)); XCTAssertEqual(m.risk(at: noon + day), .soft); XCTAssertNil(m.loss)
        m.train([], met: 0, at: noon + 2 * day)
        XCTAssertEqual(m.build, .soft); XCTAssertEqual(m.loss, .soft)
        // It survives a restart and is told once.
        m = try JSONDecoder().decode(Muscle.self, from: JSONEncoder().encode(m)); XCTAssertEqual(m.loss, .soft)
        m.show(); XCTAssertNil(m.loss)
        m.train([], met: 0, at: noon + 3 * day); XCTAssertNil(m.loss) // weaker, but the same build
        // Back again before Pip could complain: only the good news.
        var b = Muscle(workouts: 2)
        b.train([s("a", noon)], met: 0, at: noon); b.show(); b.train([], met: 0, at: noon + 2 * day); XCTAssertNotNil(b.loss)
        b.train([s("b", noon + 2 * day)], met: 0, at: noon + 2 * day); XCTAssertNil(b.loss); XCTAssertEqual(b.news, .toned); b.show(); XCTAssertNil(b.loss)
        XCTAssertEqual(Muscle(workouts: 10).risk(at: noon), .toned); XCTAssertNil(Muscle(workouts: 11).risk(at: noon)); XCTAssertNil(Muscle().risk(at: noon))
    }

    func testWhereTheMacIs() throws {
        let hanoi = City(here: [nil, "", "Hanoi", "Ba Dinh"], region: ["Hanoi", "Vietnam", "Vietnam", nil], lat: 21.0285, lon: 105.8542)
        XCTAssertEqual([hanoi.name, hanoi.region], ["Hanoi", "Vietnam"]); XCTAssertEqual([hanoi.lat, hanoi.lon], [21, 105.9]); XCTAssertEqual(hanoi.here, true)
        XCTAssertTrue(OpenMeteo.weatherURL(hanoi).absoluteString.contains("latitude=21.0&longitude=105.9"))
        // Across town is the same place, another city is not, and without names the position decides.
        XCTAssertTrue(hanoi.same(as: City(here: ["Hanoi"], region: ["Vietnam"], lat: 20.95, lon: 105.75)))
        XCTAssertFalse(hanoi.same(as: City(here: ["Hue"], region: ["Vietnam"], lat: 16.46, lon: 107.59)))
        let nameless = City(here: [nil], region: [], lat: 21.04, lon: 105.86)
        XCTAssertEqual(nameless.name, City.nameless); XCTAssertTrue(nameless.same(as: hanoi)); XCTAssertTrue(hanoi.same(as: nameless))
        XCTAssertFalse(hanoi.same(as: City(here: [], region: [], lat: 16.46, lon: 107.59)))
        // Cities from before are typed ones.
        let old = try JSONDecoder().decode(City.self, from: Data(#"{"name":"London","region":"England","lat":51.51,"lon":-0.13}"#.utf8))
        XCTAssertNil(old.here); XCTAssertEqual(try JSONDecoder().decode(City.self, from: JSONEncoder().encode(hanoi)), hanoi)
    }

    func testWishes() {
        XCTAssertEqual(Set((0..<8).map(SpecialDay.wish)).count, SpecialDay.wishes.count); XCTAssertEqual(SpecialDay.wish(8), SpecialDay.wish(0))
        for w in SpecialDay.wishes { XCTAssertLessThanOrEqual(w.count, 50) }
    }

    func testTricks() {
        XCTAssertEqual(Trick.new(since: "0.15", now: "0.16"), [.watch, .weather, .far])
        XCTAssertEqual(Trick.new(since: "0.9", now: "0.20-preview"), [.watch, .weather, .far], "0.9 is older than 0.16")
        XCTAssertEqual(Trick.new(since: "0.16", now: "0.17"), [.letter]); XCTAssertEqual(Trick.new(since: "0.20-preview", now: "0.16"), [])
        XCTAssertEqual(Trick.new(since: "0.8", now: "0.15"), [], "not here yet")
        XCTAssertTrue(Trick.newer("1.0", than: "0.99")); XCTAssertFalse(Trick.newer("0.16", than: "0.16.0")); XCTAssertTrue(Trick.newer("0.16.1", than: "0.16"))
        // Room for them in the book and in the bubble.
        for t in Trick.allCases { XCTAssertLessThanOrEqual(t.title.count, 11); XCTAssertLessThanOrEqual(t.text.count, 90); XCTAssertLessThanOrEqual(t.line.count, 80) }
    }

    func testLetter() throws {
        let mac = Letter.Details(version: "0.17", mac: "macOS 27.2, Apple silicon")
        func parts(_ u: URL) -> [String: String] { Dictionary(uniqueKeysWithValues: URLComponents(url: u, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") }) }
        let tricky = "Tôi thích Pip & 100% + #1?\nEin Gruß 🍪 = a/b"
        var l = Letter(kind: .broken, text: "  \(tricky)\n ", details: mac)
        XCTAssertTrue(l.mail.absoluteString.hasPrefix("mailto:hello@blobkin.app?subject="))
        XCTAssertFalse(l.mail.absoluteString.contains("+"), "mail apps would show a plus instead of a space")
        XCTAssertEqual(parts(l.mail)["body"], tricky.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n\r\nBlobkin 0.17, macOS 27.2, Apple silicon")
        XCTAssertEqual(parts(l.issue!), ["template": "bug.yml", "what": tricky, "version": "0.17", "mac": "macOS 27.2, Apple silicon"])
        l.details = nil
        XCTAssertEqual(l.body, tricky); XCTAssertEqual(parts(l.issue!).count, 2)
        // Wishes and praise say nothing about the Mac.
        l = Letter(kind: .wish, text: "A scarf", details: mac)
        XCTAssertEqual(l.body, "A scarf"); XCTAssertEqual(parts(l.issue!), ["template": "idea.yml", "idea": "A scarf"])
        l.kind = .love
        XCTAssertNil(l.issue); XCTAssertEqual(l.body, "A scarf")
        XCTAssertFalse(Letter(text: " \n ").ready); XCTAssertTrue(l.ready)
        // GitHub refuses addresses over 8 KB.
        XCTAssertLessThan(Letter(kind: .wish, text: String(repeating: "🍪", count: 2000)).issue!.absoluteString.utf8.count, 8000)
        // The fields have to exist in the forms.
        let forms = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(".github/ISSUE_TEMPLATE")
        let bug = try String(contentsOf: forms.appendingPathComponent("bug.yml")), idea = try String(contentsOf: forms.appendingPathComponent("idea.yml"))
        for id in ["what", "version", "mac"] { XCTAssertTrue(bug.contains("id: \(id)\n")) }
        XCTAssertTrue(idea.contains("id: idea\n"))
    }

    func testOpinion() {
        XCTAssertFalse(Opinion.open.asks(days: 7, today: t0)); XCTAssertTrue(Opinion.open.asks(days: 8, today: t0))
        XCTAssertTrue(Opinion.asked(t0).asks(days: 8, today: t0)); XCTAssertFalse(Opinion.asked(t0).asks(days: 9, today: t0 + 24 * hour), "only on one day")
        XCTAssertFalse(Opinion.answered.asks(days: 100, today: t0))
        for o in [Opinion.open, .asked(t0), .answered] { XCTAssertEqual(Opinion(o.number), o) }
    }

    func testFaraway() throws {
        let folder = home.appendingPathComponent("records/a/b"), e = engine()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var age = 0.0
        func write(_ name: String, _ change: JSON) throws {
            var d: JSON = ["cliSessionId": name, "title": "Far " + name, "cwd": "/Users/x/far", "sshConfig": ["sshHost": "mini"], "sshReattach": ["midTurn": true], "lastTurnEdgeAt": t0, "lastActivityAt": t0 + minute]
            d.merge(change) { $1 }
            let f = folder.appendingPathComponent("local_\(name).json")
            try JSONSerialization.data(withJSONObject: d).write(to: f)
            age += 1 // each version of the file has its own time
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: t0 / 1000 + age)], ofItemAtPath: f.path)
        }
        func see(_ minutes: Double) -> [String: Session] { Dictionary(uniqueKeysWithValues: e.collect(now: t0 + minutes * minute).sessions.map { ($0.id, $0) }) }
        try write("one", [:]); try write("here", ["sshConfig": NSNull()]); try write("away", ["isArchived": true])
        var s = see(12)
        XCTAssertEqual(Set(s.keys), ["one"], "sessions on this Mac and archived ones are not listed")
        XCTAssertEqual(s["one"]?.state, .working); XCTAssertEqual(s["one"]?.began, t0); XCTAssertEqual(s["one"]?.last, t0 + minute)
        XCTAssertEqual(s["one"]?.name, "Far one"); XCTAssertEqual(s["one"]?.project, "far"); XCTAssertEqual(s["one"]?.place, .claudeApp)
        // Half a file: the last good answer stays.
        try Data("{".utf8).write(to: folder.appendingPathComponent("local_one.json"))
        XCTAssertEqual(see(13)["one"]?.state, .working)
        try write("one", ["sshReattach": NSNull()])
        XCTAssertEqual(see(14)["one"]?.state, .working, "connecting again is not the end")
        try write("one", ["sshReattach": ["midTurn": false], "lastTurnEdgeAt": t0 + 20 * minute, "lastActivityAt": t0 + 20 * minute])
        s = see(21)
        XCTAssertEqual(s["one"]?.state, .finished); XCTAssertEqual(s["one"]?.took, 20 * minute)
        try write("one", ["sshReattach": NSNull(), "lastTurnEdgeAt": t0 + 20 * minute, "lastActivityAt": t0 + 20 * minute])
        XCTAssertEqual(see(22)["one"]?.took, 20 * minute, "a later version of the record keeps it")
        try write("lost", [:])
        XCTAssertNotNil(see(60)["lost"]); XCTAssertNil(see(125)["lost"], "a lost connection does not work forever")
        // The same session with a log here: the newer one counts, and never both.
        try append("claude/projects/a/both.jsonl", [reply(t0 - minute, id: "m1", output: 5, stop: "end_turn", session: "both")])
        try write("both", [:])
        XCTAssertEqual(see(2)["both"]?.state, .working)
        try append("claude/projects/a/both.jsonl", [reply(t0 + 2 * minute, id: "m2", output: 5, stop: "end_turn", session: "both")])
        XCTAssertEqual(see(3)["both"]?.state, .finished)
    }

    func testLongRuns() {
        var runs = LongRuns(), t = 1e12, awake = 5e6, list: [Session] = []
        func work(_ id: String, began: Double? = nil) -> Session { var s = Session(id: id, provider: .claude, project: id, state: .working, detail: "Working", since: t, last: t); s.began = began ?? t; return s }
        /// Time goes by, with signs of life every minute unless told otherwise.
        func pass(_ minutes: Int, alive: Set<String>? = nil, sleep: Double = 0) {
            t += sleep * minute
            for _ in 0..<minutes {
                t += minute; awake += minute
                for i in list.indices where alive?.contains(list[i].id) ?? true { list[i].last = t }
                runs.look(&list, now: t, awake: awake)
            }
        }
        func news(_ first: Double = 10) -> String? { runs.news(list, first: first * minute).map { "\($0.title): \($0.text)" } }
        list = [work("a")]; runs.look(&list, now: t, awake: awake)
        pass(9); XCTAssertNil(news())
        pass(1); XCTAssertNil(runs.news(list, first: 0)); XCTAssertEqual(news(), "a: Still at it after 10 min."); XCTAssertNil(news())
        // Sleeping does not count, and neither does waiting for an answer.
        pass(5, sleep: 480); XCTAssertEqual(list[0].ran, 15 * minute); XCTAssertNil(news())
        list[0].state = .needs; list[0].since = t; pass(40); XCTAssertEqual(list[0].ran, 15 * minute); XCTAssertNil(news())
        list[0].state = .working; list[0].since = t; pass(1); XCTAssertEqual(list[0].age(at: t), "15 min")
        pass(15); XCTAssertEqual(news(), "a: Still at it after 30 min.")
        pass(29); XCTAssertNil(news()); pass(1); XCTAssertEqual(news(), "a: Still at it after 1 h 0 min.")
        pass(59); XCTAssertNil(news()); pass(1); XCTAssertEqual(news(), "a: Still at it after 2 h 0 min.")
        // The next piece of work starts from zero.
        list = [work("a")]; pass(9); XCTAssertNil(news())

        // Silence is told once, together with the time, and again only after new signs of life.
        list = [work("b")]; pass(9, alive: []); XCTAssertNil(news())
        pass(1, alive: []); XCTAssertEqual(news(), "b: I’ve heard nothing for 10 min. It may just be busy. Want to look?")
        pass(15, alive: []); XCTAssertNil(news()); pass(1); XCTAssertNil(news())
        pass(10, alive: []); XCTAssertEqual(news()?.contains("nothing for 10 min"), true)
        // Silent overnight only because the Mac slept.
        list = [work("c")]; pass(1); pass(2, alive: [], sleep: 600); XCTAssertNil(news())

        // Three that get long one after another: one bubble, then one for all.
        runs = LongRuns(); list = [work("x")]; pass(2); list.append(work("y")); pass(1); list.append(work("z")); pass(7)
        XCTAssertEqual(news(), "x: Still at it after 10 min."); pass(3); XCTAssertNil(news())
        pass(2); XCTAssertEqual(news(), "3 tasks are still running: The longest: x, 15 min."); pass(5); XCTAssertNil(news())
        // Muted ones are left out by whoever asks.
        XCTAssertNil(runs.news([], first: 10 * minute))

        // Blobkin starts in the middle: the start is known, and it says so once.
        runs = LongRuns(); list = [work("late", began: t - 47 * minute)]; runs.look(&list, now: t, awake: awake)
        XCTAssertEqual(news(20), "late: Still at it after 47 min."); XCTAssertNil(news(20))
        XCTAssertEqual([9, 10, 29, 30, 59, 60, 130].map { LongRuns.mark($0 * minute, first: 10 * minute) / minute }, [0, 10, 10, 30, 30, 60, 120])
        XCTAssertEqual([19, 20, 31].map { LongRuns.mark($0 * minute, first: 20 * minute) / minute }, [0, 20, 30])
        // Codex has no known start: the same work goes on after a question.
        runs = LongRuns(); list = [work("d")]; list[0].began = nil; pass(4)
        list[0].state = .needs; list[0].since = t; pass(3); list[0].state = .working; list[0].since = t; pass(3); XCTAssertEqual(list[0].ran, 6 * minute)
    }
}
