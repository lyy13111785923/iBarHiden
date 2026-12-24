import AppKit

final class Receiver: NSObject {
    var clicks: [String] = []
    @objc func click(_ sender: NSStatusBarButton) { clicks.append(sender.toolTip!) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let receiver = Receiver()
let names = ["ellipsis", "star.fill", "message.fill"]
let items = names.map { name -> NSStatusItem in
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    StatusIconHover.configure(item, image: NSImage(systemSymbolName: name, accessibilityDescription: nil)!,
                              name: name, target: receiver, action: #selector(Receiver.click(_:)))
    return item
}
defer { items.forEach { NSStatusBar.system.removeStatusItem($0) } }
RunLoop.current.run(until: Date().addingTimeInterval(0.6))
let buttons = items.compactMap { $0.button }
let windows = buttons.compactMap { $0.window?.windowNumber }
print("Window IDs", windows)
guard Set(windows).count == names.count else { exit(1) }
let highlights = buttons.compactMap { $0.subviews.compactMap { $0 as? StatusIconHover }.first }
guard highlights.count == names.count else { exit(2) }
for (i, button) in buttons.enumerated() {
    let window = button.window!
    let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
    guard window.contentView?.hitTest(point) === button else { exit(3) }
    let tracking = NSEvent.enterExitEvent(with: .mouseEntered, location: point, modifierFlags: [.command], timestamp: 0,
                                          windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                          trackingNumber: 0, userData: nil)!
    highlights.forEach { $0.mouseExited(with: tracking) }
    highlights[i].mouseEntered(with: tracking)
    guard highlights.filter({ $0.hovered }) == [highlights[i]] else { exit(4) }
    button.highlight(true)
    guard buttons.filter({ $0.isHighlighted }) == [button] else { exit(5) }
    button.highlight(false)
    button.performClick(nil)
}
guard receiver.clicks == names else { exit(6) }
print("PASS Separate NSStatusItem windows, native hit testing, Command hover, highlight and actions")
