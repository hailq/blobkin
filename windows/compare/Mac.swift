import BlobkinCore
import Foundation

// The same answers as "Blobkin --dump <time> ..." of the Windows version, given by the Mac app's own logic.
struct Answer: Encodable {
    var at: Millis, mood: String, sessions: [Session], limits: [Limit], week: [DayTokens], projects: [ProjectTokens], active: [Provider], facts: [String]
}
let engine = Engine(), encoder = JSONEncoder()
for now in CommandLine.arguments.dropFirst().compactMap(Double.init) {
    let s = engine.collect(now: now)
    let facts = Smalltalk.facts(s, now: now) { "\(Int($0))" }.map { f in f.title.map { "\($0): \(f.text)" } ?? f.text }
    let a = Answer(at: s.at, mood: Mood(s, now: now).rawValue, sessions: s.sessions, limits: s.limits, week: s.week, projects: s.projects, active: s.active, facts: facts)
    print(String(data: try encoder.encode(a), encoding: .utf8)!)
}
