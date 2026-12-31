import BlobkinCore
import SwiftUI

extension Path {
    /// Builds a path from the small part of the SVG language Pip's drawings use.
    init(svg: String) {
        self.init()
        let scan = Scanner(string: svg)
        scan.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        var command: Character = "M", at = CGPoint.zero
        func n() -> CGFloat { CGFloat(scan.scanDouble() ?? 0) }
        while !scan.isAtEnd {
            let letter = scan.scanCharacters(from: .letters)
            if let c = letter?.last { command = c }
            let from = scan.currentIndex, base = command.isLowercase ? at : .zero
            func p() -> CGPoint { let x = n(); return CGPoint(x: base.x + x, y: base.y + n()) }
            switch command.uppercased() {
            case "M": at = p(); move(to: at)
            case "L": at = p(); addLine(to: at)
            case "H": at.x = base.x + n(); addLine(to: at)
            case "V": at.y = base.y + n(); addLine(to: at)
            case "Q": let c = p(); at = p(); addQuadCurve(to: at, control: c)
            case "C": let a = p(), b = p(); at = p(); addCurve(to: at, control1: a, control2: b)
            default: closeSubpath(); at = currentPoint ?? at
            }
            if letter == nil, scan.currentIndex == from { break } // not a number: stop instead of looping
        }
    }
}

extension Color {
    init(_ hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

enum Coat: String, CaseIterable, Identifiable {
    case mint, pink, lilac, butter, sky
    var id: String { rawValue }
    var body: Color { Color([.mint: 0x6fd3ae, .pink: 0xff9db5, .lilac: 0xb9a8f5, .butter: 0xffd166, .sky: 0x8cc8f5][self]!) }
    var shade: Color { Color([.mint: 0x46ad89, .pink: 0xe4708f, .lilac: 0x8f7bdb, .butter: 0xe6a93a, .sky: 0x5b9fd6][self]!) }
    var light: Color { Color([.mint: 0xa6ecd0, .pink: 0xffc9d6, .lilac: 0xd9cfff, .butter: 0xffe7a6, .sky: 0xc0e3ff][self]!) }
}

/// Who Pip is. They share the moods, colors, hats and weather clothes.
enum Friend: String, CaseIterable, Identifiable {
    case blob, cat, robot
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var outline: String {
        [.blob: "M100 34C146 34 172 74 172 118C172 160 146 178 100 178C54 178 28 160 28 118C28 74 54 34 100 34Z",
         .cat: "M100 46C146 46 170 80 170 120C170 162 144 178 100 178C56 178 30 162 30 120C30 80 54 46 100 46Z",
         .robot: "M62 44H138Q168 44 168 74V146Q168 178 136 178H64Q32 178 32 146V74Q32 44 62 44Z"][self]!
    }
    /// The part of the drawing that fills the menu bar.
    var tinyBox: CGRect {
        [.blob: CGRect(x: 4, y: 28, width: 192, height: 154), .cat: CGRect(x: 2, y: 18, width: 200, height: 164), .robot: CGRect(x: 4, y: 10, width: 192, height: 172)][self]!
    }
    /// The one chosen in Outfits.
    static var chosen: Friend { Friend(rawValue: UserDefaults.standard.string(forKey: Key.friend) ?? "") ?? .blob }
}

/// Draws Pip. `time` moves the animation; nil gives a still picture.
struct Blob {
    var friend = Friend.blob
    var mood: Mood, coat: Coat, time: Double? = nil, hop: Double = 0
    /// Menu bar size: bolder features, no small details.
    var tiny = false
    var hat = Hat.none, weather: Weather? = nil
    /// Eyes shut or open. Nil lets `time` decide.
    var blink: Bool? = nil
    /// Too many clicks: spirals for eyes and stars around the head. One round takes `spin` seconds.
    var dizzy = false
    static let spin = 1.2
    /// A cookie comes near, or is being eaten. Eating takes `meal` seconds.
    /// `blow` is the party horn, which takes `toot` seconds.
    enum Mouth { case open, munch, blow }
    var mouth: Mouth? = nil
    static let meal = 2.1, toot = 2.4
    /// New Year: the number on the top hat, and the red envelope while a hand is free.
    var year: Int? = nil, envelope: Envelope? = nil
    /// Leaning in from the edge of the screen, in degrees.
    var lean = 0.0
    /// In the air there is no shadow under the feet.
    var aloft = false
    var build = Build.soft, workout: Workout? = nil
    /// Shows its muscles.
    var flex = false
    /// Looks at its wristwatch, because something takes long.
    var watch = false
    /// Reading, dancing and so on. `rest` is what really shows: only a calm Pip has time for it.
    var pastime: Pastime? = nil
    var rest: Pastime? { tiny || dizzy || mouth != nil || lean != 0 || aloft || flex || watch || hop > 0 || ![.happy, .cheer].contains(mood) ? nil : pastime }

    static let box = CGRect(x: -10, y: -28, width: 230, height: 220)

    func draw(_ context: GraphicsContext, in rect: CGRect) { draw(Pen(context), in: rect) }

    private func draw(_ context: Pen, in rect: CGRect) {
        let workout = tiny || dizzy || mouth != nil || lean != 0 || mood != .focus ? nil : workout, build = tiny ? .soft : build, rest = rest, mood = rest == nil ? mood : .happy, phase = workout?.phase(time) ?? rest?.phase(time) ?? 0
        let box = tiny ? friend.tinyBox : Self.box, k = min(rect.width / box.width, rect.height / box.height)
        var g = context
        g.translateBy(x: rect.midX - box.midX * k, y: rect.midY - box.midY * k)
        g.scaleBy(x: k, y: k)
        let ink = Color(0x3a1c38), robot = friend == .robot, face = robot ? Color(0xc9fff0) : ink, bold: CGFloat = tiny ? 1.7 : 1
        func wave(_ seconds: Double) -> Double { time.map { (1 - cos($0 * 2 * .pi / seconds)) / 2 } ?? 0 }
        func line(_ c: Pen, _ d: String, _ color: Color, _ w: CGFloat) {
            c.stroke(Path(svg: d), with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
        }
        func oval(_ c: Pen, _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ color: Color) {
            c.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(color))
        }

        if lean != 0 { g.translateBy(x: 100, y: 106); g.rotate(by: .degrees(lean)); g.translateBy(x: -100, y: -106) }
        if !tiny, lean == 0, !aloft { oval(g, 100, 181, 66, 7, Color(0x43203f).opacity(0.18)) }
        if mood == .nap, !tiny {
            for (i, d) in ["M158 40h16l-16 18h16", "M182 12h13l-13 15h13"].enumerated() {
                var z = g
                if let time {
                    let p = ((time + Double(i) * 1.3) / 2.6).truncatingRemainder(dividingBy: 1)
                    z.opacity = sin(p * .pi); z.translateBy(x: 10 * p - 5, y: 10 - 22 * p)
                }
                line(z, d, .white, 6)
            }
        }

        var a = g // the whole body, moving
        func squash(_ x: CGFloat, _ y: CGFloat) { a.translateBy(x: 100, y: 178); a.scaleBy(x: x, y: y); a.translateBy(x: -100, y: -178) }
        let round = dizzy ? (time ?? 0) / Self.spin * 2 * .pi : 0
        if dizzy { a.translateBy(x: 100, y: 178); a.rotate(by: .degrees((weather?.wet == true ? 2 : 6) * sin(round))); a.translateBy(x: -100, y: -178) }
        else if let workout { workout.place(&a, phase) }
        else if let rest { rest.place(&a, phase) }
        else if hop > 0 { a.translateBy(x: 0, y: -40 * sin(hop * .pi)) }
        else {
            switch mood {
            case .nap: squash(1 + 0.04 * wave(3.4), 1 - 0.05 * wave(3.4))
            case .cheer: let h = time == nil ? 0 : abs(sin((time ?? 0) * .pi / 0.9)); a.translateBy(x: 0, y: -26 * h); squash(1 - 0.04 * h, 1 + 0.05 * h)
            default: a.translateBy(x: 0, y: -6 * wave(2.4))
            }
        }
        if mood == .nap { squash(1.1, 0.71) }

        func arm(_ c: Pen, _ from: CGFloat, _ y1: CGFloat, _ to: CGFloat, _ y2: CGFloat) {
            // Broad shoulders carry the arms further out.
            let out = build.wide * (from < 100 ? -1 : 1), x1 = from + out, x2 = to + out * 0.6
            let q = "M\(x1) \(y1)Q\((x1 + x2) / 2 + (x2 > 100 ? 8 : -8)) \((y1 + y2) / 2 + 8) \(x2) \(y2)"
            line(c, q, x1 < 100 ? coat.body : coat.shade, build.armWidth)
            if build.biceps > 0 { let r = build.biceps; oval(c, x1 + (x2 - x1) * 0.35, y1 + (y2 - y1) * 0.35, r, r * 0.9, x1 < 100 ? coat.body : coat.shade) }
        }
        /// Bent up, with a ball of muscle.
        func flexed() {
            for side: CGFloat in [-1, 1] {
                let c = side < 0 ? coat.body : coat.shade, x: (CGFloat) -> CGFloat = { 100 + side * $0 }, big = max(12, build.biceps * 1.15)
                line(a, "M\(x(62 + build.wide)) 122L\(x(90 + build.wide * 0.4)) 112L\(x(84)) 74", c, build.armWidth)
                oval(a, x(78 + build.wide * 0.6), 104, big, big * 0.85, c)
            }
        }
        let flex = flex && !tiny && !dizzy && mouth == nil && lean == 0 && workout == nil && [.happy, .hungry, .cheer].contains(mood)
        if let workout { workout.behind(g, a, phase, coat: coat, build: build, arm: arm) }
        else if flex { flexed() }
        else if let rest { rest.behind(g, a, phase, coat: coat, arm: arm) }
        else if watch { arm(a, 38, 130, 18, 152) }
        else if [.happy, .hungry].contains(mood), mouth != .munch { arm(a, 38, 130, 18, 152); arm(a, 162, 130, 182, 152) }

        if friend == .cat {
            var tail = a
            if mood != .nap { tail.translateBy(x: 160, y: 160); tail.rotate(by: .degrees(10 * wave(mood == .cheer ? 0.9 : 2.4) - 4)); tail.translateBy(x: -160, y: -160) }
            line(tail, "M152 162Q200 160 188 116", coat.shade, 16)
            for (d, color) in [("M40 84L42 26L84 54Z", coat.body), ("M160 84L158 26L116 54Z", coat.shade)] { a.fill(Path(svg: d), with: .color(color)); line(a, d, color, 10) }
            if !tiny { a.fill(Path(svg: "M50 66L51 42L68 54Z"), with: .color(Color(0xffb3c4))) }
        }
        if robot, [.none, .flower, .hearts].contains(hat) { line(a, "M100 46V24", coat.shade, 7 * bold); oval(a, 100, 20, 10, 10, Color(0xff7a9c)) }

        var body = Path(svg: friend.outline)
        if let c = build.chest, mood != .nap { body.addPath(Path(svg: c)) }
        if flex {
            // A soft edge, or the arm would melt into the body.
            var edge = a
            let w = build.wide, up = Path(svg: "M\(38 - w) 122L\(10 - w * 0.4) 112L16 74").strokedPath(StrokeStyle(lineWidth: build.armWidth, lineCap: .round, lineJoin: .round))
            edge.clip(to: up)
            edge.stroke(body, with: .color(coat.shade), lineWidth: 9)
        }
        a.fill(body, with: .color(coat.body))
        do {
            var c = a
            c.clip(to: body)
            c.fill(Path(svg: "M126 20Q170 110 112 190H200V20Z"), with: .color(coat.shade.opacity(0.5)))
            if mood != .focus || workout != nil, mood != .nap { build.lines(c, coat.shade) }
            c.translateBy(x: 68, y: 58); c.rotate(by: .degrees(-28))
            oval(c, 0, 0, 20, 9, coat.light)
        }
        if mood == .wave {
            arm(a, 38, 130, 18, 150)
            var w = a
            w.translateBy(x: 160, y: 122); w.rotate(by: .degrees(24 * wave(0.8))); w.translateBy(x: -160, y: -122)
            arm(w, 160, 122, 188, 72)
        }
        if mood == .cheer, !flex { arm(a, 40, 118, 14, 68); arm(a, 160, 118, 186, 68) }

        if robot { a.fill(Path(roundedRect: CGRect(x: 46, y: 72, width: 108, height: 74), cornerRadius: 24), with: .color(ink)) }
        if friend == .cat, !tiny { line(a, "M40 112l-22-5M40 124l-22 3M160 112l22-5M160 124l22 3", ink, 3) }
        if !tiny, !robot { for x: CGFloat in [56, 144] { oval(a, x, 122, 10, 7, Color(0xff7a9c).opacity(0.55)) } }
        var eyes = a
        if blink ?? (time.map { $0.truncatingRemainder(dividingBy: 4.6) < 0.14 } ?? false) { eyes.translateBy(x: 0, y: 104); eyes.scaleBy(x: 1, y: 0.1); eyes.translateBy(x: 0, y: -104) }
        func open(_ y: CGFloat, _ r: CGFloat) {
            for x: CGFloat in [76, 124] { oval(eyes, x, y, r * (tiny ? 1.35 : 1), r * (tiny ? 1.35 : 1), face); if !tiny { oval(eyes, x - 3, y - 3, 3, 3, robot ? ink : .white) } }
        }
        func arcs(_ s: Int) { for x in [66, 114] { line(a, "M\(x) 104q10 \(s) 20 0", face, 6 * bold) } }
        if dizzy {
            for x: CGFloat in [76, 124] {
                var p = Path()
                for i in 0...40 {
                    let r = CGFloat(i) / 40 * 13, w = Double(i) / 40 * 4.4 * .pi + round * (x < 100 ? 1 : -1), at = CGPoint(x: x + r * cos(w), y: 102 + r * sin(w))
                    if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
                }
                a.stroke(p, with: .color(face), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            }
            line(a, "M84 128q5-8 10 0q5 8 10 0q5-8 11 0", face, 5.5)
        } else if mouth == .open {
            open(98, 11); oval(a, 100, 126, 15, 14, face); oval(a, 100, 134, 9, 5, Color(0xff7a9c))
        } else if mouth == .munch {
            // Eight chews, a bite gone after every second one, and crumbs all the way.
            let t = min(1, (time ?? 0.7) / Self.meal), chew = abs(sin(t * 8 * .pi)), left = 1 - (t * 4).rounded(.down) / 4
            arcs(-15); oval(a, 100, 121, 8 + 3 * chew, 3 + 5 * (1 - chew), face)
            for x: CGFloat in [58, 142] { oval(a, x, 122, 12 + 2 * chew, 9 + 2 * chew, robot ? face.opacity(0.25) : Color(0xff7a9c).opacity(0.55)) }
            if left > 0.1 { Cookie.draw(a, CGRect(x: 80, y: 122, width: 42, height: 42), part: left) }
            if !tiny, time != nil {
                for i in 0..<6 {
                    let p = (t * 4 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1), side: CGFloat = i % 2 == 0 ? -1 : 1
                    if t < 0.95 { oval(a, 100 + side * (12 + 26 * p + CGFloat(i) * 2), 130 - 16 * p + 60 * p * p, 2.6, 2.6, Color(0xd98f4e).opacity(1 - p * 0.6)) }
                }
            }
            if left > 0.1 { line(a, "M38 128Q50 146 78 148", coat.shade, 21); arm(a, 38, 128, 78, 148); arm(a, 162, 128, 124, 148) }
        } else if mouth == .blow {
            open(102, 9)
            for x: CGFloat in [58, 142] { oval(a, x, 122, 14, 11, robot ? face.opacity(0.25) : Color(0xff7a9c).opacity(0.65)) }
            oval(a, 100, 125, 7, 7, face); NewYear.horn(a, time ?? Self.toot / 2)
        } else if workout == .lift {
            line(a, "M66 92l18 6M134 92l-18 6", face, 5)
            if Workout.strains(phase) { line(a, "M68 102l14 5l-14 5M132 102l-14 5l14 5", face, 5) } else { open(107, 7) }
            line(a, "M88 127q4-6 8 0q4 6 8 0q4-6 8 0", face, 5)
        } else if workout != nil {
            open(102, 9); a.fill(Path(svg: "M88 116h24q-2 14-12 14q-10 0-12-14Z"), with: .color(face))
        } else if let rest {
            let l = rest.look(phase)
            eyes.translateBy(x: l.x, y: l.y)
            switch rest {
            case .dance: arcs(-15); a.fill(Path(svg: "M86 116h28q-3 17-14 17q-11 0-14-17Z"), with: .color(face))
            case .doze: arcs(10); line(a, "M95 124q5 4 10 0", face, 5.5)
            case .rest where rest.drinks(phase): arcs(-10)
            case .rest: open(102, 9); a.fill(Path(svg: "M90 118h20q-2 11-10 11q-8 0-10-11Z"), with: .color(face))
            case .read: open(103, 7.5); line(a, "M93 121q7 6 14 0", face, 5)
            default: open(102, 9); line(a, "M89 119q11 11 22 0", face, 5.5)
            }
        } else if watch {
            // One eyebrow up, and the eyes on the watch.
            eyes.translateBy(x: 5, y: 3); open(102, 9)
            line(a, "M116 84q9-7 17 0", face, 4.5); line(a, "M95 123h11", face, 5)
            // The arm in front of the tummy, with a dark edge so it stands out, and the hand past the watch.
            let sleeve = "M\(162 + build.wide) 126Q\(182 + build.wide) 160 108 154"
            line(a, sleeve, ink.opacity(0.22), build.armWidth + 5); line(a, sleeve, coat.shade, build.armWidth)
            oval(a, 106, 154, build.armWidth * 0.62, build.armWidth * 0.6, coat.shade)
            var w = a
            w.translateBy(x: 138, y: 156); w.rotate(by: .degrees(-3))
            w.fill(Path(roundedRect: CGRect(x: -8, y: -20, width: 16, height: 40), cornerRadius: 5), with: .color(Color(0xc9305f)))
            oval(w, 0, 0, 15, 15, ink); oval(w, 0, 0, 11.5, 11.5, .white)
            line(w, "M0 0V-8M0 0L5.5 3", ink, 2.8)
        } else { switch mood {
        case .happy: open(102, 9); line(a, "M88 119q12 12 24 0", face, 5.5 * bold)
        case .focus:
            open(106, tiny ? 5 : 7)
            for x: CGFloat in [76, 124] { a.stroke(Path(ellipseIn: CGRect(x: x - 18, y: 86, width: 36, height: 36)), with: .color(robot ? Color(0xffd166) : ink), lineWidth: 5 * bold) }
            line(a, "M94 101q6-4 12 0", robot ? Color(0xffd166) : ink, 5 * bold)
            if !tiny { line(a, "M95 130h10", face, 5.5) }
            a.fill(Path(svg: "M54 134H146L152 180H48Z"), with: .color(Color(0xfff3ec)))
            a.fill(Path(svg: "M118 134H146L152 180H124Z"), with: .color(Color(0xecd3cf)))
            oval(a, 100, 157, 6, 6, Color(0xff9db5)); oval(a, 50, 168, 13, 10, coat.body); oval(a, 150, 168, 13, 10, coat.shade)
        case .wave: open(98, 10); oval(a, 100, 124, 9, 10, face)
        case .cheer: arcs(-15); a.fill(Path(svg: "M84 114h32q-3 20-16 20q-13 0-16-20Z"), with: .color(face))
        case .hungry:
            open(102, 9); line(a, "M86 124q5-7 10 0q5 7 10 0q5-7 8-2", face, 5.5 * bold)
            a.fill(Path(svg: "M150 58q14 18 0 22q-14-4 0-22Z"), with: .color(Color(0x6fb6f2)))
        case .nap: arcs(10); line(a, "M95 124q5 5 10 0", face, 5.5 * bold)
        } }
        if let workout { workout.before(g, a, phase, coat: coat, arm: arm) }
        if let rest { rest.before(g, a, phase, coat: coat, arm: arm) }
        if !tiny, hat == .none, workout != nil || flex || rest == .rest { Workout.band(a, body) }
        if rest == .doze, hat == .none { Pastime.nightcap(a) }
        if !tiny, let envelope, [.happy, .hungry].contains(mood), workout == nil, rest == nil, !flex, !watch, mouth == nil, lean == 0, !dizzy { NewYear.envelope(a, envelope); oval(a, 26, 160, 8, 7, coat.body) }
        if !tiny { hat.draw(a, year: year); if let weather { Gear.draw(weather, friend: friend, mood: dizzy || mouth != nil || rest == .doze ? .cheer : mood, a, eating: mouth != nil || rest == .rest, busy: workout != nil || flex || watch || rest != nil) } } // no sunglasses over the spirals
        if dizzy, !tiny {
            for i in 0..<4 {
                let w = round + Double(i) * .pi / 2
                var s = g
                s.translateBy(x: 100 + 74 * cos(w), y: 52 + 13 * sin(w)); let k = 1 + 0.3 * sin(w); s.scaleBy(x: k, y: k)
                s.fill(Path(svg: "M0 -11L3.2 -3.6L11 -3L5 2.2L7 10L0 5.8L-7 10L-5 2.2L-11 -3L-3.2 -3.6Z"), with: .color(Color(i % 2 == 0 ? 0xffd166 : 0xfff3c4)))
            }
        }
    }

    func image(_ size: CGSize, scale: CGFloat = 2, headroom: CGFloat = 0) -> NSImage {
        let picture = NSImage(size: size)
        guard let g = CGContext(data: nil, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return picture }
        g.translateBy(x: 0, y: size.height * scale); g.scaleBy(x: scale, y: -scale)
        draw(Pen(g), in: CGRect(x: 0, y: headroom, width: size.width, height: size.height - headroom))
        return g.makeImage().map { NSImage(cgImage: $0, size: size) } ?? picture
    }
}

/// The hills behind Pip. Without weather it is a warm evening; with it, clouds, mist, heat, cold, wind and dirty air each change the picture.
struct Scene {
    var night: Bool, weather: Weather? = nil, time: Double? = nil, fireworks = false

    private typealias RGB = SIMD3<Double>
    private static func rgb(_ h: UInt32) -> RGB { RGB(Double(h >> 16 & 255), Double(h >> 8 & 255), Double(h & 255)) / 255 }
    private static func color(_ c: RGB) -> Color { Color(.sRGB, red: c.x, green: c.y, blue: c.z) }

    /// Sky top and bottom, far hill, near hill.
    private func palette(_ w: Weather, _ v: Scenery) -> [RGB] {
        var c = (night ? [0x2f2a66, 0x7a5a9c, 0x5d4486, 0x46336f] : [0x6fc1f0, 0xfff0cf, 0xf79db0, 0xec7f9d]).map(Self.rgb)
        func toward(_ target: [UInt32], _ amount: Double, from first: Int = 0) {
            for i in first..<4 {
                var t = Self.rgb(target[i])
                if night { t = t * 0.34 + Self.rgb(0x1c1a36) * 0.5 }
                c[i] += (t - c[i]) * min(1, amount)
            }
        }
        toward([0xff9a62, 0xffe39c, 0xf0a45c, 0xdd8548], v.heat * (night ? 0.3 : 0.85))
        toward([0xa9d3f0, 0xf3f5fc, 0xe4e9f8, 0xc6d3ee], v.cold * 0.9)
        toward([0x8e97a5, 0xcdd1d7, 0xa5a4b1, 0x87869a], v.gray * (v.cold > 0.5 ? 0.6 : 0.95))
        if w.wet { toward([0x5f6d88, 0xa3adbf, 0x7f8299, 0x66687f], 0.35 + 0.5 * w.strength) }
        if w.kind == .storm { toward([0x3d4259, 0x757a90, 0x5d5c72, 0x494860], 0.8) }
        if w.kind == .snow { toward([0, 0, 0xeef1f9, 0xdde3f1], 0.75, from: 2) }
        toward([0xc9cdd1, 0xdcdfe1, 0xc3c6cb, 0xb0b3ba], v.mist * 0.7)
        toward([0xc2a066, 0xdfc690, 0xb39a78, 0x977f64], v.smog * 0.75)
        return c
    }

    func draw(_ g: GraphicsContext, _ s: CGSize) {
        let v = weather.map(Scenery.init), t = time ?? 0
        let c = weather.map { palette($0, v!) } ?? (night ? [0x3b2a6b, 0x8a5a9c, 0x5d4486, 0x46336f] : [0xffb9a8, 0xffe7c2, 0xf79db0, 0xec7f9d]).map(Self.rgb)
        let gray = v?.gray ?? 0, mist = v?.mist ?? 0, wind = v?.wind ?? 0
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [Self.color(c[0]), Self.color(c[1])]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))

        // Sun or moon, gone behind closed clouds.
        let clear = max(0, 1 - gray / 0.7) * (1 - 0.75 * mist)
        if clear > 0 {
            var sky = g
            sky.opacity = clear
            let light = Color(night ? 0xfff1c9 : (v?.smog ?? 0) > 0.4 ? 0xff9a5c : 0xffd166)
            if night { for i in 0..<14 { sky.fill(Path(ellipseIn: CGRect(x: CGFloat(i * 61 % 100) / 100 * s.width, y: CGFloat(8 + i * 37 % 70) / 100 * s.height * 0.8, width: 2.5, height: 2.5)), with: .color(light)) } }
            let r = s.height * (0.13 + 0.05 * (night ? 0 : v?.heat ?? 0)), p = CGPoint(x: s.width * 0.1 + s.height * 0.052, y: s.height * 0.24)
            func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            if night {
                // A real crescent, so no second disc has to match the sky.
                sky.drawLayer { m in
                    m.fill(disc(p.x, p.y, r), with: .color(light))
                    m.blendMode = .destinationOut
                    m.fill(disc(p.x + r * 0.45, p.y - r * 0.25, r * 0.9), with: .color(.black))
                }
            } else {
                if let h = v?.heat, h > 0 { for k in [1.9, 1.45] { sky.fill(disc(p.x, p.y, r * k), with: .color(light.opacity(0.3 * h))) } }
                sky.fill(disc(p.x, p.y, r), with: .color(light))
            }
        }

        // Clouds: a few white ones, or a closed gray ceiling. The wind pushes them.
        if weather != nil, gray > 0 || weather?.kind == .cloud {
            let shade = Self.color((night ? Self.rgb(0x8d8aa8) : RGB(1, 1, 1)) * (1 - gray * (weather?.kind == .storm ? 0.5 : 0.2)))
            func cloud(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ opacity: Double, hanging: Bool = false) {
                let wide = 134 * k * s.height / 152, all = s.width + wide
                var d = g
                d.translateBy(x: (x * s.width + CGFloat(t) * (2 + 26 * wind)).truncatingRemainder(dividingBy: all) - wide * 0.15, y: y * s.height)
                for shift in [0, -all] {
                    var e = d; e.translateBy(x: shift, y: 0); e.scaleBy(x: k * s.height / 152, y: (hanging ? -k : k) * s.height / 152)
                    e.fill(Path(svg: "M0 40Q-4 12 26 14Q38 -14 70 0Q98 -12 108 16Q136 14 134 40Z"), with: .color(shade.opacity(opacity)))
                }
            }
            if gray > 0.5 { for i in 0..<7 { cloud(CGFloat(i) * 0.19, i % 2 == 0 ? 0.2 : 0.13, 1.05, 0.5 * (gray - 0.3) / 0.7, hanging: true) } }
            for (x, y, k) in [(0.02, 0.08, 0.42), (0.40, 0.03, 0.32), (0.74, 0.09, 0.46)] as [(CGFloat, CGFloat, CGFloat)] { cloud(x, y, k, night ? 0.5 : 0.9) }
        }

        if weather?.kind == .storm {
            // A bolt with a soft glow every eight seconds. In a still picture the bolt stays.
            let p = t.truncatingRemainder(dividingBy: 8), glow = time == nil ? 1 : p < 0.7 ? 1 - p / 0.7 : 0
            if glow > 0 {
                if time != nil { g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(.white.opacity(0.22 * glow))) }
                var b = g
                b.translateBy(x: s.width * 0.42, y: s.height * 0.12); b.scaleBy(x: s.height / 152, y: s.height / 152)
                b.fill(Path(svg: "M14 0L-2 26H8L2 48L24 18H13L22 0Z"), with: .color(Color(0xffe27a).opacity(glow)))
            }
        }

        if fireworks { NewYear.fireworks(g, s, night: night, time) }

        func hill(_ y0: CGFloat, _ c1: CGFloat, _ y1: CGFloat, _ color: Color) {
            var p = Path(); p.move(to: CGPoint(x: 0, y: y0 * s.height))
            p.addQuadCurve(to: CGPoint(x: s.width, y: y1 * s.height), control: CGPoint(x: s.width * 0.4, y: c1 * s.height))
            p.addLine(to: CGPoint(x: s.width, y: s.height)); p.addLine(to: CGPoint(x: 0, y: s.height)); p.closeSubpath()
            g.fill(p, with: .color(color))
        }
        hill(0.72, 0.42, 0.76, Self.color(c[2])); hill(0.86, 0.72, 0.8, Self.color(c[3]))
        guard let w = weather else { return }

        // Banks of mist drifting over the hills.
        if mist > 0.1 {
            for i in 0..<5 {
                let wide = s.width * 0.7, all = s.width + wide
                let x = (CGFloat(i) * 0.37 * all + CGFloat(t) * (4 + 20 * wind) * (i % 2 == 0 ? 1 : 0.6)).truncatingRemainder(dividingBy: all) - wide
                g.fill(Path(roundedRect: CGRect(x: x, y: s.height * (0.36 + 0.12 * CGFloat(i)), width: wide, height: s.height * 0.1), cornerRadius: s.height * 0.05), with: .color(.white.opacity((night ? 0.12 : 0.42) * mist)))
            }
        }

        // Rain and snow, slanted by the wind.
        if w.wet || w.kind == .snow {
            let slant = CGFloat(wind) * (w.wet ? 0.8 : 1.3), tall = s.height + 24
            for i in 0..<Int((12 + (w.wet ? 45 : 70) * w.strength) * (1 + slant * tall / s.width)) {
                let seconds = w.wet ? (0.95 - 0.25 * w.strength) + Double(i % 4) * 0.12 : 6 + Double(i % 5) - 3 * wind
                let fall = CGFloat((t / seconds + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)) * tall
                let x0 = CGFloat(i * 61 % 100) / 100 * (s.width + slant * tall) - slant * tall
                let p = CGPoint(x: x0 + slant * fall + 4, y: fall - 14)
                if w.wet {
                    var d = Path(); d.move(to: p); d.addLine(to: CGPoint(x: p.x + slant * 10, y: p.y + 10))
                    g.stroke(d, with: .color(Color(night ? 0x8fb4ea : 0xcfe4ff).opacity(0.8)), style: StrokeStyle(lineWidth: 1.2 + w.strength, lineCap: .round))
                } else { g.fill(Path(ellipseIn: CGRect(origin: p, size: CGSize(width: 5, height: 5))), with: .color(.white)) }
            }
        }

        // Gusts, and leaves when it really blows.
        if wind > 0.2 {
            let all = s.width + 120
            for i in 0..<4 {
                let x = (CGFloat(i) * 0.31 * all + CGFloat(t) * (70 + 120 * wind)).truncatingRemainder(dividingBy: all) - 90
                var gust = g; gust.translateBy(x: x, y: s.height * (0.2 + 0.17 * CGFloat(i)))
                gust.stroke(Path(svg: i % 2 == 0 ? "M0 8H52Q66 8 64 -1Q61 -8 54 -3" : "M0 0H44"), with: .color(.white.opacity(0.35 + 0.4 * wind)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
            if wind > 0.4, w.kind != .snow {
                for i in 0..<5 {
                    let far = CGFloat(i) * 0.23 * all + CGFloat(t) * (60 + 110 * wind) * (1 + 0.15 * CGFloat(i % 3))
                    var leaf = g
                    leaf.translateBy(x: far.truncatingRemainder(dividingBy: all) - 40, y: s.height * (0.3 + 0.13 * CGFloat(i)) + 9 * sin(far / 34)); leaf.rotate(by: .degrees(Double(far) * 1.6))
                    leaf.fill(Path(svg: "M-6 0Q0 -7 6 0Q0 7 -6 0Z"), with: .color(Color([0xd98f4e, 0xc94e70, 0xe6a93a][i % 3])))
                }
            }
        }
    }
}

struct AppIcon: View {
    var body: some View {
        Canvas { g, s in
            Scene(night: false).draw(g, s)
            Blob(mood: .happy, coat: .mint).draw(g, in: CGRect(x: s.width * 0.1, y: s.height * 0.08, width: s.width * 0.8, height: s.height * 0.82))
        }
        .frame(width: 824, height: 824).clipShape(RoundedRectangle(cornerRadius: 186, style: .continuous)).padding(100)
    }
}
