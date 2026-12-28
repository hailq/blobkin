import Foundation

/// A little memory in the album. They come from moments together, never from tokens or streaks, and none can be lost.
public enum Sticker: String, CaseIterable, Identifiable, Sendable {
    case boop, cookie, full, dizzy, shoo, peek, friends, hat
    case done, answer, both, trio, long, door, focus, deep
    case sweat, run, lift, bike, three, toned, strong, mighty
    case hello, week, month, hundred, rain, holiday, dayOff, year

    public enum Group: String, CaseIterable, Sendable { case play = "Play", work = "Work", gym = "Gym", days = "Days" }
    public var id: String { rawValue }
    public static func all(_ g: Group) -> [Sticker] { let n = Group.allCases.firstIndex(of: g)! * 8; return Array(allCases[n..<n + 8]) }

    public var title: String {
        switch self {
        case .boop: "Boop!"
        case .cookie: "Nom nom"
        case .full: "So full"
        case .dizzy: "Whoa…"
        case .shoo: "Oops, sorry"
        case .peek: "Peekaboo"
        case .friends: "All three"
        case .hat: "Hat on"
        case .done: "We did it"
        case .answer: "Good talk"
        case .both: "Two pals"
        case .trio: "Juggler"
        case .long: "Long haul"
        case .door: "Right there"
        case .focus: "Glasses on"
        case .deep: "Deep dive"
        case .sweat: "First sweat"
        case .run: "On the run"
        case .lift: "Heavy metal"
        case .bike: "Pedal power"
        case .three: "Full set"
        case .toned: "Toned"
        case .strong: "Strong"
        case .mighty: "Mighty"
        case .hello: "Hello!"
        case .week: "7 days"
        case .month: "30 days"
        case .hundred: "100 days"
        case .rain: "Rainy day"
        case .holiday: "Party time"
        case .dayOff: "Day off"
        case .year: "One year"
        }
    }
    /// How to get it, for the empty places.
    public var hint: String {
        switch self {
        case .boop: "Click me. Go on!"
        case .cookie: "Right-click me on the desktop and give me a cookie."
        case .full: "How many cookies fit in me?"
        case .dizzy: "What happens when you click me very, very fast?"
        case .shoo: "Shake the pointer over me on the desktop."
        case .peek: "Drag me to the edge of the screen."
        case .friends: "Let me be a blob, a cat and a robot."
        case .hat: "Put a hat on me in Outfits."
        case .done: "Finish a session while I’m around."
        case .answer: "Answer a question from Claude."
        case .both: "Work with Claude and Codex on the same day."
        case .trio: "Have three sessions working at once."
        case .long: "Let one session work for an hour."
        case .door: "Press “Show me” on a session."
        case .focus: "Finish a focus timer."
        case .deep: "Finish a focus timer of 50 minutes."
        case .sweat: "Finish a session of 10 minutes or more."
        case .run: "I run while a session runs commands."
        case .lift: "I lift while a session edits files."
        case .bike: "I cycle while a session searches."
        case .three: "Three workouts in one day."
        case .toned: "Train me until I’m toned."
        case .strong: "Train me until I’m strong."
        case .mighty: "Train me until I’m mighty."
        case .hello: "Say hello to me."
        case .week: "Spend 7 days with me."
        case .month: "Spend 30 days with me."
        case .hundred: "Spend 100 days with me."
        case .rain: "Pick your city in Settings and wait for rain."
        case .holiday: "Look at me when I dress up for a holiday."
        case .dayOff: "Take a day without Claude and Codex."
        case .year: "Celebrate my first birthday with me."
        }
    }
    /// What Pip remembers about it.
    public var memory: String {
        switch self {
        case .boop: "Our first boop. It still tickles."
        case .cookie: "The first cookie you gave me."
        case .full: "Three cookies in a row. Best day ever."
        case .dizzy: "You made everything spin!"
        case .shoo: "I was in your way, and I hopped."
        case .peek: "You can’t see me! Or can you?"
        case .friends: "Blob, cat or robot, it’s always me."
        case .hat: "My first hat. Don’t I look good?"
        case .done: "The first work we finished together."
        case .answer: "You had just the right answer."
        case .both: "Claude and Codex, side by side."
        case .trio: "Three at once, and nothing dropped."
        case .long: "A whole hour of work. Patience pays."
        case .door: "I showed you the way."
        case .focus: "Nobody disturbed us."
        case .deep: "50 minutes under water."
        case .sweat: "My very first workout."
        case .run: "I ran and ran, and stayed right here."
        case .lift: "One more rep! And one more."
        case .bike: "Wind in my face, all the way."
        case .three: "Three in one day. I slept so well."
        case .toned: "See that? That’s an arm!"
        case .strong: "I can open the cookie jar myself."
        case .mighty: "Thank you, coach. We did this together."
        case .hello: "The day we met."
        case .week: "Our first week."
        case .month: "A whole month of us."
        case .hundred: "Time flies with you."
        case .rain: "Good thing I had an umbrella."
        case .holiday: "We celebrated together."
        case .dayOff: "A rest day. Worth one workout!"
        case .year: "One year with you. Thank you!"
        }
    }

    /// What Pip can tell just by looking around. Everything else, like a boop, happens in the moment.
    public struct Scene: Sendable {
        public var snapshot: Snapshot, days: Int, met: Date
        public var wet = false, hat = false, holiday = false, friends = 1, focused: Int?
        public var muscle = Muscle(), training: Workout?
        public init(snapshot: Snapshot, days: Int, met: Date) { self.snapshot = snapshot; self.days = days; self.met = met }
    }
    public static func seen(in s: Scene) -> Set<Sticker> {
        var out: Set<Sticker> = [.hello]
        func add(_ x: Sticker, if ok: Bool) { if ok { out.insert(x) } }
        // Work from before we met does not count.
        let done = s.snapshot.sessions.filter { $0.state == .finished && $0.since > s.met.timeIntervalSince1970 * 1000 }
        add(.done, if: !done.isEmpty)
        add(.long, if: done.contains { ($0.took ?? 0) >= hour })
        add(.trio, if: s.snapshot.sessions.filter { $0.state == .working }.count >= 3)
        add(.both, if: s.snapshot.week.last.map { $0.claude > 0 && $0.codex > 0 } == true)
        // Yesterday, seen from today, and only for someone who works with them otherwise.
        add(.dayOff, if: s.days >= 3 && s.snapshot.week.count == 7 && s.snapshot.week[5].total == 0 && s.snapshot.week.contains { $0.total > 0 })
        add(.week, if: s.days >= 7); add(.month, if: s.days >= 30); add(.hundred, if: s.days >= 100); add(.year, if: s.days >= 366)
        add(.rain, if: s.wet); add(.hat, if: s.hat); add(.holiday, if: s.holiday); add(.friends, if: s.friends >= 3)
        // What was reached once stays in the album, also when the muscles go.
        add(.sweat, if: s.muscle.workouts > 0); add(.three, if: s.muscle.today(at: s.snapshot.at) >= Muscle.daily)
        add(.toned, if: s.muscle.build >= .toned); add(.strong, if: s.muscle.build >= .strong); add(.mighty, if: s.muscle.build >= .mighty)
        switch s.training { case .run: out.insert(.run); case .lift: out.insert(.lift); case .bike: out.insert(.bike); case nil: break }
        add(.focus, if: s.focused != nil); add(.deep, if: (s.focused ?? 0) >= 50)
        return out
    }
}

/// Knows which questions were open, to notice an answer.
public struct Questions: Sendable {
    private var open = Set<String>()
    public init() {}
    /// True when a session that had a question goes on working.
    public mutating func answered(_ sessions: [Session]) -> Bool {
        let went = sessions.contains { open.contains($0.id) && ($0.state == .working || $0.state == .finished) }
        open = Set(sessions.filter { $0.state == .needs && !$0.limitReached }.map(\.id))
        return went
    }
}

/// What is in the album, and what Pip still has to tell or show.
public struct Collection: Codable, Equatable, Sendable {
    /// When each sticker came. Names instead of cases, so an older Blobkin keeps the stickers of a newer one.
    public private(set) var got: [String: Date] = [:]
    private var told: Set<String> = [], looked: Set<String> = []
    public init() {}

    public func date(_ s: Sticker) -> Date? { got[s.id] }
    public var count: Int { Sticker.allCases.filter { got[$0.id] != nil }.count }
    /// Not looked at in the album yet.
    public var new: [Sticker] { Sticker.allCases.filter { got[$0.id] != nil && !looked.contains($0.id) } }
    /// The last one that came.
    public var latest: Sticker? { Sticker.allCases.filter { got[$0.id] != nil }.max { got[$0.id]! < got[$1.id]! } }

    @discardableResult public mutating func add(_ s: some Sequence<Sticker>, at now: Date) -> Bool {
        let more = s.filter { got[$0.id] == nil }
        more.forEach { got[$0.id] = now }
        return !more.isEmpty
    }
    /// What Pip says about stickers it has not mentioned. One sentence, however many there are.
    public var news: (title: String, text: String)? {
        let n = Sticker.allCases.filter { got[$0.id] != nil && !told.contains($0.id) && !looked.contains($0.id) }
        guard let first = n.first else { return nil }
        if told.isEmpty, looked.isEmpty { return ("I made a sticker album!", n.count == 1 ? "The first sticker is in it." : "\(n.count) stickers are in it already.") }
        return n.count == 1 ? ("A new sticker!", "“\(first.title)” is in our album.") : ("\(n.count) new stickers!", "They’re in our album.")
    }
    public mutating func tell() { told.formUnion(got.keys) }
    public mutating func look() { looked.formUnion(got.keys); tell() }
}
