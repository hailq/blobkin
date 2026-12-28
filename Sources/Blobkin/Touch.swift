import CoreGraphics

/// How Pip reacts to a click, by friend and by where the click landed.
enum Touch {
    enum Spot: String, CaseIterable { case hat, head, face, tummy }
    /// One moment of a movement. `turn` is in degrees.
    struct Pose { var x = 0.0, y = 0.0, turn = 0.0, wide = 1.0, tall = 1.0 }
    struct Move {
        var seconds: Double, stiff = false, blinks = false, poses: [Pose]
        /// Lands on another machine.
        static let swap = Move(seconds: 0.45, poses: [Pose(wide: 0.7, tall: 0.6), Pose(y: 12, wide: 0.96, tall: 1.08), Pose(wide: 1.06, tall: 0.93), Pose()])
        /// Two proud pumps.
        static let pump = Move(seconds: 1.1, poses: [Pose(), Pose(wide: 1.06, tall: 0.95), Pose(wide: 0.99, tall: 1.03), Pose(wide: 1.07, tall: 0.95), Pose(tall: 1.02), Pose()])
        /// Turns over in its sleep.
        static let stir = Move(seconds: 0.9, poses: [Pose(), Pose(wide: 1.03, tall: 0.94), Pose(turn: -2), Pose(turn: 2), Pose()])
    }

    /// `p` is measured from the bottom left corner of the desktop pet.
    @MainActor static func spot(_ p: CGPoint, hat: Bool) -> Spot {
        let k = min(Pet.size.width / Blob.box.width, (Pet.size.height - Pet.headroom) / Blob.box.height)
        let y = Blob.box.maxY - p.y / k
        return y < 58 && hat ? .hat : y < 82 ? .head : y < 132 ? .face : .tummy
    }

    @MainActor static func word(_ f: Friend, _ s: Spot, _ n: Int) -> String {
        if s == .hat, let day = Together.special { return day.title }
        let words: [String] = switch (s, f) {
        case (.hat, _): ["Good day to you!", "Careful, my hat!", "Do you like it?"]
        case (.head, .blob): ["Mmm, pats!", "That’s nice.", "More, please!"]
        case (.head, .cat): ["Purrr…", "Prrrt!", "Behind the ears, please."]
        case (.head, .robot): ["Pat received.", "Mood: 110%", "Thank you, human."]
        case (.tummy, .blob): ["Hee hee!", "That tickles!", "Wobble wobble!"]
        case (.tummy, .cat): ["Mrrrp!", "Paws off!", "Okay, one more."]
        case (.tummy, .robot): ["Beep boop!", "Tickle detected.", "Ha. Ha. Ha."]
        case (.face, .cat): ["Boop!", "Mew!", LivePip.giggle(2), "Again, again!"]
        case (.face, .robot): ["Boop!", "Bzzt!", LivePip.giggle(2), "Again, again!"]
        case (.face, .blob): (0..<4).map { LivePip.giggle($0) }
        }
        return words[n % words.count]
    }

    static func move(_ f: Friend, _ s: Spot) -> Move {
        switch (s, f) {
        case (.hat, _): // a polite bow
            return Move(seconds: 0.9, poses: [Pose(), Pose(turn: 9, tall: 0.96), Pose(turn: 9, tall: 0.96), Pose(turn: 2), Pose()])
        case (.head, .blob): // pressed down softly, twice
            return Move(seconds: 0.9, poses: [Pose(), Pose(wide: 1.06, tall: 0.88), Pose(wide: 0.99, tall: 1.02), Pose(wide: 1.05, tall: 0.9), Pose(tall: 1.01), Pose()])
        case (.head, .cat): // purring
            return Move(seconds: 1.1, poses: (0...22).map { i in i == 0 || i == 22 ? Pose() : Pose(x: i % 2 == 0 ? 1.3 : -1.3, wide: 1.02, tall: 0.96) })
        case (.head, .robot):
            return Move(seconds: 0.8, stiff: true, blinks: true, poses: [Pose(), Pose(y: -3), Pose(), Pose(y: -3), Pose()])
        case (.tummy, .blob): // jelly
            return Move(seconds: 1, poses: [Pose(), Pose(wide: 1.08, tall: 0.92), Pose(wide: 0.92, tall: 1.07), Pose(wide: 1.05, tall: 0.95), Pose(wide: 0.97, tall: 1.03), Pose(wide: 1.02, tall: 0.98), Pose()])
        case (.tummy, .cat): // jumps back a little
            return Move(seconds: 0.6, poses: [Pose(), Pose(x: -4, y: 14, turn: 6), Pose(x: -5, y: 4, turn: 3), Pose(x: -2), Pose()])
        case (.tummy, .robot): // shaken in steps
            return Move(seconds: 0.8, stiff: true, blinks: true, poses: [Pose(), Pose(turn: 5), Pose(turn: -5), Pose(turn: 5), Pose(turn: -5), Pose()])
        case (.face, _):
            return Move(seconds: 0.5, poses: [Pose(), Pose(y: 18), Pose(y: 26), Pose(y: 18), Pose()])
        }
    }
}
