import Foundation

/// The small files Blobkin's helper writes. Names and states only: prompts, commands, output and paths are dropped here.
public struct Notes {
    public let folder: String
    public init(folder: String) { self.folder = folder }
    public var events: String { folder + "/events" }
    public var limits: String { folder + "/status" }

    private func object(_ data: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }

    private func makeFolder(_ path: String) {
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    /// Deletes notes nobody needs any more, also when Blobkin itself is long gone.
    private func tidy(_ path: String, olderThan days: Double, now: Date) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
            let file = path + "/" + name
            if let changed = (try? FileManager.default.attributesOfItem(atPath: file))?[.modificationDate] as? Date, now.timeIntervalSince(changed) > days * 86_400 {
                try? FileManager.default.removeItem(atPath: file)
            }
        }
    }

    public func event(_ input: Data, projectFolder: String?, now: Date = Date()) {
        guard let i = object(input), let name = i["hook_event_name"] as? String, let session = i["session_id"] as? String else { return }
        var line: [String: Any] = ["t": Int(now.timeIntervalSince1970 * 1000), "e": name, "s": session, "p": projectName(projectFolder ?? i["cwd"] as? String)]
        line["tool"] = i["tool_name"] as? String
        line["nt"] = i["notification_type"] as? String
        if name == "StopFailure" { line["err"] = i["error"] as? String }
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
        data.append(10)

        var seconds = time_t(now.timeIntervalSince1970), local = tm(), text = [CChar](repeating: 0, count: 16)
        localtime_r(&seconds, &local)
        strftime(&text, text.count, "%Y-%m-%d", &local)
        let file = events + "/" + String(cString: text) + ".jsonl"
        if !FileManager.default.fileExists(atPath: file) { makeFolder(events); tidy(events, olderThan: 3, now: now) }
        // One append per line, so sessions writing at the same moment do not mix.
        let f = open(file, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0o600)
        guard f >= 0 else { return }
        data.withUnsafeBytes { _ = write(f, $0.baseAddress, $0.count) }
        close(f)
    }

    /// Saves the plan limits, if there are any, and returns a short line to show.
    @discardableResult
    public func status(_ input: Data, now: Date = Date()) -> String {
        guard let i = object(input) else { return "" }
        let limits = i["rate_limits"] as? [String: Any]
        if let limits, let session = i["session_id"] as? String {
            let file = self.limits + "/" + (session as NSString).lastPathComponent + ".json"
            let old = FileManager.default.contents(atPath: file).flatMap(object)
            if old == nil { makeFolder(self.limits); tidy(self.limits, olderThan: 22, now: now) }
            // The line also redraws without a new reply. Only a new reply makes the reading fresh.
            let api = ((i["cost"] as? [String: Any])?["total_api_duration_ms"] as? NSNumber) ?? 0
            let t = (old?["api"] as? NSNumber) == api ? old?["t"] as? NSNumber : nil
            let note: [String: Any] = ["t": t ?? NSNumber(value: Int(now.timeIntervalSince1970 * 1000)), "api": api, "rate_limits": limits]
            if let data = try? JSONSerialization.data(withJSONObject: note) { try? data.write(to: URL(fileURLWithPath: file), options: .atomic) }
        }
        func percent(_ d: Any?, _ key: String = "used_percentage") -> String? { ((d as? [String: Any])?[key] as? NSNumber).map { "\(Int($0.doubleValue.rounded()))%" } }
        return [(i["model"] as? [String: Any])?["display_name"] as? String, percent(i["context_window"]).map { "context \($0)" },
                percent(limits?["five_hour"]).map { "5h \($0)" }, percent(limits?["seven_day"]).map { "week \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A folder's display name, without worktrees or the Claude app's own scratch folders.
public func projectName(_ cwd: String?) -> String {
    guard let cwd, !cwd.isEmpty else { return "Unknown" }
    var root = cwd.components(separatedBy: "/.claude/worktrees/")[0]
    if let r = cwd.range(of: #"^.*/scratch-[^/]+(?=/|$)"#, options: .regularExpression) { root = String(cwd[r]) }
    if cwd.contains("/scratch-workspaces/") { return "No folder (\(root.suffix(4)))" }
    if root == NSHomeDirectory() { return "Home" }
    let name = (root as NSString).lastPathComponent
    return name.isEmpty || name == "/" ? "Unknown" : name
}
