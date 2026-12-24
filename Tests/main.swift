import AppKit

let key = "BarHider.Tests.\(UUID())"
let defaults = UserDefaults(suiteName: key)!
defer { defaults.removePersistentDomain(forName: key) }
let store = VisibilityStore(defaults: defaults)
store["test.A"] = false
store["test.B"] = true
let restored = VisibilityStore(defaults: defaults)
precondition(restored["test.A"] == false && restored["test.B"] == true && restored.pinnedBundles == ["test.B"])
restored["test.A"] = nil
precondition(store["test.A"] == nil && store["test.B"] == true)
print("PASS 独立偏好、重新读取和清除")

precondition(MenuBarSymbol.ellipsis.rawValue == "ellipsis")
for symbol in MenuBarSymbol.allCases {
    precondition(NSImage(systemSymbolName: symbol.rawValue, accessibilityDescription: nil) != nil)
    precondition(symbol.image(accessibilityDescription: "展开 / 收起")?.isTemplate == true)
}
print("PASS 默认省略号和所有菜单栏符号都可用")

let bar = CGRect(x: -600, y: 100, width: 600, height: 32)
let sep = CGRect(x: -300, y: 100, width: 10, height: 32)
let toggle = CGRect(x: -290, y: 100, width: 20, height: 32)
func destination(_ x: CGFloat, _ visible: Bool) -> CGPoint? {
    StatusItemActions.destination(source: CGRect(x: x, y: 100, width: 28, height: 32),
                                  separator: sep, toggle: toggle, visible: visible, usable: bar)
}
precondition(destination(-370, true)!.x > toggle.midX)
precondition(destination(-270, false)!.x < sep.midX)
precondition(destination(-370, false) == nil && destination(-270, true) == nil)
precondition(destination(-610, true) == nil && destination(5, false) == nil)
print("PASS 跨分隔条方向、负坐标、遮挡和区域边界")

let fit = OverflowLayout.panelSize(count: 13, maxWidth: 600)
precondition(fit.height == 54)
precondition(OverflowLayout.rows(Array(0..<13), maxWidth: 220).map(\.count) == [5, 5, 3])
precondition(OverflowLayout.panelSize(count: 13, maxWidth: 220).height == 138)
print("PASS 收纳栏单行和多行布局")

let zone = StatusBarController.interactiveZone(frames: [
    nil, CGRect(x: 800, y: 900, width: 400, height: 54),
    CGRect(x: 1150, y: 960, width: 28, height: 28)
])
precondition(!zone.contains(CGPoint(x: 500, y: 400)))
precondition(zone.contains(CGPoint(x: 1100, y: 920)))
precondition(zone.contains(CGPoint(x: 1160, y: 957)))
print("PASS 外部点击与面板间隙")

let notchBar = CGRect(x: 1010, y: 0, width: 790, height: 44)
let boundary = CGRect(x: 1152, y: 0, width: 26, height: 43)
let covered = CGRect(x: 811, y: 0, width: 47, height: 43)
precondition(StatusItemActions.destination(source: covered, separator: boundary, toggle: CGRect(x: 1178, y: 0, width: 38, height: 43), visible: true, usable: notchBar) == nil)
let original = MenuBarItemInfo(id: "sample", pid: 123, name: "Test", bundleIdentifier: "test.app",
                               icon: NSImage(size: NSSize(width: 16, height: 16)), count: 1,
                               hiddenCount: 1, visibleCount: 0, minX: 811, isControlCenter: false)
var pendingNative = original
pendingNative.requestedVisibility = true
precondition(pendingNative.status == .hidden && pendingNative.currentStatusLabel == "待常显")
precondition(original.currentStatusLabel == "已收纳")
print("PASS 原图标被刘海遮挡时保留常显选择，实际状态显示待常显")

func overflowCandidate(_ name: String, bundle: String? = nil, isControlCenter: Bool = false) -> MenuBarItemInfo {
    MenuBarItemInfo(id: name, pid: 456, name: name, bundleIdentifier: bundle, icon: original.icon,
                    count: 1, hiddenCount: 1, visibleCount: 0, minX: -1, isControlCenter: isControlCenter)
}
let overflowCandidates = [
    overflowCandidate("控制中心"),
    overflowCandidate(" Control Center "),
    overflowCandidate("系统模块", bundle: "com.apple.controlcenter"),
    overflowCandidate("已识别的系统模块", isControlCenter: true),
    original
]
precondition(overflowCandidates.filter(\.showsInOverflow).map(\.id) == [original.id])
print("PASS 收纳栏按标记、标识和名称排除控制中心")

let counts = AppModel()
let controlCenter = MenuBarItemInfo(id: "system", pid: 457, name: "控制中心", bundleIdentifier: "com.apple.controlcenter",
                                    icon: original.icon, count: 8, hiddenCount: 4, visibleCount: 4,
                                    minX: -1, isControlCenter: true)
let visibleApp = MenuBarItemInfo(id: "visible", pid: 458, name: "Visible", bundleIdentifier: "test.visible",
                                 icon: original.icon, count: 1, hiddenCount: 0, visibleCount: 1,
                                 minX: 1200, isControlCenter: false)
counts.items = [controlCenter] + Array(repeating: original, count: 12) + Array(repeating: visibleApp, count: 6)
precondition(counts.hiddenTotal == 12 && counts.visibleTotal == 6)
print("PASS 统计排除控制中心的四个屏外窗口和四个常显窗口")

let display = CGRect(x: 0, y: 0, width: 1800, height: 1169)
let oldToggle = CGRect(x: 1178, y: 0, width: 38, height: 43)
let leadingToggle = oldToggle.offsetBy(dx: -38, dy: 0)
precondition(StatusBarController.leadingOffset(toggle: oldToggle, boundary: 1140, display: display) == 624)
precondition(StatusBarController.leadingOffset(toggle: leadingToggle, boundary: 1140, display: display) == nil)
let exposed = CGRect(x: 1060, y: 0, width: 47, height: 43)
let drop = StatusItemActions.destination(source: exposed, separator: boundary, toggle: oldToggle,
                                         visible: true, usable: notchBar)
precondition(drop!.x > oldToggle.midX && drop!.x < oldToggle.maxX)
print("PASS 常显落点在开关右半侧、开关左侧有空隙时重新定位")

for url in try! FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "Resources/MenuBarIcons"), includingPropertiesForKeys: nil)
where url.pathExtension == "png" {
    let bitmap = NSBitmapImageRep(data: try! Data(contentsOf: url))!
    var solid = 0
    for y in 0..<bitmap.pixelsHigh {
        for x in 0..<bitmap.pixelsWide {
            if bitmap.colorAt(x: x, y: y)!.alphaComponent > 0.5 { solid += 1 }
        }
    }
    precondition(solid > 50 && solid < bitmap.pixelsWide * bitmap.pixelsHigh * 4 / 5)
}
let monochrome = MenuBarIcon.image(for: original)
precondition(monochrome.isTemplate && !original.icon.isTemplate)
print("PASS 单色模板有透明背景且不修改原图")

// A solid colored tile is not a glyph. A mark on the same tile can be isolated.
let bitmap = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bitmap.setFillColor(red: 0.3, green: 0.5, blue: 0.9, alpha: 1)
bitmap.fill(CGRect(x: 5, y: 5, width: 54, height: 54))
precondition(MenuBarIcon.silhouette(bitmap.makeImage()!) == nil)
bitmap.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
bitmap.fill(CGRect(x: 27, y: 19, width: 10, height: 26))
precondition(MenuBarIcon.silhouette(bitmap.makeImage()!)!.width < 64)
print("PASS 有底板的应用图标可提取前景，纯色块回退到文字标记")

precondition(UnreadBadge("3")?.text == "3")
precondition(UnreadBadge("９＋")?.text == "9+")
precondition(UnreadBadge("100")?.text == "99+")
precondition(UnreadBadge("•")?.text == "")
precondition(UnreadBadge("0") == nil && UnreadBadge("更新 3.0") == nil)
print("PASS 未读数字、圆点、上限与清零")

let iconFrame = CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
precondition(NativeStatusIconCapture.prepare(iconFrame.makeImage()!) == nil)
iconFrame.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
iconFrame.fill(CGRect(x: 4, y: 3, width: 9, height: 7))
let darkFrame = iconFrame.makeImage()!
let darkNativeIcon = NativeStatusIconCapture.prepare(darkFrame)!
precondition(darkNativeIcon.image.width == 9 && darkNativeIcon.image.height == 7)
precondition(darkNativeIcon.needsLightBackground)
let clipped = NSBitmapImageRep(cgImage: darkNativeIcon.image)
precondition(clipped.colorAt(x: 4, y: 3)!.alphaComponent > 0.99)
iconFrame.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
iconFrame.fill(CGRect(x: 4, y: 3, width: 9, height: 7))
precondition(NativeStatusIconCapture.prepare(iconFrame.makeImage()!)?.needsLightBackground == false)
iconFrame.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
precondition(NativeStatusIconCapture.prepare(iconFrame.makeImage()!) == nil)
print("PASS 原图标裁切、透明背景、深色图标对比度和空白帧回退")

var refreshInterval = IconRefreshInterval()
precondition((0..<5).map { _ in refreshInterval.nextDelay(fingerprint: 17) } == [3, 3, 6, 12, 12])
precondition(refreshInterval.nextDelay(fingerprint: 18) == 3)
precondition((0..<4).map { _ in refreshInterval.nextDelay(fingerprint: nil) } == [6, 15, 30, 30])
precondition(refreshInterval.nextDelay(fingerprint: 18) == 3)
precondition(NativeStatusIconCapture.prepare(darkFrame)?.fingerprint == darkNativeIcon.fingerprint)
print("PASS 原图标静态降频、失败退避和画面恢复")
