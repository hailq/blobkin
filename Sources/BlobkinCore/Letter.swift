import Foundation

/// What someone writes to the person who makes Blobkin. It only gets ready here: nothing is sent until they press Send
/// in their own mail app, or post it on GitHub themselves.
public struct Letter: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case love, wish, broken
        public var id: String { rawValue }
        public var title: String { switch self { case .love: "I love…"; case .wish: "I wish…"; case .broken: "It’s broken" } }
        public var prompt: String {
            switch self {
            case .love: "What makes you smile?"
            case .wish: "What should I do, wear or say?"
            case .broken: "What happened, and what did you expect?"
            }
        }
        public var subject: String { switch self { case .love: "Something I love about Blobkin"; case .wish: "A wish for Blobkin"; case .broken: "Something is wrong with Blobkin" } }
    }
    /// The Mac, for finding a problem. Nothing about projects, tokens or places.
    public struct Details: Equatable, Sendable {
        public var version: String, mac: String
        public init(version: String, mac: String) { self.version = version; self.mac = mac }
        public var words: String { "Blobkin \(version), \(mac)" }
    }
    public static let address = "hello@blobkin.app"
    /// Enough for a good letter, and short enough for a web address.
    public static let longest = 600

    public var kind = Kind.love, text = "", details: Details?
    public init(kind: Kind = .love, text: String = "", details: Details? = nil) { self.kind = kind; self.text = text; self.details = details }

    private var words: String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longest)) }
    public var ready: Bool { !words.isEmpty }
    /// Only a problem needs to know about the Mac.
    private var about: Details? { kind == .broken ? details : nil }
    /// All there is in it. What the page shows is what goes out.
    public var body: String { [words, about?.words].compactMap { $0 }.joined(separator: "\n\n") }

    public var mail: URL { URL(string: "mailto:\(Self.address)?subject=\(Self.safe(kind.subject))&body=\(Self.safe(body.replacingOccurrences(of: "\n", with: "\r\n")))")! }
    /// The form on GitHub, filled in. Its fields are named in `.github/ISSUE_TEMPLATE`. Nil for praise, which is no issue.
    public var issue: URL? {
        let fields: [(String, String)]
        switch kind {
        case .love: return nil
        case .wish: fields = [("template", "idea.yml"), ("idea", words)]
        case .broken: fields = [("template", "bug.yml"), ("what", words)] + (about.map { [("version", $0.version), ("mac", $0.mac)] } ?? [])
        }
        return URL(string: "https://github.com/hailq/blobkin/issues/new?" + fields.map { "\($0)=\(Self.safe($1))" }.joined(separator: "&"))
    }
    private static func safe(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))! }
}

/// "Am I a good blob?" Pip asks on one single day, and never again.
public enum Opinion: Equatable, Sendable {
    case open, asked(Millis), answered

    /// `today` is when this day began.
    public func asks(days: Int, today: Millis) -> Bool {
        switch self {
        case .open: days > 7
        case .asked(let day): day == today
        case .answered: false
        }
    }
    /// How it is kept: nothing yet, the day, or -1.
    public init(_ n: Double) { self = n == 0 ? .open : n < 0 ? .answered : .asked(n) }
    public var number: Double { switch self { case .open: 0; case .asked(let d): d; case .answered: -1 } }
}
