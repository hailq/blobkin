import AppKit
import BlobkinCore
import SwiftUI

/// The moving picture at the top of the README, drawn picture by picture: Blobkin --movie <folder>
/// scripts/movie.sh turns the pictures into docs/pip.webp and docs/pip.gif.
@available(macOS 13, *)
enum Movie {
    static let size = CGSize(width: 900, height: 420), fps = 20.0

    private struct Shot {
        var seconds: Double, title: String, words: String, blob: (inout Blob) -> Void
        var say: Pet.Say? = nil
    }
    /// Every shot lasts whole rounds of its animation, so nothing jumps.
    private static let shots: [Shot] = [
        Shot(seconds: 2.6, title: "Claude edits files.", words: "Pip lifts weights.") { $0.mood = .focus; $0.workout = .lift },
        Shot(seconds: 2.8, title: "Claude runs commands.", words: "Pip runs, too.") { $0.mood = .focus; $0.workout = .run },
        Shot(seconds: 2.4, title: "Claude searches.", words: "Pip rides along.") { $0.mood = .focus; $0.workout = .bike },
        Shot(seconds: 3.2, title: "Claude has a question?", words: "Pip waves at you.", blob: { $0.mood = .wave }, say: Pet.Say(title: "storefront", text: "Wants to run a command", button: "Show me", session: session)),
        Shot(seconds: 2.7, title: "All done!", words: "Pip cheers with you.", blob: { $0.mood = .cheer }, say: Pet.Say(title: "storefront", text: "is finished! It took 24 min.", button: "Show me", session: session)),
        Shot(seconds: 3.0, title: "Nothing to do?", words: "Pip has free time.") { $0.mood = .happy; $0.pastime = .yoyo },
    ]
    private static let session = Session(id: "storefront", provider: .claude, project: "storefront", state: .needs, detail: "", since: 0, last: 0, place: .claudeApp)
    static var seconds: Double { shots.reduce(0) { $0 + $1.seconds } }

    /// What the made-up session writes, and when.
    private static let lines: [(at: Double, mark: String, text: String)] = [
        (-1, "›", "Give the shop a dark mode"), (0.2, "●", "Edit theme.css"), (1.4, "●", "Edit header.js"), (2.6, "●", "Run npm test"), (4.4, "", "42 passed"),
        (5.4, "●", "Search “checkout colors”"), (7.8, "?", "Run npm run build?"), (11.0, "✓", "Dark mode is ready"),
    ]

    private struct Frame: View {
        var t: Double
        var body: some View {
            var start = 0.0, i = 0
            while i < shots.count - 1, t >= start + shots[i].seconds { start += shots[i].seconds; i += 1 }
            let shot = shots[i], local = t - start, left = shot.seconds - local
            // Each shot pops in softly, but the first picture is complete: it is the one people see as a still.
            let pop = i == 0 ? 1 : min(1, local / 0.2), soft = pop * pop * (3 - 2 * pop), fade = min(soft, min(1, left / 0.1))
            var pip = Blob(mood: .happy, coat: .mint, time: local, blink: (0.9..<1.02).contains(local))
            shot.blob(&pip)
            return ZStack(alignment: .topLeading) {
                Canvas { g, s in Scene(night: false).draw(g, s) }.scaleEffect(x: -1) // the sun stays away from the words
                VStack(alignment: .leading, spacing: 2) {
                    Text(shot.title).font(.pip(30, .bold))
                    Text(shot.words).font(.pip(30, .bold)).foregroundStyle(Color(0xa51f50))
                }
                .foregroundStyle(Look.ink).opacity(fade).offset(x: 40, y: 34)
                terminal.offset(x: 40, y: 134)
                Canvas { g, s in pip.draw(g, in: CGRect(origin: .zero, size: s)) }
                    .frame(width: 330, height: 316).scaleEffect(x: 1.04 - 0.04 * soft, y: 0.9 + 0.1 * soft, anchor: .bottom).offset(x: 530, y: 92)
                if let say = shot.say {
                    Bubble(say: say) { _ in }.scaleEffect(1.12 * (0.7 + 0.3 * soft), anchor: .bottom).opacity(fade)
                        .frame(width: 330, height: 124, alignment: .bottom).offset(x: 540, y: 0)
                }
            }
            .frame(width: size.width, height: size.height).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .environment(\.colorScheme, .light)
        }
        private var terminal: some View {
            let shown = lines.filter { t >= $0.at }, from = max(0, shown.count - 6)
            return VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    ForEach([0xff9db5, 0xffd166, 0x6fd3ae] as [UInt32], id: \.self) { Circle().fill(Color($0)).frame(width: 11, height: 11) }
                    Text("storefront").font(.pip(14, .semibold)).foregroundStyle(Color(0xd9b9d3)).padding(.leading, 6)
                }
                .padding(.bottom, 4)
                ForEach(from..<shown.count, id: \.self) { i in
                    let l = shown[i], color: UInt32 = ["›": 0xff9dbb, "●": 0xb9a8f5, "?": 0xffd166, "✓": 0x6fd3ae][l.mark] ?? 0x9d82a0
                    HStack(spacing: 9) {
                        Text(l.mark).foregroundStyle(Color(color)).frame(width: 14)
                        // Written letter by letter, except what the person asked for.
                        Text(l.at < 0 ? l.text : String(l.text.prefix(Int((t - l.at) * 45)))).foregroundStyle(Color(l.mark == "" ? 0xa6ecd0 : 0xffeef0))
                    }
                    .font(.system(size: 16, weight: .medium, design: .monospaced)).frame(height: 21)
                }
                Spacer(minLength: 0)
            }
            .padding(18).frame(width: 440, height: 244, alignment: .topLeading)
            .background(Color(0x33203f), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @MainActor static func make(to folder: String, scale: CGFloat) {
        let count = Int((seconds * fps).rounded())
        for i in 0..<count {
            autoreleasepool {
                let r = ImageRenderer(content: Frame(t: Double(i) / fps)); r.scale = scale
                guard let c = r.cgImage else { print("no picture \(i)"); return }
                try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + String(format: "%04d", i) + ".png"))
            }
        }
        print("\(count) pictures, \(seconds) seconds")
    }
}
