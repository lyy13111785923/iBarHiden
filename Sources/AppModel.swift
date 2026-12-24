import SwiftUI
import Carbon.HIToolbox

enum Page: String, CaseIterable {
    case layout, general, guide, about

    var title: String {
        switch self {
        case .layout: return "菜单栏布局"
        case .general: return "通用设置"
        case .guide: return "使用教程"
        case .about: return "关于 \(AppInfo.name)"
        }
    }

    var symbol: String {
        switch self {
        case .layout: return "list.bullet.rectangle.fill"
        case .general: return "gearshape.fill"
        case .guide: return "book.fill"
        case .about: return "person.crop.circle.fill"
        }
    }

    var tint: [Color] {
        switch self {
        case .layout: return [Color(hex: 0xFFB340), Color(hex: 0xFF7A00)]
        case .general: return [Color(hex: 0x4FC3FF), Color(hex: 0x0A84FF)]
        case .guide: return [Color(hex: 0xFF7EB3), Color(hex: 0xE5488F)]
        case .about: return [Color(hex: 0xB58CFF), Color(hex: 0x7A4DFF)]
        }
    }
}

enum ItemStatus {
    case hidden, visible

    var label: String {
        switch self {
        case .hidden: return "已收纳"
        case .visible: return "常显"
        }
    }

    var color: Color {
        switch self {
        case .hidden: return Color(hex: 0x4FC3FF)
        case .visible: return Color.white.opacity(0.6)
        }
    }
}

struct MenuBarItemInfo: Identifiable {
    let id: String
    let pid: pid_t
    let name: String
    let bundleIdentifier: String?
    let icon: NSImage
    let count: Int
    let hiddenCount: Int
    let visibleCount: Int
    let minX: CGFloat
    let isControlCenter: Bool
    var requestedVisibility: Bool?
    var nativeIconWindow: StatusIconWindow?

    var showsInOverflow: Bool {
        if isControlCenter || bundleIdentifier?.lowercased() == "com.apple.controlcenter" {
            return false
        }
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "control center", "control centre", "controlcenter", "控制中心":
            return false
        default:
            return true
        }
    }

    var currentStatusLabel: String {
        if isPartial { return "部分收纳" }
        if let requestedVisibility, requestedVisibility != (status == .visible) {
            return requestedVisibility ? "待常显" : "待收纳"
        }
        return status.label
    }

    var canMove: Bool {
        guard let id = bundleIdentifier, !id.isEmpty else { return false }
        return !isControlCenter && !id.hasPrefix("com.apple.") && count == 1
    }

    /// 状态完全按系统菜单栏实际可见判断：有图标在分隔条右侧可见 = 常显，全部被藏 = 已收纳
    var status: ItemStatus {
        visibleCount > 0 ? .visible : .hidden
    }

    /// 有图标被分隔条隐藏、又有图标在系统菜单栏显示（仅用于提示/统计）
    var isPartial: Bool {
        hiddenCount > 0 && visibleCount > 0
    }

    var subtitle: String {
        if isControlCenter { return "系统控制中心项目" }
        if let bid = bundleIdentifier { return bid }
        return "PID \(pid)"
    }

    var positionText: String {
        if minX < 0 { return "屏外" }
        return "x \(Int(minX))"
    }
}

enum MenuBarSymbol: String, CaseIterable {
    case ellipsis
    case star = "star.fill"
    case moon = "moon.stars.fill"
    case chevron = "chevron.down"
    case grid = "square.grid.2x2.fill"
    case tray = "tray.fill"

    var title: String {
        switch self {
        case .ellipsis: return "省略号（默认）"
        case .star: return "星星"
        case .moon: return "月亮与星星"
        case .chevron: return "下箭头"
        case .grid: return "方格"
        case .tray: return "收纳盒"
        }
    }

    func image(accessibilityDescription: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let symbol = NSImage(systemSymbolName: rawValue, accessibilityDescription: accessibilityDescription)
            ?? NSImage(systemSymbolName: Self.ellipsis.rawValue, accessibilityDescription: accessibilityDescription)
        let image = symbol?.withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }
}

final class AppModel: ObservableObject {
    @Published var unreadBadges: [String: UnreadBadge] = [:]
    @Published var trusted = AXIsProcessTrusted()
    @Published var movingID: String?
    @Published var items: [MenuBarItemInfo] = []
    /// 展开后仍被系统挤到屏幕外、放不进菜单栏的隐藏图标（显示在菜单栏下方的第二栏里）
    @Published var overflowItems: [MenuBarItemInfo] = []
    @Published var isCollapsed: Bool = false
    @Published var selectedItemID: String?
    @Published var page: Page = .layout
    @Published var hotKeyError: String?
    @Published var launchError: String?
    @Published var toast: String?
    /// 底部临时提示条
    @Published var notice: String?

    @Published var menuBarSymbol: MenuBarSymbol {
        didSet {
            defaults.set(menuBarSymbol.rawValue, forKey: Keys.menuBarSymbol)
            controller?.updateToggleImage()
        }
    }

    @Published var collapseOnLaunch: Bool {
        didSet { defaults.set(collapseOnLaunch, forKey: Keys.collapseOnLaunch) }
    }

    /// 展开时是否把所有被收纳的图标换行显示到菜单栏下方的第二栏（刘海屏推荐）
    @Published var expandInPanel: Bool {
        didSet {
            defaults.set(expandInPanel, forKey: Keys.expandInPanel)
            controller?.expandSettingChanged()
        }
    }

    @Published var autoCollapseOnMouseLeave: Bool {
        didSet {
            defaults.set(autoCollapseOnMouseLeave, forKey: Keys.autoCollapseOnMouseLeave)
            controller?.autoCollapseSettingChanged()
        }
    }

    @Published var autoCollapseOnAppSwitch: Bool {
        didSet { defaults.set(autoCollapseOnAppSwitch, forKey: Keys.autoCollapseOnAppSwitch) }
    }

    @Published var hotKeyEnabled: Bool {
        didSet {
            defaults.set(hotKeyEnabled, forKey: Keys.hotKeyEnabled)
            HotKeyCenter.shared.refresh(model: self)
        }
    }

    @Published var hotKeyCode: UInt32 {
        didSet {
            defaults.set(Int(hotKeyCode), forKey: Keys.hotKeyCode)
            HotKeyCenter.shared.refresh(model: self)
        }
    }

    @Published var hotKeyModifiers: UInt32 {
        didSet {
            defaults.set(Int(hotKeyModifiers), forKey: Keys.hotKeyModifiers)
            HotKeyCenter.shared.refresh(model: self)
        }
    }

    @Published var launchAtLogin: Bool = false

    weak var controller: StatusBarController?
    private let defaults = UserDefaults.standard
    private var noticeWork: DispatchWorkItem?

    private enum Keys {
        static let menuBarSymbol = "BarHider.menuBarSymbol"
        static let collapseOnLaunch = "BarHider.collapseOnLaunch"
        static let expandInPanel = "BarHider.expandInPanel"
        static let autoCollapseOnMouseLeave = "BarHider.autoCollapseOnMouseLeave"
        static let autoCollapseOnAppSwitch = "BarHider.autoCollapseOnAppSwitch"
        static let hotKeyEnabled = "BarHider.hotKeyEnabled"
        static let hotKeyCode = "BarHider.hotKeyCode"
        static let hotKeyModifiers = "BarHider.hotKeyModifiers"
    }

    /// 统计 BarHider 管理的图标，沿用收纳栏的系统项目过滤规则。
    var hiddenTotal: Int { items.lazy.filter(\.showsInOverflow).reduce(0) { $0 + $1.hiddenCount } }
    var visibleTotal: Int { items.lazy.filter(\.showsInOverflow).reduce(0) { $0 + $1.visibleCount } }

    init() {
        let d = UserDefaults.standard
        menuBarSymbol = d.string(forKey: Keys.menuBarSymbol).flatMap(MenuBarSymbol.init(rawValue:)) ?? .ellipsis
        collapseOnLaunch = (d.object(forKey: Keys.collapseOnLaunch) as? Bool) ?? true
        expandInPanel = (d.object(forKey: Keys.expandInPanel) as? Bool) ?? true
        autoCollapseOnMouseLeave = (d.object(forKey: Keys.autoCollapseOnMouseLeave) as? Bool) ?? false
        autoCollapseOnAppSwitch = (d.object(forKey: Keys.autoCollapseOnAppSwitch) as? Bool) ?? true
        hotKeyEnabled = (d.object(forKey: Keys.hotKeyEnabled) as? Bool) ?? true
        hotKeyCode = UInt32((d.object(forKey: Keys.hotKeyCode) as? Int) ?? Int(kVK_ANSI_B))
        hotKeyModifiers = UInt32((d.object(forKey: Keys.hotKeyModifiers) as? Int) ?? Int(cmdKey | optionKey))
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    // MARK: - Actions

    func showNotice(_ text: String) {
        noticeWork?.cancel()
        notice = text
        let work = DispatchWorkItem { [weak self] in self?.notice = nil }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    func openAccessibility() {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func setItemVisibility(_ item: MenuBarItemInfo, visible: Bool) {
        controller?.setVisibility(of: item, visible: visible)
    }

    func clearItemVisibility(_ item: MenuBarItemInfo) {
        controller?.clearVisibility(of: item)
    }

    func toggleCollapsed() {
        controller?.setCollapsed(!isCollapsed, animated: true, source: "model.toggleCollapsed")
    }

    func refreshItems() {
        controller?.rescan()
    }

    func resetSeparatorPosition() {
        controller?.resetSeparatorPosition()

    }

    func updateLaunchAtLogin(_ enabled: Bool) {
        if let error = LaunchAtLogin.set(enabled) {
            launchError = "设置失败：\(error)"
            launchAtLogin = LaunchAtLogin.isEnabled
            return
        }
        launchAtLogin = LaunchAtLogin.isEnabled
        if enabled && !launchAtLogin {
            launchError = "系统未接受开机自启设置，请先把 \(AppInfo.name) 拖入“应用程序”文件夹后重试。"
        } else {
            launchError = nil
        }
    }

    func openOverflowItem(_ item: MenuBarItemInfo) {
        controller?.setCollapsed(true, animated: true)
        StatusItemActions.press(item) { [weak self] in self?.openApp(item) }
    }

    private func runningApplication(for item: MenuBarItemInfo) -> NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: item.pid), !app.isTerminated,
              app.bundleIdentifier == item.bundleIdentifier else { return nil }
        return app
    }

    func openOverflowApp(_ item: MenuBarItemInfo, preferMainWindow: Bool = false) {
        controller?.setCollapsed(true, animated: false)
        guard preferMainWindow, let app = runningApplication(for: item) else {
            openApp(item)
            return
        }
        _ = app.unhide()
        StatusItemActions.raiseMainWindow(of: app) { [weak self] raised in
            // Some menu bar apps only create a window in response to a normal launch request.
            if !raised || !app.activate(options: []) { self?.openApp(item) }
        }
    }

    func canQuitOverflowApp(_ item: MenuBarItemInfo) -> Bool {
        appToQuit(for: item) != nil
    }

    func quitOverflowApp(_ item: MenuBarItemInfo) {
        guard let app = appToQuit(for: item) else { return }
        if app.terminate() {
            controller?.setCollapsed(true, animated: false)
        } else {
            showNotice("无法退出「\(item.name)」")
        }
    }

    private func appToQuit(for item: MenuBarItemInfo) -> NSRunningApplication? {
        guard item.pid != getpid(), item.showsInOverflow,
              let identifier = item.bundleIdentifier, !identifier.hasPrefix("com.apple.") else { return nil }
        return runningApplication(for: item)
    }

    func openApp(_ item: MenuBarItemInfo) {
        if item.isControlCenter {
            if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        if let bid = item.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
            return
        }
        if let app = NSRunningApplication(processIdentifier: item.pid) {
            app.activate(options: [.activateAllWindows])
        }
    }
}
