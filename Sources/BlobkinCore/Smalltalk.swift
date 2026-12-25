import CoreGraphics
import Foundation

public func ago(_ since: Millis, now: Millis) -> String {
    let m = Int(max(0, now - since) / minute)
    return m < 1 ? "just now" : m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
}
public func compact(_ n: Double) -> String { n < 1000 ? "\(Int(n))" : n < 999_500 ? "\(Int((n / 1000).rounded()))K" : String(format: "%.1fM", n / 1e6) }

/// Something Pip can tell when it is clicked.
public struct Fact: Equatable, Sendable {
    public enum Offer: Sendable { case show, open }
    public var title: String?, text: String, offer: Offer?, session: Session?
    public init(title: String? = nil, text: String, offer: Offer? = nil, session: Session? = nil) { self.title = title; self.text = text; self.offer = offer; self.session = session }
}

public enum Smalltalk {
    /// Everything worth telling, the most useful first. `s.sessions` holds only the sessions still on show.
    /// An empty list means there is nothing to say but a giggle.
    /// `focus` is the minutes left on the focus timer, `clock` writes a refill time.
    public static func facts(_ s: Snapshot, now: Millis, weather: Weather? = nil, fahrenheit: Bool = false, focus: Int? = nil, clock: (Millis) -> String) -> [Fact] {
        let asking = s.sessions.filter { $0.state == .needs && !$0.limitReached }
        let done = s.sessions.filter { $0.state == .finished }
        let busy = s.sessions.filter { $0.state == .working }.sorted { $0.since < $1.since }
        var out = asking.map { Fact(title: $0.name, text: $0.detail, offer: .show, session: $0) }
        if let focus { out.append(Fact(title: "Focusing", text: "\(focus) min left")) }
        out += done.map { Fact(title: $0.name, text: "is finished!", offer: .show, session: $0) }

        let jars = s.active.compactMap { p in s.jar(p, at: now).map { (left: $0.left(at: now), fact: cookies(p, $0, now, clock)) } }.sorted { $0.left < $1.left }
        out += jars.filter { $0.left < 20 }.map(\.fact)
        if let b = busy.first {
            let what = b.detail.prefix(1).lowercased() + b.detail.dropFirst(), time = ago(b.since, now: now)
            out.append(busy.count == 1 ? Fact(title: b.name, text: "\(b.detail), \(time)", offer: .open) : Fact(title: "\(busy.count) are busy", text: "\(b.name): \(what), \(time)", offer: .open))
        }
        // On a calm day the weather comes first.
        let sky = weather.map { w in Fact(text: w.words(fahrenheit: fahrenheit) + (w.wet || w.kind == .snow ? "" : w.rain.map { $0 >= 40 ? ". Rain today: \($0)%" : "" } ?? "")) }
        let calm = out.isEmpty
        if calm, let sky { out.append(sky) }
        out += jars.filter { $0.left >= 20 }.map(\.fact)
        let tokens = s.week.reduce(0) { $0 + $1.total }
        if tokens > 0 { out.append(Fact(title: "This week", text: "\(compact(tokens)) tokens written, \(compact(s.week.last?.total ?? 0)) today", offer: .open)) }
        if !calm, let sky { out.append(sky) }
        return out
    }

    private static func cookies(_ p: Provider, _ l: Limit, _ now: Millis, _ clock: (Millis) -> String) -> Fact {
        let left = l.left(at: now), n = Int((left / 10).rounded())
        let more = now < l.resetsAt ? ", more at \(clock(l.resetsAt))" : ""
        let text = left < 1 ? "Out of cookies" + more : left > 95 ? "The cookie jar is full" : n < 1 ? "Only crumbs left" + more : "\(n) \(n == 1 ? "cookie" : "cookies") left" + more
        return Fact(title: p.name, text: text, offer: .open)
    }

    /// Where a window of this size fits next to Pip: on the roomier side, its feet level with Pip's, all on the screen.
    public static func beside(_ pip: CGRect, _ size: CGSize, in area: CGRect) -> CGPoint {
        let left = pip.minX - area.minX > area.maxX - pip.maxX
        let x = left ? pip.minX - size.width - 8 : pip.maxX + 8
        return CGPoint(x: max(area.minX + 8, min(x, area.maxX - size.width - 8)), y: max(area.minY + 8, min(pip.minY, area.maxY - size.height - 8)))
    }
}
