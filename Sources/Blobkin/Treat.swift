import AppKit
import SwiftUI

/// A cookie on the desktop. Drag it to Pip's mouth, or just click it.
@MainActor
final class Treat: NSObject {
    static let size = CGSize(width: 48, height: 48), boxed = CGSize(width: 68, height: 68)
    /// The present after an update instead of a cookie.
    let box: Bool
    private var size: CGSize { box ? Self.boxed : Self.size }
    let panel: NSPanel
    /// Where its middle is while someone drags it, and where it was let go.
    var onDrag: (CGPoint) -> Void = { _ in }, onDrop: (CGPoint) -> Void = { _ in }, onClick: () -> Void = {}

    init(at middle: CGPoint, panel: NSPanel, box: Bool = false) {
        self.panel = panel; self.box = box
        super.init()
        let v = TreatView(frame: CGRect(origin: .zero, size: size))
        v.treat = self
        panel.contentView = v
        move(to: middle)
        panel.orderFrontRegardless()
    }
    var middle: CGPoint { CGPoint(x: panel.frame.midX, y: panel.frame.midY) }
    func move(to p: CGPoint) { panel.setFrame(CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), display: true) }
    /// Rolls over to `p` by itself.
    func fly(to p: CGPoint, _ done: @escaping @MainActor () -> Void) {
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.35
            panel.animator().setFrame(panel.frame.offsetBy(dx: p.x - middle.x, dy: p.y - middle.y), display: true)
        }, completionHandler: { MainActor.assumeIsolated(done) })
    }
    func close() { panel.orderOut(nil); panel.contentView = nil }
}

private final class TreatView: NSView {
    weak var treat: Treat? { didSet { if treat?.box == true { setAccessibilityLabel("Present from Pip"); toolTip = "Click me" } } }
    private var grab: CGPoint?, start = CGPoint.zero, dragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.button); setAccessibilityLabel("Cookie for Pip")
        toolTip = "Drag me to Pip, or click"
    }
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        let pen = Pen(g)
        if treat?.box == true {
            pen.fill(Path(ellipseIn: CGRect(x: 8, y: 58, width: 52, height: 7)), with: .color(Color(0x43203f).opacity(0.18)))
            Box.draw(pen, CGRect(x: 5, y: 3, width: 58, height: 58))
            return
        }
        pen.fill(Path(ellipseIn: CGRect(x: 9, y: 39, width: 30, height: 5)), with: .color(Color(0x43203f).opacity(0.18)))
        Cookie.draw(pen, CGRect(x: 7, y: 6, width: 34, height: 34), part: 1)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { treat?.onClick(); return true }

    private func place(_ e: NSEvent) -> CGPoint { window?.convertPoint(toScreen: e.locationInWindow) ?? .zero }
    override func mouseDown(with event: NSEvent) {
        guard let t = treat else { return }
        start = place(event); dragging = false
        grab = CGPoint(x: start.x - t.middle.x, y: start.y - t.middle.y)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let t = treat, let grab else { return }
        let m = place(event)
        if hypot(m.x - start.x, m.y - start.y) > 4 { dragging = true }
        if dragging { t.move(to: CGPoint(x: m.x - grab.x, y: m.y - grab.y)); t.onDrag(t.middle) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let t = treat, grab != nil else { return }
        grab = nil
        if dragging { t.onDrop(t.middle) } else { t.onClick() }
    }
}
