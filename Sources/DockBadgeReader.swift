import AppKit
import ApplicationServices

struct UnreadBadge: Equatable {
    let text: String

    init?(_ label: String) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["•", "●", "!"].contains(trimmed) || label == " " {
            text = ""
            return
        }
        let hasPlus = trimmed.hasSuffix("+") || trimmed.hasSuffix("＋")
        let digits = hasPlus ? trimmed.dropLast() : trimmed[...]
        let values = digits.compactMap(\.wholeNumberValue)
        guard !digits.isEmpty, values.count == digits.count, values.allSatisfy({ $0 < 10 }),
              values.contains(where: { $0 > 0 }) else { return nil }
        let normalized = values.drop(while: { $0 == 0 }).map(String.init).joined()
        text = normalized.count > 2 ? "99+" : normalized + (hasPlus ? "+" : "")
    }

    var accessibilityDescription: String {
        text.isEmpty ? "有通知" : "未读 \(text)"
    }
}

enum DockBadgeReader {
    struct Target {
        let pid: pid_t
        let bundleIdentifier: String
        let appPath: String?
    }

    // AppKit does not expose another app's dockTile directly. Read only the
    // explicit status label, and match the Dock tile by application URL.
    static func read(dockPID: pid_t?, targets: [Target]) -> [String: UnreadBadge] {
        guard AXIsProcessTrusted() else { return [:] }
        let byPath = Dictionary(grouping: targets, by: \.appPath)
        var result: [String: UnreadBadge] = [:]
        if let dockPID, !byPath.keys.compactMap({ $0 }).isEmpty {
            let dock = AXUIElementCreateApplication(dockPID)
            AXUIElementSetMessagingTimeout(dock, 0.35)
            let lists = children(of: dock).filter { string($0, kAXRoleAttribute) == kAXListRole }
            for entry in lists.flatMap({ children(of: $0) }) {
                guard string(entry, kAXSubroleAttribute) == "AXApplicationDockItem",
                      let url = attribute(entry, kAXURLAttribute) as? URL, url.isFileURL,
                      let matched = byPath[url.resolvingSymlinksInPath().standardizedFileURL.path],
                      let badge = badge(for: entry) else { continue }
                for target in matched { result[target.bundleIdentifier] = badge }
            }
        }
        for target in targets where result[target.bundleIdentifier] == nil {
            // A few status items expose their own status label even with no Dock tile.
            let app = AXUIElementCreateApplication(target.pid)
            AXUIElementSetMessagingTimeout(app, 0.25)
            guard let bar = attribute(app, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { continue }
            let items = children(of: bar as! AXUIElement)
            if items.count == 1, let badge = badge(for: items[0]) {
                result[target.bundleIdentifier] = badge
            }
        }
        return result
    }

    private static func badge(for element: AXUIElement) -> UnreadBadge? {
        guard let label = string(element, "AXStatusLabel") else { return nil }
        return UnreadBadge(label)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
