import AppKit
import BlobkinCore
import SwiftUI

/// Remembers how strong Pip is and what it trains right now.
@MainActor
final class Gym: NSObject, ObservableObject {
    @Published private(set) var muscle = Muscle()
    @Published private(set) var workout: Workout?
    /// The build someone picked in Outfits. Nil grows along.
    @Published private(set) var chosen: Build?
    private var coach = Coach()
    private let keep: Bool
    var onChange: () -> Void = {}

    /// Previews open every build and have a menu to try the workouts, so nobody has to train for days to see them.
    static let preview = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?.hasSuffix("-preview") == true
    private var tried: (workout: Workout?, until: Date)?

    init(keep: Bool) {
        self.keep = keep
        super.init()
        let u = UserDefaults.standard
        if keep, let d = u.data(forKey: Key.muscle), let m = try? JSONDecoder().decode(Muscle.self, from: d) { muscle = m }
        if keep { chosen = (u.object(forKey: Key.build) as? Int).flatMap(Build.init) }
        if let n = number("--trained") { muscle = Muscle(workouts: Int(n)) }
        if let b = option("--build") { chosen = Build.allCases.first { $0.title.lowercased() == b } }
    }

    var build: Build { chosen.map { Self.preview || option("--build") != nil ? $0 : min($0, muscle.build) } ?? muscle.build }
    func locked(_ b: Build) -> Bool { b > muscle.build && !Self.preview }
    func choose(_ b: Build) {
        // The strongest one keeps growing.
        chosen = b == muscle.build ? nil : b
        if keep { if let chosen { UserDefaults.standard.set(chosen.rawValue, forKey: Key.build) } else { UserDefaults.standard.removeObject(forKey: Key.build) } }
        onChange()
    }

    func look(_ store: Store) {
        guard let s = store.snapshot else { return }
        var next = coach.pick(store.visible, at: Date())
        if let w = option("--workout") { next = Workout(rawValue: w) }
        if let t = tried { if t.until > Date() { next = t.workout } else { tried = nil } }
        if next != workout { workout = next }
        var m = muscle
        m.train(store.heard, met: (UserDefaults.standard.object(forKey: Key.born) as? Date ?? Date()).timeIntervalSince1970 * 1000, at: store.now)
        set(m)
    }
    func shown() { var m = muscle; m.show(); set(m) }
    private func set(_ m: Muscle) {
        guard m != muscle else { return }
        muscle = m
        if keep, let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: Key.muscle) }
    }
    /// The next build and how far it is, for Outfits.
    func words(at now: Millis) -> String {
        let today = muscle.today(at: now), left = muscle.missing
        let start = "I train while your AI works. Every session of 10 minutes or more is a workout"
        if today >= Muscle.daily { return "\(start). Three today, that’s enough for me!" }
        if muscle.risk(at: now) != nil, build == muscle.build { return "\(start). One today, or I’m only \(muscle.risk(at: now)!.title.lowercased()) tomorrow." }
        return left.map { "\(start): \($0) more until I’m \(Build(rawValue: muscle.build.rawValue + 1)!.title.lowercased()). A day off costs one." } ?? "\(start). A day off costs one."
    }

    // MARK: Only in previews

    var trying: Bool { tried != nil }
    var onTry: () -> Void = {}
    func stop() { tried = nil }
    func addItems(to m: NSMenu) {
        guard Self.preview else { return }
        let sub = NSMenu()
        for (i, w) in Workout.allCases.enumerated() { let x = sub.addItem(withTitle: w.title, action: #selector(attempt), keyEquivalent: ""); x.target = self; x.tag = i }
        m.addItem(withTitle: "Try a Workout (Preview)", action: nil, keyEquivalent: "").submenu = sub
    }
    @objc private func attempt(_ i: NSMenuItem) {
        onTry()
        tried = (Workout.allCases[i.tag], Date() + 60)
        onChange()
        DispatchQueue.main.asyncAfter(deadline: .now() + 60.5) { [weak self] in self?.onChange() }
    }
}

/// Soft to Mighty. What is there can be worn, like a hat.
struct BuildPicker: View {
    @ObservedObject var store: Store
    @ObservedObject var gym: Gym
    @AppStorage(Key.friend) private var friend = Friend.blob
    @AppStorage(Key.coat) private var coat = Coat.mint

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(Build.allCases) { b in
                    let locked = gym.locked(b), on = gym.build == b
                    Button { gym.choose(b) } label: {
                        VStack(spacing: 1) {
                            Canvas { g, s in Blob(friend: friend, mood: .happy, coat: coat, build: b, flex: true).draw(g, in: CGRect(origin: .zero, size: s)) }.frame(height: 58).opacity(locked ? 0.35 : 1)
                            Text(b.title).font(.pip(12, .semibold))
                            Text(locked ? "\(b.needs) workouts" : on ? "That’s me" : " ").font(.pip(10)).foregroundStyle(Look.soft).lineLimit(1).fixedSize()
                        }
                        .padding(.vertical, 6).frame(maxWidth: .infinity).background(Look.tile, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Look.hot : .clear, lineWidth: 2.5)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(locked).accessibilityLabel(locked ? "\(b.title), needs \(b.needs) workouts" : b.title).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text(gym.words(at: store.now)).font(.pip(12)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
}
