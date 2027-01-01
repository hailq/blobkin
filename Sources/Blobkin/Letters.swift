import AppKit
import BlobkinCore
import SwiftUI

/// The letter someone is writing, and the question whether Pip does a good job. Neither is sent by Blobkin itself.
@MainActor
final class Post: ObservableObject {
    enum Way { case mail, github, copy }
    /// Kept while Blobkin runs, because a click outside closes the window.
    @Published var letter = Letter()
    @Published var withDetails = true
    /// Where the letter went. Nil while it is being written.
    @Published private(set) var ready: Way?
    @Published private(set) var opinion: Opinion
    private(set) var rehearsed = false
    private let keep: Bool

    static let yes = "Yes!", soSo = "Could be better"
    static var question: String { "Am I a good \(Friend.chosen.title.lowercased())?" }

    /// Tests: --opinion asks, and --kind and --letter start a letter.
    init(keep: Bool) {
        self.keep = keep
        opinion = keep ? Opinion(UserDefaults.standard.double(forKey: Key.opinion)) : args.contains("--opinion") ? .open : .answered
        if !keep { letter = Letter(kind: option("--kind").flatMap(Letter.Kind.init) ?? .love, text: option("--letter") ?? "") }
    }

    /// The letter as it goes out.
    var whole: Letter { var l = letter; l.details = withDetails ? Self.details : nil; return l }
    func send(_ w: Way) {
        let l = whole
        guard l.ready else { return }
        // Without a mail app the words should not be lost.
        var way = w
        switch w {
        case .mail: if !open(l.mail) { way = .copy }
        case .github: if !(l.issue.map(open) ?? false) { way = .copy }
        case .copy: break
        }
        if way == .copy, keep { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(l.body, forType: .string) }
        ready = way
    }
    private func open(_ u: URL) -> Bool { if !keep { print("would open \(u.absoluteString)"); return true }; return NSWorkspace.shared.open(u) }
    func edit() { ready = nil }
    func done() { letter = Letter(); ready = nil; withDetails = true }

    static let details: Letter.Details = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        var arm: Int32 = 0, size = MemoryLayout<Int32>.size
        sysctlbyname("hw.optional.arm64", &arm, &size, nil, 0)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "test"
        return Letter.Details(version: version, mac: "macOS \(v.majorVersion).\(v.minorVersion)\(v.patchVersion > 0 ? ".\(v.patchVersion)" : ""), \(arm == 1 ? "Apple silicon" : "Intel")")
    }()

    // MARK: Am I a good blob?

    private static var today: Millis { Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000 }
    var asks: Bool { opinion.asks(days: rehearsed ? 100 : Together.days, today: Self.today) }
    func asked() { if opinion == .open { set(.asked(Self.today)) } }
    func answer(good: Bool) {
        set(.answered)
        if !letter.ready { letter.kind = good ? .love : .wish } // never changes what someone began to write
        ready = nil
    }
    func never() { set(.answered) }
    func rehearse() { rehearsed = true; opinion = .open }
    private func set(_ o: Opinion) { opinion = o; if keep { UserDefaults.standard.set(o.number, forKey: Key.opinion) } }
}

struct OpinionCard: View {
    @ObservedObject var post: Post
    @Binding var page: Page
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Post.question).font(.pip(13, .semibold))
            HStack(spacing: 6) {
                Pill(Post.yes, hot: true) { post.answer(good: true); page = .letter }
                Pill(Post.soSo) { post.answer(good: false); page = .letter }
                Spacer(minLength: 0)
                Button { post.never() } label: { Text("Don’t ask").font(.pip(12, .medium)).foregroundStyle(Look.ink).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Look.butter, in: RoundedRectangle(cornerRadius: 16))
        .onAppear { post.asked() }
    }
}

struct StarLink: View {
    var text: String
    var body: some View {
        Link(destination: URL(string: "https://github.com/hailq/blobkin")!) {
            HStack(spacing: 6) {
                Image(systemName: "star.fill").font(.system(size: 11, weight: .bold))
                Text(text).font(.pip(13, .semibold)).lineLimit(1)
            }
            .foregroundStyle(Color(0x43203f)).frame(maxWidth: .infinity, minHeight: 28).background(Color(0xffd166), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).help("Do you like Pip? A star helps others find it")
    }
}

/// Paper with a striped airmail border, and its envelope.
enum Stationery {
    static let pink = Color(0xef6f8f), blue = Color(0x6f9fe8)

    static func envelope(_ g: Pen, _ r: CGRect) {
        var g = g
        g.translateBy(x: r.minX, y: r.minY); g.scaleBy(x: r.width / 60, y: r.height / 42)
        func fill(_ d: String, _ c: UInt32) { g.fill(Path(svg: d), with: .color(Color(c))) }
        g.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 60, height: 42), cornerRadius: 6), with: .color(Color(0xfff8f3)))
        g.stroke(Path(svg: "M4 38L23 20M56 38L37 20"), with: .color(Color(0xe3b5aa)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        fill("M2 3Q3 0 6 0H54Q57 0 58 3L34 24Q30 27 26 24Z", 0xffdccf)
        g.stroke(Path(roundedRect: CGRect(x: 1, y: 1, width: 58, height: 40), cornerRadius: 5), with: .color(Color(0xe3b5aa)), style: StrokeStyle(lineWidth: 2))
        fill("M30 31C18 23 21 14 26.500 15Q29 15.500 30 18Q31 15.500 33.500 15C39 14 42 23 30 31Z", 0xef6f8f)
    }
}
private struct Airmail: ViewModifier {
    func body(content: Content) -> some View {
        let edge = RoundedRectangle(cornerRadius: 14).inset(by: 2)
        content.background(Look.tile, in: RoundedRectangle(cornerRadius: 14))
            .overlay { edge.stroke(Stationery.pink, style: StrokeStyle(lineWidth: 4, dash: [9, 27])) }
            .overlay { edge.stroke(Stationery.blue, style: StrokeStyle(lineWidth: 4, dash: [9, 27], dashPhase: 18)) }
    }
}

struct LetterPage: View {
    @ObservedObject var store: Store
    @ObservedObject var post: Post
    @Binding var page: Page

    var body: some View {
        Group { if let w = post.ready { Posted(post: post, way: w, page: $page) } else { paper } }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .onAppear { store.tricks.know(.letter) }
    }
    private var paper: some View {
        let kind = post.letter.kind, ready = post.letter.ready
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Letter.Kind.allCases) { k in
                    Button { post.letter.kind = k } label: {
                        Text(k.title).font(.pip(13, .semibold)).lineLimit(1).frame(maxWidth: .infinity, minHeight: 30)
                            .foregroundStyle(k == kind ? Look.card : Look.ink).background(k == kind ? Look.ink : Look.tile, in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(k == kind ? .isSelected : [])
                }
            }
            ZStack(alignment: .topLeading) {
                if post.letter.text.isEmpty { Text(kind.prompt).font(.pip(14)).foregroundStyle(Look.soft).padding(.horizontal, 5).allowsHitTesting(false).accessibilityHidden(true) }
                Writing(text: $post.letter.text, label: kind.prompt)
            }
            .padding(.horizontal, 10).padding(.vertical, 13).frame(maxHeight: .infinity).modifier(Airmail())
            if kind == .broken {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Add this about my Mac").font(.pip(13, .semibold))
                        Text(Post.details.words).font(.pip(12)).foregroundStyle(Look.soft).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    Toggle("Add this about my Mac", isOn: $post.withDetails).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Color(0x2b8f6c))
                }
                .padding(.horizontal, 4)
            }
            HStack(spacing: 6) {
                Group {
                    Pill("Write an email", hot: true) { post.send(.mail) }
                    if kind != .love { Pill("Post on GitHub") { post.send(.github) } }
                }
                .disabled(!ready).opacity(ready ? 1 : 0.6)
                if kind == .love { StarLink(text: "Star on GitHub") } else { Spacer(minLength: 0) }
                Button { post.send(.copy) } label: { Image(systemName: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.ink).frame(width: 30, height: 28).background(Look.tile, in: Capsule()).contentShape(Capsule()) }
                    .buttonStyle(.plain).help("Copy the letter").accessibilityLabel("Copy the letter").disabled(!ready).opacity(ready ? 1 : 0.6)
            }
            Text(kind == .love ? "Your mail app opens with the letter. Nothing is sent until you press Send there." : "Nothing is sent until you press Send in your mail app. On GitHub everyone can read it, and you need an account.")
                .font(.pip(11)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The letter is in the mail app, on GitHub or on the clipboard. The last step is not Blobkin's.
private struct Posted: View {
    @ObservedObject var post: Post
    var way: Post.Way
    @Binding var page: Page
    @AppStorage(Key.quiet) private var quiet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flown = false

    var body: some View {
        let words: (String, String) = switch way {
        case .mail: ("One more step", "Your letter waits in your mail app. Press Send there, and it’s on its way.")
        case .github: ("One more step", "Your letter waits in your browser. Press Create there to post it.")
        case .copy: ("Copied!", "Paste it into an email to \(Letter.address).")
        }
        VStack(spacing: 10) {
            Canvas { g, s in Stationery.envelope(Pen(g), CGRect(origin: .zero, size: s)) }.frame(width: 100, height: 70)
                .rotationEffect(.degrees(flown ? -6 : 10)).offset(x: flown ? 0 : -90, y: flown ? 0 : 40).opacity(flown ? 1 : 0).accessibilityHidden(true)
                .onAppear { if quiet || reduceMotion { flown = true } else { withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { flown = true } } }
            Text(words.0).font(.pip(16, .bold)).accessibilityAddTraits(.isHeader)
            Text(words.1).font(.pip(13)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            HStack(spacing: 6) {
                Pill("Done", hot: true) { post.done(); page = .home }
                Pill("Back to my letter") { post.edit() }
            }
            if way != .copy {
                Button { post.send(.copy) } label: { Text("Nothing opened? Copy it").underline().font(.pip(12, .medium)).foregroundStyle(Look.soft).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A place to write several lines. SwiftUI's own one cannot lose its white background before macOS 13,
/// and an app without an Edit menu has to take care of copy and paste itself.
private struct Writing: NSViewRepresentable {
    @Binding var text: String
    var label: String

    final class Field: NSTextView {
        override func performKeyEquivalent(with e: NSEvent) -> Bool {
            let keys = e.modifierFlags.intersection([.command, .shift, .option, .control])
            guard window?.firstResponder === self, let c = e.charactersIgnoringModifiers?.lowercased() else { return super.performKeyEquivalent(with: e) }
            switch (keys, c) {
            case (.command, "x"): cut(nil)
            case (.command, "c"): copy(nil)
            case (.command, "v"): pasteAsPlainText(nil)
            case (.command, "a"): selectAll(nil)
            case (.command, "z"): undoManager?.undo()
            case ([.command, .shift], "z"): undoManager?.redo()
            default: return super.performKeyEquivalent(with: e)
            }
            return true
        }
    }
    @MainActor final class Keeper: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(_ t: Binding<String>) { text = t }
        func textView(_ v: NSTextView, shouldChangeTextIn r: NSRange, replacementString s: String?) -> Bool {
            guard let s, !s.isEmpty else { return true }
            let now = v.string as NSString
            guard let whole = Range(r, in: v.string).map({ v.string.replacingCharacters(in: $0, with: s) }), whole.count > Letter.longest else { return true }
            // As much of a long paste as fits.
            let room = Letter.longest - (v.string.count - now.substring(with: r).count)
            if room > 0, s.count > 1 { v.insertText(String(s.prefix(room)), replacementRange: r) } else { NSSound.beep() }
            return false
        }
        func textDidChange(_ n: Notification) { if let v = n.object as? NSTextView { text.wrappedValue = v.string } }
    }
    func makeCoordinator() -> Keeper { Keeper($text) }
    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView(), v = Field(frame: .zero)
        let plain = NSFont.systemFont(ofSize: 14)
        v.font = plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 14) } ?? plain
        v.textColor = NSColor(Look.ink); v.insertionPointColor = NSColor(Look.hot)
        v.drawsBackground = false; v.isRichText = false; v.allowsUndo = true; v.textContainerInset = .zero
        v.isVerticallyResizable = true; v.autoresizingMask = .width; v.textContainer?.widthTracksTextView = true
        v.string = text; v.delegate = context.coordinator
        s.documentView = v; s.drawsBackground = false; s.hasVerticalScroller = true; s.autohidesScrollers = true; s.scrollerStyle = .overlay
        DispatchQueue.main.async { v.window?.makeFirstResponder(v); v.setSelectedRange(NSRange(location: (v.string as NSString).length, length: 0)) }
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let v = s.documentView as? NSTextView else { return }
        v.setAccessibilityLabel(label)
        if v.string != text, !v.hasMarkedText() { v.string = text }
    }
}
