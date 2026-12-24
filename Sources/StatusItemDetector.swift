import AppKit

struct RawStatusWindow {
    let pid: pid_t
    let ownerName: String
    let windowID: Int
    let frame: CGRect
    let isOnScreen: Bool
}

enum StatusItemDetector {
    /// 主屏菜单栏高度（刘海屏会更大）
    static func menuBarHeight(for screen: NSScreen? = nil) -> CGFloat {
        guard let s = screen ?? NSScreen.main else { return 24 }
        return max(24, s.safeAreaInsets.top, s.frame.maxY - s.visibleFrame.maxY)
    }

    static func bounds(_ screen: NSScreen) -> CGRect {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return CGDisplayBounds(CGMainDisplayID()) }
        return CGDisplayBounds(id.uint32Value)
    }

    static func usableBar(_ screen: NSScreen) -> CGRect {
        var area = bounds(screen)
        area.size.height = menuBarHeight(for: screen)
        if let right = screen.auxiliaryTopRightArea, right.width > 0 {
            area.origin.x = area.maxX - right.width
            area.size.width = right.width
        }
        return area
    }

    /// 扫描所有位于菜单栏层级（statusWindow）的窗口，排除自身进程
    static func scan(excludingPid: pid_t, screen: NSScreen? = nil) -> [RawStatusWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        guard let screen = screen ?? NSScreen.main else { return [] }
        let barHeight = menuBarHeight(for: screen)
        let display = bounds(screen)
        let others = NSScreen.screens.filter { $0 != screen }.map(bounds)
        var out: [RawStatusWindow] = []

        for w in list {
            guard let layer = w[kCGWindowLayer as String] as? Int, layer == statusLayer else { continue }
            guard let pidNum = w[kCGWindowOwnerPID as String] as? Int else { continue }
            let pid = pid_t(pidNum)
            if pid == excludingPid { continue }

            guard let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }

            let owner = (w[kCGWindowOwnerName as String] as? String) ?? "未知"
            if owner.contains("Window Server") || owner.contains("WindowServer") { continue }

            // 过滤掉菜单栏以外的同层级窗口（弹窗、通知等）
            if rect.height < 12 || rect.height > barHeight + 12 { continue }
            if rect.width < 2 || rect.width > 500 { continue }
            if rect.minY < display.minY - 3 || rect.minY > display.minY + barHeight { continue }
            let isOnScreen = (w[kCGWindowIsOnscreen as String] as? Bool) ?? false
            if rect.minX >= display.maxX ||
                (isOnScreen && others.contains(where: { $0.contains(rect) })) { continue }
            // 输入法指示器偶尔会停在原点；不要把真正位于菜单栏左侧的 App 图标一并过滤。
            let normalizedOwner = owner.lowercased()
            if abs(rect.minX - display.minX) <= 1 && rect.maxX <= display.minX + 60 &&
                (normalizedOwner.contains("input") || normalizedOwner.contains("输入法")) {
                continue
            }

            out.append(RawStatusWindow(pid: pid,
                                       ownerName: owner,
                                       windowID: (w[kCGWindowNumber as String] as? Int) ?? 0,
                                       frame: rect,
                                       isOnScreen: isOnScreen))
        }
        return out
    }

    static func windowFrame(windowID: Int) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow],
                                                    CGWindowID(windowID)) as? [[String: Any]],
              let bounds = list.first?[kCGWindowBounds as String] as? NSDictionary else {
            return nil
        }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }
}
