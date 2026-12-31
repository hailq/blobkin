import AppKit
import BlobkinCore
import SwiftUI

// Two small stand-ins for what the drawings do not need: the updater and the command line.
@MainActor final class Updates {
    let possible = false, ready: String? = nil, told = false
    var on = false, onChange: () -> Void = {}, onWindow: () -> Void = {}
    init(demo: Bool, fixed: String?) {}
    func check() {}
    func later() {}
}
func option(_ flag: String) -> String? { nil }

func load(_ path: String) -> (px: [UInt8], w: Int, h: Int) {
    let i = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: path)))!.cgImage!
    var px = [UInt8](repeating: 0, count: i.width * i.height * 4)
    CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        .draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    return (px, i.width, i.height)
}
func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func save(_ g: CGContext, _ path: String) { try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }

@main struct Main {
    @MainActor static func main() {
        let a = CommandLine.arguments
        switch a[1] {
        case "draw": draw(a[2], a[3])
        case "compare": exit(compare(a[2], a[3], a[4], a[5]) ? 0 : 1)
        default: beside(a[2], a[3], a[4])
        }
    }
    /// The same list as "Blobkin --draw" of the Windows version, drawn by the Mac app's own code.
    @MainActor static func draw(_ list: String, _ out: String) {
        let lines = try! String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
        let g = context(Int(lines[0][0])!, Int(lines[0][1])!)
        g.setFillColor(NSColor(Color(0xe9e4f0)).cgColor); g.fill(CGRect(x: 0, y: 0, width: g.width, height: g.height))
        for l in lines.dropFirst() {
            let place = CGRect(x: Double(l[0])!, y: Double(g.height) - Double(l[1])! - Double(l[3])!, width: Double(l[2])!, height: Double(l[3])!)
            /// Landscapes and stickers are drawn by SwiftUI itself.
            func canvas(_ paint: @escaping (GraphicsContext, CGSize) -> Void) {
                let r = ImageRenderer(content: Canvas { c, s in paint(c, s) }.frame(width: place.width, height: place.height)); r.scale = 1; r.colorMode = .nonLinear
                g.draw(r.cgImage!, in: place)
            }
            if l[4] == "scene" {
                var w: Weather?
                if let k = Weather.Kind(rawValue: l[7]) { w = Weather(kind: k, celsius: Double(l[8])!, day: l[5] == "0", at: Date(), feels: Double(l[8])!, humidity: Double(l[10])!, cover: Double(l[9]), wind: Double(l[11])!, strength: Double(l[13])!, air: Air(aqi: Int(l[12])!, at: Date())) }
                canvas { c, s in Scene(night: l[5] == "1", weather: w, time: Double(l[6])).draw(c, s) }
                continue
            }
            if l[4] == "sticker" {
                let s = Sticker(rawValue: l[5])!, art = StickerArt(sticker: s, friend: Friend(rawValue: l[6])!, coat: Coat(rawValue: l[7])!)
                canvas { c, size in
                    var c = c; let k = size.width / 108, n = Sticker.allCases.firstIndex(of: s)!
                    c.translateBy(x: size.width / 2, y: size.height / 2); c.scaleBy(x: k, y: k); c.rotate(by: .degrees([-5, 4, -3, 6][(n + n / 4) % 4])); c.translateBy(x: -50, y: -50)
                    if l[8] == "1" { art.draw(c) } else { art.empty(c) }
                }
                continue
            }
            var b = Blob(friend: Friend(rawValue: l[4])!, mood: Mood(rawValue: l[5])!, coat: Coat(rawValue: l[6])!, time: Double(l[9]), hop: Double(l[10])!, tiny: l[8] == "1", hat: Hat(rawValue: l[7])!)
            b.blink = l[11] == "-" ? nil : l[11] == "1"; b.aloft = l[12] == "1"
            b.build = ["soft": .soft, "toned": .toned, "strong": .strong, "mighty": .mighty][l[13]]!; b.workout = Workout(rawValue: l[14]); b.flex = l[15] == "1"; b.pastime = Pastime(rawValue: l[16]); b.dizzy = l[17] == "1"
            b.mouth = ["open": .open, "munch": .munch][l[18]]; b.lean = Double(l[19])!
            if l[20] != "-" { // clothes, from the weather that asks for them
                let u = l[20].contains("u")
                b.weather = Weather(kind: u ? .rain : l[20].contains("g") ? .sun : .cloud, celsius: 20, day: true, at: Date(), feels: l[20].contains("s") ? 0 : 20, cover: l[20].contains("g") ? 0 : 100, air: Air(aqi: l[20].contains("m") ? 180 : 20, at: Date()))
            }
            let size = CGSize(width: Double(l[2])!, height: Double(l[3])!)
            g.draw(b.image(size, scale: 1).cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: CGRect(origin: CGPoint(x: Double(l[0])!, y: Double(g.height) - Double(l[1])! - size.height), size: size))
        }
        save(g, out)
    }
    /// Two programs smooth edges a little differently. So a pixel is wrong only when nothing next to it in the other picture
    /// comes close, and a picture is wrong when that happens to more than a few. Inside a plain area the colors have to be the same.
    static func compare(_ list: String, _ mac: String, _ windows: String, _ marked: String) -> Bool {
        let m = load(mac), w = load(windows)
        guard m.w == w.w, m.h == w.h else { print("different sizes"); return false }
        func far(_ x: Int, _ y: Int, _ p: [UInt8], _ q: [UInt8]) -> Int {
            var best = 255
            for dy in -1...1 { for dx in -1...1 {
                let u = x + dx, v = y + dy
                guard u >= 0, v >= 0, u < m.w, v < m.h else { continue }
                let i = (y * m.w + x) * 4, j = (v * m.w + u) * 4
                best = min(best, max(abs(Int(p[i]) - Int(q[j])), abs(Int(p[i + 1]) - Int(q[j + 1])), abs(Int(p[i + 2]) - Int(q[j + 2]))))
            } }
            return best
        }
        func plain(_ x: Int, _ y: Int, _ p: [UInt8]) -> Bool {
            guard x > 0, y > 0, x < m.w - 1, y < m.h - 1 else { return false }
            let i = (y * m.w + x) * 4
            for dy in -1...1 { for dx in -1...1 { for c in 0..<3 where abs(Int(p[i + c]) - Int(p[i + (dy * m.w + dx) * 4 + c])) > 1 { return false } } }
            return true
        }
        let lines = try! String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").dropFirst().map { $0.split(separator: " ").map(String.init) }
        var wrong = 0, worst = 0, total = 0, sum = 0
        let g = context(m.w, m.h); g.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        for l in lines {
            let x0 = Int(l[0])!, y0 = Int(l[1])!, cw = Int(l[2])!, ch = Int(l[3])!
            var bad = 0
            for y in y0..<y0 + ch { for x in x0..<x0 + cw {
                let i = (y * m.w + x) * 4
                sum += abs(Int(m.px[i]) - Int(w.px[i])) + abs(Int(m.px[i + 1]) - Int(w.px[i + 1])) + abs(Int(m.px[i + 2]) - Int(w.px[i + 2])); total += 3
                let off = (0..<3).map { abs(Int(m.px[i + $0]) - Int(w.px[i + $0])) }.max()!
                if off > 40 ? max(far(x, y, m.px, w.px), far(x, y, w.px, m.px)) > 40 : off > 3 && plain(x, y, m.px) && plain(x, y, w.px) { bad += 1; g.fill(CGRect(x: x, y: m.h - 1 - y, width: 1, height: 1)) }
            } }
            worst = max(worst, bad)
            if bad > max(12, cw * ch / 1400) { wrong += 1; if wrong <= 5 { print("  differs in \(bad) pixels:", l[4...].joined(separator: " ")) } }
        }
        print("\((list as NSString).lastPathComponent): \(lines.count - wrong) of \(lines.count) pictures match. Average difference \(String(format: "%.2f", Double(sum) / Double(total))) of 255, at most \(worst) wrong pixels in one picture")
        if wrong > 0 { save(g, marked) }
        return wrong == 0
    }
    /// The Mac's sheet on the left, the Windows version's on the right.
    static func beside(_ mac: String, _ windows: String, _ out: String) {
        let all = [mac, windows].map { NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: $0)))!.cgImage! }, top = 44, gap = 24
        let g = context(all[0].width * 2 + gap, all[0].height + top)
        g.setFillColor(CGColor(gray: 1, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: g.width, height: g.height))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
        for (i, name) in ["Mac app", "Windows version"].enumerated() {
            let x = i * (all[0].width + gap)
            g.draw(all[i], in: CGRect(x: x, y: 0, width: all[i].width, height: all[i].height))
            (name as NSString).draw(at: CGPoint(x: x + 12, y: all[0].height + 10), withAttributes: [.font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.black])
        }
        save(g, out)
    }
}
