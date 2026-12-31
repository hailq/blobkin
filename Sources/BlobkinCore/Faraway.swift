import Foundation
import BlobkinNotes

/// Sessions the Claude app runs on another computer over SSH. Their logs are over there, but the app keeps a small record of
/// each session on this Mac. The format is not documented: when it changes, these sessions are simply missing.
/// The records tell when a turn began and ended, not what Claude is doing or whether it has a question.
final class Faraway {
    private struct Seen { var stamp: Date; var session: Session? }
    private var seen: [String: Seen] = [:]
    private let folder: String
    init(folder: String) { self.folder = folder }

    func scan(since: Date) {
        let files = FileManager.default
        func inside(_ f: String) -> [String] { ((try? files.contentsOfDirectory(atPath: f)) ?? []).map { f + "/" + $0 } }
        var next: [String: Seen] = [:]
        for f in inside(folder).flatMap(inside).flatMap(inside) where f.hasSuffix(".json") && (f as NSString).lastPathComponent.hasPrefix("local_") {
            guard let stamp = (try? files.attributesOfItem(atPath: f))?[.modificationDate] as? Date, stamp >= since else { continue }
            if let old = seen[f], old.stamp == stamp { next[f] = old; continue }
            // Half written, perhaps. The old answer is good until the next look.
            guard let raw = files.contents(atPath: f), let d = (try? JSONSerialization.jsonObject(with: raw)) as? JSON else { next[f] = seen[f]; continue }
            next[f] = Seen(stamp: stamp, session: Self.session(d, before: seen[f]?.session))
        }
        seen = next
    }

    private static func session(_ d: JSON, before: Session?) -> Session? {
        guard d.object("sshConfig") != nil, d["isArchived"] as? Bool != true, let id = d.text("cliSessionId") else { return nil }
        // The edge is where the last turn began, or where it ended.
        let edge = d.number("lastTurnEdgeAt"), before = before?.id == id ? before : nil
        // While the app connects again the mark may be missing. The turn is only over once its edge has moved.
        let working = d.object("sshReattach")?["midTurn"] as? Bool == true || before?.state == .working && before?.since == edge
        guard edge > 0 else { return nil }
        var s = Session(id: id, provider: .claude, project: d.text("cwd").map(projectName) ?? "Unknown", state: working ? .working : .finished,
                        detail: working ? "Working on another computer" : "Finished", since: edge, last: max(edge, d.number("lastActivityAt")), place: .claudeApp)
        s.title = d.text("title"); s.away = true
        if working { s.began = edge }
        // Only known when Blobkin saw it work.
        else if let before { s.took = before.state == .working ? edge - before.since : before.since == edge ? before.took : nil }
        return s
    }

    func sessions(now: Millis) -> [Session] {
        // A lost connection leaves the record as it was, so without a sign of life it does not count as working for long.
        seen.values.compactMap(\.session).filter { now - $0.last < ($0.state == .working ? 2 : 8) * hour }
    }
}
