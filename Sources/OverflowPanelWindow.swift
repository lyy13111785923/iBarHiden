import AppKit

/// 菜单栏下方的第二栏浮层。
final class OverflowPanelWindow: NSPanel {
    let iconPreviews: NativeStatusIconPreviews
    private var hoveredItemID: String?
    private let nameLabel = ApplicationNameView()
    private lazy var namePanel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.level = level
        panel.collectionBehavior = collectionBehavior
        panel.contentView = nameLabel
        return panel
    }()

    init(iconPreviews: NativeStatusIconPreviews? = nil) {
        self.iconPreviews = iconPreviews ?? NativeStatusIconPreviews()
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) - 1)
        collectionBehavior = [.stationary, .ignoresCycle, .canJoinAllSpaces, .fullScreenAuxiliary]
        NotificationCenter.default.addObserver(self, selector: #selector(updateIconPreviewVisibility),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: self)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func showApplicationName(_ name: String, for itemID: String) {
        guard isVisible, let screen else { return }
        hoveredItemID = itemID
        let display = screen.visibleFrame
        let size = nameLabel.setName(name, maxWidth: min(320, display.width))
        let width = size.width
        let height = size.height
        let x = min(max(NSEvent.mouseLocation.x - width / 2, display.minX), display.maxX - width)
        let y = max(display.minY, frame.minY - height - 5)
        namePanel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        if namePanel.parent == nil {
            addChildWindow(namePanel, ordered: .above)
        }
    }

    func hideApplicationName(for itemID: String? = nil) {
        guard let hoveredItemID, itemID == nil || itemID == hoveredItemID else { return }
        self.hoveredItemID = nil
        removeChildWindow(namePanel)
        namePanel.orderOut(nil)
    }

    @objc private func updateIconPreviewVisibility() {
        iconPreviews.setVisible(isVisible && occlusionState.contains(.visible))
    }

    override func orderFront(_ sender: Any?) {
        super.orderFront(sender)
        updateIconPreviewVisibility()
    }

    override func orderOut(_ sender: Any?) {
        iconPreviews.setVisible(false)
        hideApplicationName()
        super.orderOut(sender)
    }
}


private final class ApplicationNameView: NSView {
    private let padding = NSSize(width: 10, height: 5)
    private let drawingOptions: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    private var name = NSAttributedString()

    override var isFlipped: Bool { true }

    func setName(_ value: String, maxWidth: CGFloat) -> NSSize {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byCharWrapping
        name = NSAttributedString(string: value, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style
        ])

        let available = max(1, maxWidth - padding.width * 2)
        let width = min(available, ceil(name.size().width) + 2)
        let textBounds = name.boundingRect(with: NSSize(width: width, height: CGFloat.greatestFiniteMagnitude),
                                           options: drawingOptions)
        needsDisplay = true
        return NSSize(width: width + padding.width * 2, height: ceil(textBounds.height) + padding.height * 2 + 1)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0.15, green: 0.15, blue: 0.17, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        name.draw(with: bounds.insetBy(dx: padding.width, dy: padding.height), options: drawingOptions)
    }
}
