import Foundation
import BlobkinNotes

/// The link that opens one session in its app, instead of only the app.
public enum Doorway {
    public static let claudeRecords = NSHomeDirectory() + "/Library/Application Support/Claude/claude-code-sessions"

    /// Nil when there is no such link, like for terminals. Then the app itself has to do.
    public static func link(_ s: Session, records: String = claudeRecords) -> URL? {
        switch s.place {
        // Documented by OpenAI: codex://threads/<thread id>
        case .codexApp: return UUID(uuidString: s.id).flatMap { _ in URL(string: "codex://threads/\(s.id)") }
        // What the Claude app's own Dock menu uses. It is not documented, so it may stop working one day; the app still opens then.
        case .claudeApp: return record(s.id, in: records).flatMap { URL(string: "claude://code/continue?session=\($0)") }
        case .terminal, nil: return nil
        }
    }

    /// The Claude app gives a session its own id and notes next to it which log belongs to it.
    private static func record(_ id: String, in folder: String) -> String? {
        let files = FileManager.default
        func inside(_ f: String) -> [String] { ((try? files.contentsOfDirectory(atPath: f)) ?? []).map { f + "/" + $0 } }
        var best: (id: String, at: Double)?
        for f in inside(folder).flatMap(inside).flatMap(inside) where f.hasSuffix(".json") && (f as NSString).lastPathComponent.hasPrefix("local_") {
            guard let raw = files.contents(atPath: f), raw.range(of: Data(id.utf8)) != nil, let d = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
                  d["cliSessionId"] as? String == id, let own = d["sessionId"] as? String,
                  own.range(of: "^local_[A-Za-z0-9-]{1,64}$", options: .regularExpression) != nil else { continue }
            let at = d["lastActivityAt"] as? Double ?? 0
            if best == nil || at > best!.at { best = (own, at) }
        }
        return best?.id
    }
}
