import AppKit
import ApplicationServices

struct VisibilityStore {
    var defaults = UserDefaults.standard
    private let key = "BarHider.visibleByBundle"

    var pinnedBundles: [String] {
        (defaults.dictionary(forKey: key) ?? [:])
            .compactMap { entry in (entry.value as? Bool) == true ? entry.key : nil }
            .sorted()
    }

    subscript(bundle: String) -> Bool? {
        get { defaults.dictionary(forKey: key)?[bundle] as? Bool }
        nonmutating set {
            var entries = defaults.dictionary(forKey: key) ?? [:]
            entries[bundle] = newValue
            defaults.set(entries, forKey: key)
        }
    }
}

enum StatusItemActions {
    // Use Quartz coordinates for both the window bounds and synthetic events.
    static func destination(source: CGRect, separator: CGRect, toggle: CGRect, visible: Bool, usable: CGRect) -> CGPoint? {
        guard usable.contains(source), usable.contains(separator),
              source.height >= 12, source.height <= usable.height + 2,
              usable.contains(toggle), toggle.minX >= separator.maxX - 1,
              !visible || toggle.minX - source.width >= usable.minX,
              source.width >= 6, separator.width >= 4,
              abs(source.midY - separator.midY) < 6,
              visible ? source.maxX <= separator.minX + 1 : source.minX >= separator.maxX - 1
        else { return nil }
        let point = CGPoint(x: visible ? toggle.maxX - 1 : separator.minX + 1, y: separator.midY)
        return usable.contains(point) ? point : nil
    }

    static var inputFree: Bool {
        NSEvent.pressedMouseButtons == 0 &&
        NSEvent.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
    }

    static func isExposed(_ target: RawStatusWindow) -> Bool {
        let center = CGPoint(x: target.frame.midX, y: target.frame.midY)
        guard let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              let hit = list.first(where: { entry in
                  guard let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                        let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
                  return rect.contains(center) && (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0
              }) else { return false }
        return hit[kCGWindowNumber as String] as? Int == target.windowID &&
            hit[kCGWindowOwnerPID as String] as? Int == Int(target.pid)
    }

    static func move(_ target: RawStatusWindow, to point: CGPoint) -> String? {
        guard AXIsProcessTrusted() else { return "需要在系统设置中允许辅助功能" }
        guard inputFree else { return "请松开鼠标和修饰键后重试" }
        guard isExposed(target), let source = CGEventSource(stateID: .hidSystemState)
        else { return "原图标被遮挡，请关闭遮挡菜单栏的窗口后重试" }
        let start = CGPoint(x: target.frame.midX, y: target.frame.midY)
        let steps: [(CGEventType, CGPoint)] = [
            (.leftMouseDown, start),
            (.leftMouseDragged, CGPoint(x: start.x + (point.x > start.x ? 6 : -6), y: start.y)),
            (.leftMouseDragged, point), (.leftMouseUp, point)
        ]
        let events = steps.compactMap { type, location -> CGEvent? in
            let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left)
            event?.flags = .maskCommand
            return event
        }
        guard events.count == steps.count else { return "无法创建拖动事件" }
        for (index, event) in events.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.06) {
                event.post(tap: .cghidEventTap)
            }
        }
        return nil
    }

    static func raiseMainWindow(of app: NSRunningApplication, completion: @escaping (Bool) -> Void) {
        guard AXIsProcessTrusted() else { completion(false); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let raised = !app.isTerminated && raiseMainWindow(pid: app.processIdentifier)
            DispatchQueue.main.async { completion(raised) }
        }
    }

    private static func raiseMainWindow(pid: pid_t) -> Bool {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.5)
        for attribute in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(application, attribute as CFString, &value) == .success,
                  let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { continue }
            let window = value as! AXUIElement
            var minimized: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success,
               minimized as? Bool == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            return AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success
        }
        return false
    }

    static func press(_ item: MenuBarItemInfo, fallback: @escaping () -> Void) {
        guard AXIsProcessTrusted(), !item.isControlCenter, item.count == 1,
              NSRunningApplication(processIdentifier: item.pid)?.bundleIdentifier == item.bundleIdentifier
        else { fallback(); return }
        let pid = item.pid
        DispatchQueue.global(qos: .userInitiated).async {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.6)
            var bar: CFTypeRef?
            var children: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute as CFString, &bar) == .success,
                  let bar, CFGetTypeID(bar) == AXUIElementGetTypeID(),
                  AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
                  let items = children as? [AXUIElement], items.count == 1 else {
                DispatchQueue.main.async { fallback() }
                return
            }
            let result = AXUIElementPerformAction(items[0], kAXPressAction as CFString)
            // Some menus block AX until dismissal. Do not open a second app window on timeout.
            if result != .success && result != .cannotComplete {
                DispatchQueue.main.async { fallback() }
            }
        }
    }
}
