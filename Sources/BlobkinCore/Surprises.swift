import Foundation

/// A day on which Pip dresses up.
public enum SpecialDay: Equatable, Sendable {
    case birthday(years: Int), hundredDays, newYearsEve, newYear, lunarNewYear, valentine, halloween, christmas

    /// `born` is Pip's first day here. Pip's own days come before the holidays.
    public static func on(_ date: Date, born: Date?, zone: TimeZone = .current) -> SpecialDay? {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        let today = c.startOfDay(for: date)
        if let born {
            let first = c.startOfDay(for: born), years = c.component(.year, from: today) - c.component(.year, from: first)
            // Adding years turns 29 February into the 28th when it has to.
            if years > 0, c.date(byAdding: .year, value: years, to: first) == today { return .birthday(years: years) }
            if c.dateComponents([.day], from: first, to: today).day == 99 { return .hundredDays }
        }
        var moon = Calendar(identifier: .chinese); moon.timeZone = zone
        let l = moon.dateComponents([.month, .day], from: date)
        if l.month == 1, l.isLeapMonth != true, (1...3).contains(l.day ?? 0) { return .lunarNewYear }
        let d = c.dateComponents([.month, .day], from: date)
        switch (d.month!, d.day!) {
        case (12, 31): return .newYearsEve
        case (1, 1): return .newYear
        case (2, 14): return .valentine
        case (10, 31): return .halloween
        case (12, 24...26): return .christmas
        default: return nil
        }
    }

    public var title: String {
        switch self {
        case .birthday: "It’s my birthday!"
        case .hundredDays: "100 days together!"
        case .newYearsEve: "Happy New Year’s Eve!"
        case .newYear: "Happy New Year!"
        case .lunarNewYear: "Happy Lunar New Year!"
        case .valentine: "Happy Valentine’s Day!"
        case .halloween: "Boo! Happy Halloween!"
        case .christmas: "Merry Christmas!"
        }
    }
    public var text: String {
        switch self {
        case .birthday(let n): n == 1 ? "One year with you already. Thank you!" : "\(n) years with you. Thank you!"
        case .hundredDays: "Time flies with you."
        case .newYearsEve: "One more sleep!"
        case .newYear: "Let’s make something good."
        case .lunarNewYear: "Luck and full cookie jars!"
        case .valentine: "You’re my favorite human."
        case .halloween: "Trick or cookie?"
        case .christmas: "Do you like my hat?"
        }
    }
}

extension SpecialDay {
    /// What is in the red envelope. One more with every click.
    public static let wishes = [
        "May your builds pass the first time.", "May your cookie jar never be empty.", "May every bug be a small one.", "May good health and good code find you.",
        "May your questions have short answers.", "May the new year bring you calm days.", "May your tests be green and your tea be hot.", "May luck sit next to you all year."
    ]
    public static func wish(_ n: Int) -> String { wishes[((n % wishes.count) + wishes.count) % wishes.count] }
}

/// Counts quick clicks. Too many in a row make Pip dizzy.
public struct Spin: Sendable {
    public static let limit = 8, gap: TimeInterval = 1
    private var clicks = 0, last = Date.distantPast
    public init() {}
    public mutating func click(at now: Date) -> Bool {
        clicks = now.timeIntervalSince(last) <= Self.gap ? clicks + 1 : 1
        last = now
        guard clicks >= Self.limit else { return false }
        clicks = 0
        return true
    }
}
