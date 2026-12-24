import Foundation

struct Spend { var t: Millis, cost: Double }
struct Reading { var t: Millis; var windows: [String: (used: Double, resets: Millis)] }
private let kinds: [(key: String, label: String, window: Millis)] = [("five_hour", "5 hours", 5 * hour), ("seven_day", "Week", 7 * day)]

func readings(in folder: String) -> [Reading] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
    return names.sorted().compactMap { name in
        guard name.hasSuffix(".json"), let data = FileManager.default.contents(atPath: folder + "/" + name),
              let d = (try? JSONSerialization.jsonObject(with: data)) as? JSON, let limits = d.object("rate_limits") else { return nil }
        var r = Reading(t: d.number("t"), windows: [:])
        for k in kinds { if let w = limits.object(k.key) { r.windows[k.key] = (w.number("used_percentage"), w.number("resets_at") * 1000) } }
        return r
    }
}

/// An idle session can hold an old reading. Usage only grows inside a window, so the highest one is right.
func mergeLimits(_ readings: [Reading], usedAfter: (Millis) -> Bool) -> [Limit] {
    kinds.compactMap { key, label, window in
        var best: Limit?
        for r in readings {
            guard let w = r.windows[key] else { continue }
            let c = Limit(provider: .claude, label: label, used: w.used, resetsAt: w.resets, window: window, at: r.t)
            guard let b = best else { best = c; continue }
            let later = c.resetsAt - b.resetsAt
            if later > minute || (abs(later) <= minute && (c.used > b.used || (c.used == b.used && c.at > b.at))) { best = c }
        }
        if let b = best { best!.usedSince = usedAfter(b.at + 5000) }
        return best
    }
}

private func total(_ uses: [Spend], _ from: Millis, _ to: Millis) -> Double {
    uses.reduce(0) { $1.t >= from && $1.t <= to ? $0 + $1.cost : $0 }
}

/// Percent of a limit used per dollar of tokens, learned from past readings.
private func rate(_ key: String, _ window: Millis, _ readings: [Reading], _ uses: [Spend], first: Millis) -> Double? {
    var best: [(end: Millis, used: Double, t: Millis)] = []
    for r in readings {
        guard let w = r.windows[key] else { continue }
        if let i = best.firstIndex(where: { abs($0.end - w.resets) <= minute }) {
            if w.used > best[i].used || (w.used == best[i].used && r.t > best[i].t) { best[i].used = w.used; best[i].t = r.t }
        } else { best.append((w.resets, w.used, r.t)) }
    }
    let known = best.map { (end: $0.end, used: $0.used, cost: total(uses, $0.end - window, $0.t + 5000)) }.filter { $0.used >= 3 && $0.cost > 0 }
    // If the logs begin inside a window, some of its use may be missing. Prefer windows they cover.
    let whole = known.filter { first <= $0.end - window + 10 * minute }
    let pick = (whole.isEmpty ? known : whole).sorted { $0.end > $1.end }.prefix(3)
    let cost = pick.reduce(0) { $0 + $1.cost }
    return cost > 0 ? pick.reduce(0) { $0 + $1.used } / cost : nil
}

/// Carries old readings forward with the tokens used since. Real readings always win.
func estimate(_ limits: [Limit], _ readings: [Reading], _ uses: [Spend], now: Millis) -> [Limit] {
    let first = uses.map(\.t).min() ?? .infinity
    return limits.map { l in
        guard let key = kinds.first(where: { $0.label == l.label })?.key, let perDollar = rate(key, l.window, readings, uses, first: first) else { return l }
        var guess = l
        guess.at = now; guess.usedSince = false; guess.estimated = true
        // An estimate alone must never claim that the limit is reached.
        func percent(_ base: Double, _ from: Millis) -> Double { max(base, min(99, base + perDollar * total(uses, from, now))) }
        if now < l.resetsAt {
            if !l.usedSince { return l }
            guess.used = percent(l.used, l.at + 5000)
            return guess
        }
        var start = l.resetsAt
        if key == "seven_day" { while start + l.window <= now { start += l.window } }
        else {
            // A 5-hour window opens with the first message after a reset, rounded down to 10 minutes.
            var open: Millis?
            for t in uses.map(\.t).filter({ $0 >= l.resetsAt && $0 <= now }).sorted() where open == nil || t >= open! + l.window {
                open = max(l.resetsAt, (t / (10 * minute)).rounded(.down) * 10 * minute)
            }
            guard let open, now < open + l.window else { guess.used = 0; return guess }
            start = open
        }
        guess.used = percent(0, start); guess.resetsAt = start + l.window
        return guess
    }
}
