import Foundation

public typealias JSON = [String: Any]

/// Milliseconds since 1970, the unit used by every log Pip reads.
public typealias Millis = Double
public let minute: Millis = 60_000, hour: Millis = 3_600_000, day: Millis = 86_400_000

/// Reads only the complete lines added to a file since the previous call.
final class Tail {
    private var offsets: [String: UInt64] = [:]

    @discardableResult
    func read(_ file: String, size: UInt64, _ onLine: (UnsafeRawBufferPointer) -> Void) -> Bool {
        var from = offsets[file] ?? 0
        if size < from { from = 0 } // file was replaced
        if size == from { return false }
        guard let handle = FileHandle(forReadingAtPath: file) else { return false }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: from)) != nil else { return false }
        var rest = Data()
        var position = from
        while position < size {
            let more = autoreleasepool { () -> Bool in
                guard let chunk = try? handle.read(upToCount: Int(min(4 << 20, size - position))), !chunk.isEmpty else { return false }
                position += UInt64(chunk.count)
                rest.append(chunk)
                var used = 0
                rest.withUnsafeBytes { bytes in
                    while used < bytes.count, let hit = memchr(bytes.baseAddress! + used, 10, bytes.count - used) {
                        let end = bytes.baseAddress!.distance(to: UnsafeRawPointer(hit))
                        if end > used { onLine(UnsafeRawBufferPointer(rebasing: bytes[used..<end])) }
                        used = end + 1
                    }
                }
                if used > 0 { rest = Data(rest.dropFirst(used)) }
                return true
            }
            if !more { break }
        }
        offsets[file] = position - UInt64(rest.count)
        return true
    }
}

struct LogFile { let path: String; let size: UInt64 }

/// All .jsonl files below a folder that changed after a moment, in a stable order.
func logFiles(in folder: String, since: Date = .distantPast) -> [LogFile] {
    guard let walk = FileManager.default.enumerator(
        at: URL(fileURLWithPath: folder), includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return [] }
    var out: [LogFile] = []
    for case let url as URL in walk where url.pathExtension == "jsonl" {
        guard let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = v.fileSize, (v.contentModificationDate ?? .now) >= since else { continue }
        out.append(LogFile(path: url.path, size: UInt64(size)))
    }
    return out.sorted { $0.path < $1.path }
}

func contains(_ line: UnsafeRawBufferPointer, _ text: StaticString) -> Bool {
    memmem(line.baseAddress!, line.count, text.utf8Start, text.utf8CodeUnitCount) != nil
}

func parse(_ line: UnsafeRawBufferPointer) -> JSON? {
    let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: line.baseAddress!), count: line.count, deallocator: .none)
    return (try? JSONSerialization.jsonObject(with: data)) as? JSON
}

extension Dictionary where Key == String, Value == Any {
    func number(_ key: String) -> Double { (self[key] as? NSNumber)?.doubleValue ?? 0 }
    func text(_ key: String) -> String? { self[key] as? String }
    func object(_ key: String) -> JSON? { self[key] as? JSON }
}

/// "2026-12-23T08:25:58.123Z" to milliseconds. Much faster than a date formatter.
func millis(_ stamp: Any?) -> Millis? {
    guard let stamp = stamp as? String else { return nil }
    let b = Array(stamp.utf8)
    guard b.count >= 20, b.last == UInt8(ascii: "Z") else { return nil }
    func n(_ from: Int, _ count: Int) -> Int { b[from..<from + count].reduce(0) { $0 * 10 + Int($1) - 48 } }
    var t = tm()
    t.tm_year = Int32(n(0, 4) - 1900); t.tm_mon = Int32(n(5, 2) - 1); t.tm_mday = Int32(n(8, 2))
    t.tm_hour = Int32(n(11, 2)); t.tm_min = Int32(n(14, 2)); t.tm_sec = Int32(n(17, 2))
    let fraction = b.count >= 24 && b[19] == UInt8(ascii: ".") ? n(20, 3) : 0
    return Double(timegm(&t)) * 1000 + Double(fraction)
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

/// Midnight at the start of a day, `back` days before the day of `now`.
public func startOfDay(_ now: Millis, back: Int = 0) -> Millis {
    let c = Calendar.current, today = c.startOfDay(for: Date(timeIntervalSince1970: now / 1000))
    return c.date(byAdding: .day, value: -back, to: today)!.timeIntervalSince1970 * 1000
}
