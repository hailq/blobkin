import AppKit
import SwiftUI

/// A cookie on the desktop. Drag it to Pip's mouth, or just click it.
@MainActor
final class Treat: NSObject {
    static let size = CGSize(width: 48, height: 48)
    let panel: NSPanel
    /// Where its middle is while someone drags it, and where it was let go.
    var onDrag: (CGPoint) -> Void = { _ in }, onDrop: (CGPoint) -> Void = { _ in }, onClick: () -> Void = {}

    init(at middle: CGPoint, panel: NSPanel) {
        self.panel = panel
        super.init()
        let v = TreatView(frame: CGRect(origin: .zero, size: Self.size))
        v.treat = self
        panel.contentView = v
        move(to: middle)
        panel.orderFrontRegardless()
    }
    var middle: CGPoint { CGPoint(x: panel.frame.midX, y: panel.frame.midY) }
    func move(to p: CGPoint) { panel.setFrame(CGRect(x: p.x - Self.size.width / 2, y: p.y - Self.size.height / 2, width: Self.size.width, height: Self.size.height), display: true) }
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
    weak var treat: Treat?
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
