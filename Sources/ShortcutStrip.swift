import AppKit

// Each icon owns a native status window. The hover decoration never intercepts
// mouse events, including Command-drag, which AppKit handles on NSStatusBarButton.
final class StatusIconHover: NSView {
    private var tracking: NSTrackingArea?
    private(set) var hovered = false { didSet { needsDisplay = true } }

    static func configure(_ item: NSStatusItem, image: NSImage, name: String,
                          target: AnyObject, action: Selector) {
        guard let button = item.button else { return }
        button.image = image
        button.toolTip = name
        button.setAccessibilityLabel(name)
        button.target = target
        button.action = action
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        let hover = StatusIconHover(frame: button.bounds)
        hover.autoresizingMask = [.width, .height]
        hover.setAccessibilityElement(false)
        button.addSubview(hover)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways,
                                   .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
        if let window { hovered = bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) }
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        if hovered {
            NSColor.labelColor.withAlphaComponent(0.13).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 5, yRadius: 5).fill()
        }
    }
}
