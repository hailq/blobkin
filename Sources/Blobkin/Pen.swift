import SwiftUI

/// Draws Pip either live in a window, with SwiftUI, or into a picture, with Core Graphics. SwiftUI can only make
/// pictures on macOS 13 and newer. Like SwiftUI's own context, a copy moves and clips without changing the original.
struct Pen {
    enum Ink { case color(Color) }
    private enum Paper { case window(GraphicsContext), picture(CGContext, CGAffineTransform, [CGPath]) }
    private var paper: Paper
    var opacity = 1.0

    init(_ g: GraphicsContext) { paper = .window(g) }
    init(_ g: CGContext) { paper = .picture(g, .identity, []) }

    mutating func translateBy(x: CGFloat, y: CGFloat) { move(CGAffineTransform(translationX: x, y: y)) }
    mutating func scaleBy(x: CGFloat, y: CGFloat) { move(CGAffineTransform(scaleX: x, y: y)) }
    mutating func rotate(by a: Angle) { move(CGAffineTransform(rotationAngle: a.radians)) }
    private mutating func move(_ m: CGAffineTransform) {
        switch paper {
        case .window(var g): g.concatenate(m); paper = .window(g)
        case .picture(let g, let t, let clips): paper = .picture(g, m.concatenating(t), clips)
        }
    }

    mutating func clip(to p: Path) {
        switch paper {
        case .window(var g): g.clip(to: p); paper = .window(g)
        case .picture(let g, let t, let clips): paper = .picture(g, t, clips + [p.applying(t).cgPath])
        }
    }

    func fill(_ p: Path, with ink: Ink) {
        guard case .color(let c) = ink else { return }
        switch paper {
        case .window(var g): g.opacity *= opacity; g.fill(p, with: .color(c))
        case .picture(let g, _, _): put(c) { g.addPath(p.cgPath); g.fillPath() }
        }
    }

    func stroke(_ p: Path, with ink: Ink, style s: StrokeStyle) {
        guard case .color(let c) = ink else { return }
        switch paper {
        case .window(var g): g.opacity *= opacity; g.stroke(p, with: .color(c), style: s)
        case .picture(let g, _, _): put(c) { g.addPath(p.strokedPath(s).cgPath); g.fillPath() }
        }
    }
    func stroke(_ p: Path, with ink: Ink, lineWidth: CGFloat) { stroke(p, with: ink, style: StrokeStyle(lineWidth: lineWidth)) }

    private func put(_ c: Color, _ draw: () -> Void) {
        guard case .picture(let g, let t, let clips) = paper else { return }
        g.saveGState()
        for p in clips { g.addPath(p); g.clip() }
        g.concatenate(t); g.setAlpha(opacity); g.setFillColor(NSColor(c).cgColor)
        draw()
        g.restoreGState()
    }
}
