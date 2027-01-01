import Foundation

/// Everything Pip can do, for its book of tricks and for the present after an update.
/// A new feature needs one case here, with the version it came with.
public enum Trick: String, CaseIterable, Identifiable, Sendable {
    case boop, shake, edge, cookie, focus, workout, mute, watch, weather, far, letter
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .boop: "Ask me"
        case .shake: "Shake me"
        case .edge: "Peekaboo"
        case .cookie: "Feed me"
        case .focus: "Focus timer"
        case .workout: "Workouts"
        case .mute: "Mute"
        case .watch: "Long tasks"
        case .weather: "Weather"
        case .far: "Far away"
        case .letter: "Write me"
        }
    }
    public var text: String {
        switch self {
        case .boop: "Click me on your desktop. I tell you what’s going on, and more with every click."
        case .shake: "Am I in your way? Shake the pointer over me, and I hop to a better corner."
        case .edge: "Drag me to the left or right side of the screen. I hide there and only look out."
        case .cookie: "Right-click me and choose “Give a Cookie”. Then drag it to my mouth."
        case .focus: "Right-click me and choose “Focus”. Only questions get through until the time is up."
        case .workout: "I train while your AI works. Sessions of 10 minutes or more make me stronger."
        case .mute: "Too much news from one project? Click the little bell next to its session."
        case .watch: "When a task takes long, I look at my watch and tell you. You choose when in Settings."
        case .weather: "I dress for the weather where you are. Rain? Umbrella!"
        case .far: "When the Claude app works on another computer, I keep an eye on that session, too."
        case .letter: "Love something? Miss something? Write a letter, and it goes to the person who makes me."
        }
    }
    /// What Pip says while it shows the trick.
    public var line: String {
        switch self {
        case .boop: "Click me again, I know more!"
        case .shake: "That’s how I make room. Now you: shake the pointer over me!"
        case .edge: "You can’t see me! A click brings me back."
        case .cookie: "Drag the cookie to my mouth, or just click it."
        case .focus: "Glasses on! Right-click me to choose 15, 25 or 50 minutes."
        case .workout: "One more rep! I lift while a session edits files."
        case .mute: "Click the little bell next to a session, and I ignore its project."
        case .watch: "Still at it! That’s what I say when a task takes long."
        case .weather: "I’m dressed for the weather outside."
        case .far: "Sessions on another computer are in my list, too. I tell you when they finish."
        case .letter: "A letter? For me?"
        }
    }
    /// The version it came with. Nil for tricks from before the present was invented.
    var since: String? { switch self { case .watch, .weather, .far: "0.16"; case .letter: "0.17"; default: nil } }
    /// Whoever has this sticker has done it already.
    public var sticker: Sticker? { switch self { case .boop: .boop; case .shake: .shoo; case .edge: .peek; case .cookie: .cookie; case .focus: .focus; case .workout: .sweat; default: nil } }

    /// What came after `old`, up to `now`. Three at most: nobody reads more.
    public static func new(since old: String, now: String) -> [Trick] {
        Array(allCases.filter { t in t.since.map { newer($0, than: old) && !newer($0, than: now) } ?? false }.prefix(3))
    }
    /// 0.10 is newer than 0.9. Endings like "-preview" do not count.
    static func newer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { (s.split(separator: "-").first ?? "").split(separator: ".").map { Int($0) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }
        return false
    }
}
