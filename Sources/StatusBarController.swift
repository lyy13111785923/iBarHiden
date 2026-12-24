import AppKit
import SwiftUI

enum DebugLog {
    static var enabled: Bool {
        ProcessInfo.processInfo.environment["BARHIDER_DEBUG"] == "1" || UserDefaults.standard.bool(forKey: "BarHider.debug")
    }

    static func write(_ text: String, to path: String = "/tmp/barhider-calls.log") {
        guard enabled else { return }
        let line = text.hasSuffix("\n") ? text : text + "\n"
        let url = URL(fileURLWithPath: path)
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}

private struct CachedGroup {
    let pid: pid_t
    let ownerName: String
    let name: String
    let bundleIdentifier: String?
    let icon: NSImage
    let count: Int
    let isControlCenter: Bool
    var lastMinX: CGFloat
}

final class StatusBarController: NSObject {
    private let model: AppModel
    private var toggleItem: NSStatusItem!
    private var separatorItem: NSStatusItem!
    private let background = ZoneBackgroundWindow()
    private let overflowPanel = OverflowPanelWindow()

    private var refreshTimer: Timer?
    private var layoutTimer: Timer?
    private var screenRefresh: DispatchWorkItem?
    private var lastDisplayBounds: CGRect?
    private var itemMoveInProgress = false
    private var mouseMonitor: Any?
    private var clickMonitor: Any?
    private var localClickMonitor: Any?
    private var localMouseMonitor: Any?
    private var pendingCollapse: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private var lastSignature = ""
    private var overflowSignature = ""
    private var cache: [String: CachedGroup] = [:]
    private var lastLogLine = ""

    private let toggleName = "BarHiderToggle"
    private let separatorName = "BarHiderSeparator"
    private let defaultToggleSeed: Double = 270
    private let defaultSeparatorSeed: Double = 320

    var onOpenSettings: (() -> Void)?

    init(model: AppModel) {
        self.model = model
        super.init()
        seedPositionIfNeeded()
        setupOverflowPanel()
        createItems()
        observeWorkspace()
        startTimer()
    }

    // MARK: - Setup

    private func setupOverflowPanel() {
        let view = OverflowBarView(onIconHover: { [weak overflowPanel] item, hovered in
            if hovered {
                let appName = NSRunningApplication(processIdentifier: item.pid)?.localizedName ?? item.name
                overflowPanel?.showApplicationName(appName, for: item.id)
            } else {
                overflowPanel?.hideApplicationName(for: item.id)
            }
        }, iconPreviews: overflowPanel.iconPreviews)
        let hosting = NSHostingView(rootView: view.environmentObject(model))
        hosting.frame = NSRect(x: 0, y: 0, width: 100, height: 54)
        hosting.autoresizingMask = [.width, .height]
        overflowPanel.contentView = hosting
    }

    private func seedPositionIfNeeded() {
        let d = UserDefaults.standard
        let sepKey = "NSStatusItem Preferred Position \(separatorName)"
        let togKey = "NSStatusItem Preferred Position \(toggleName)"
        if d.object(forKey: sepKey) == nil { d.set(defaultSeparatorSeed, forKey: sepKey) }
        if d.object(forKey: togKey) == nil { d.set(defaultToggleSeed, forKey: togKey) }
    }

    private func createToggle() {
        let toggle = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        toggle.autosaveName = toggleName
        toggleItem = toggle
        if let image = model.menuBarSymbol.image(accessibilityDescription: AppInfo.name) {
            StatusIconHover.configure(toggle, image: image, name: AppInfo.name,
                                      target: self, action: #selector(statusClicked(_:)))
        }
    }

    func updateToggleImage() {
        toggleItem?.button?.image = model.menuBarSymbol.image(accessibilityDescription: AppInfo.name)
    }

    private func createItems() {
        createToggle()
        let separator = NSStatusBar.system.statusItem(withLength: 10)
        separator.autosaveName = separatorName
        separator.button?.image = nil
        separator.button?.title = ""
        separator.button?.toolTip = "分隔条：左侧图标会在收起时隐藏"
        separatorItem = separator
    }

    func applyInitialState() {
        // 启动时先趁所有图标都在屏幕上完整扫描一次并写入缓存，再执行收起
        refreshItems()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.refreshItems()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            self.refreshItems()
            self.setCollapsed(self.model.collapseOnLaunch, animated: false, source: "applyInitial")
            self.ready = true
        }
    }

    private func observeWorkspace() {
        let wnc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                if name == NSWorkspace.didTerminateApplicationNotification {
                    self.cache = self.cache.filter { $0.value.pid != app.processIdentifier }
                    self.tried = self.tried.filter { !$0.hasPrefix("\(app.processIdentifier)-") }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.refreshItems() }
            })
        }
        observers.append(wnc.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                         object: nil, queue: .main) { [weak self] note in
            guard let self = self, !self.itemMoveInProgress,
                  !self.model.isCollapsed, self.model.autoCollapseOnAppSwitch else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.processIdentifier == getpid() {
                return
            }
            self.setCollapsed(true, animated: true, source: "appSwitch:\(note.userInfo?[NSWorkspace.applicationUserInfoKey].map { ($0 as? NSRunningApplication)?.localizedName ?? "?" } ?? "?")")
        })
        observers.append(wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                         object: nil, queue: .main) { [weak self] _ in
            self?.scheduleScreenRefresh()
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            self?.scheduleScreenRefresh()
        })
    }

    private func scheduleScreenRefresh() {
        screenRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.screenRefresh = nil
            guard !self.itemMoveInProgress else { self.scheduleScreenRefresh(); return }
            self.tried.removeAll()
            self.alignmentAttempts = 0
            self.pendingGap = nil
            self.refreshItems()
        }
        screenRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func startTimer() {
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshItems()
            self?.refreshBadges()
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer

        let ltimer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            self?.checkTogglePosition()
        }
        RunLoop.main.add(ltimer, forMode: .common)
        layoutTimer = ltimer
    }

    private var activeScreen: NSScreen? { toggleItem?.button?.window?.screen ?? NSScreen.main }

    private var pendingGap: CGRect?
    private var alignmentAttempts = 0

    // Removing the toggle moves everything on its left one toggle width to the right.
    // Reinsert it at the resulting separator edge without moving the separator itself.
    static func leadingOffset(toggle: CGRect, boundary: CGFloat, display: CGRect) -> CGFloat? {
        guard display.contains(toggle), boundary >= display.minX,
              toggle.minX - boundary > 4 else { return nil }
        return max(0, display.maxX - boundary - toggle.width + 2)
    }

    private func checkTogglePosition() {
        guard ready, !itemMoveInProgress, StatusItemActions.inputFree, !showingMenu,
              let frame = toggleItem.button?.window?.frame else { return }
        if !NSScreen.screens.contains(where: { $0.frame.intersects(frame) }),
           frame.maxX < (NSScreen.screens.map { $0.frame.minX }.min() ?? 0) {
            resetSeparatorPosition()
            return
        }
        guard screenRefresh == nil, let screen = toggleItem.button?.window?.screen,
              let boundary = separatorItem.button?.window?.frame.maxX,
              model.items.contains(where: { $0.status == .visible && !$0.isControlCenter &&
                                             $0.minX >= boundary - 1 && $0.minX < frame.minX - 4 }),
              let offset = Self.leadingOffset(toggle: frame, boundary: boundary, display: screen.frame) else {
            pendingGap = nil
            alignmentAttempts = 0
            return
        }
        let gap = CGRect(x: boundary, y: frame.minY, width: frame.minX - boundary, height: frame.height)
        guard pendingGap == gap else { pendingGap = gap; return }
        guard alignmentAttempts < 2 else { return }
        alignmentAttempts += 1
        pendingGap = nil
        let previous = UserDefaults.standard.double(forKey: "NSStatusItem Preferred Position \(toggleName)")
        itemMoveInProgress = true
        repositionToggle(offset: offset)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            let newFrame = self.toggleItem.button?.window?.frame ?? .null
            let dividerEdge = self.separatorItem.button?.window?.frame.maxX ?? .infinity
            if !screen.frame.contains(newFrame) || newFrame.minX < dividerEdge - 1 {
                self.repositionToggle(offset: previous > 0 ? previous : self.defaultToggleSeed)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.itemMoveInProgress = false }
            } else {
                self.itemMoveInProgress = false
            }
        }
    }

    private func repositionToggle(offset: CGFloat) {
        NSStatusBar.system.removeStatusItem(toggleItem)
        UserDefaults.standard.set(offset, forKey: "NSStatusItem Preferred Position \(toggleName)")
        createToggle()
    }

    // MARK: - Collapse / Expand

    /// 当前展开时是否走“换行到第二栏”的展示方式
    private var usePanelMode: Bool { model.expandInPanel }

    func setCollapsed(_ collapsed: Bool, animated: Bool, source: String = "unknown") {
        guard !itemMoveInProgress else { return }
        appendCallLog("setCollapsed(\(collapsed)) from \(source) panel=\(usePanelMode)")
        model.isCollapsed = collapsed
        cancelPendingCollapse()
        if collapsed {
            separatorItem?.length = 10000
            background.orderOut(nil)
            overflowPanel.orderOut(nil)
            stopMouseMonitor()
            stopClickMonitor()
        } else {
            // 换行模式：分隔条保持超长，隐藏图标继续留在屏幕外，改由第二栏浮层展示，避免刘海遮挡
            separatorItem?.length = usePanelMode ? 10000 : 10
            schedulePostLayoutUpdate()
            startMouseMonitorIfNeeded()
            startClickMonitor()
        }
        refreshItems()
        if !collapsed { refreshBadges() }
    }

    func expandSettingChanged() {
        if !model.isCollapsed {
            setCollapsed(false, animated: false, source: "expandSettingChanged")
        } else {
            refreshItems()
        }
    }

    private func schedulePostLayoutUpdate() {
        DispatchQueue.main.async { [weak self] in
            self?.updateBackground()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self, !self.model.isCollapsed else { return }
            self.refreshItems()
        }
    }

    // MARK: - Click handling

    private var showingMenu = false

    private func showMenu(from button: NSStatusBarButton) {
        showingMenu = true
        defer { showingMenu = false }
        let menu = NSMenu()
        menu.autoenablesItems = false

        let open = NSMenuItem(title: "打开 \(AppInfo.name) 设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
        open.target = self
        menu.addItem(open)

        let toggle = NSMenuItem(title: model.isCollapsed ? "展开隐藏图标" : "收起隐藏图标",
                                action: #selector(toggleFromMenu), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        if !CGPreflightScreenCaptureAccess() {
            let capture = NSMenuItem(title: "启用收纳栏原图标…", action: #selector(requestNativeIconAccess), keyEquivalent: "")
            capture.target = self
            menu.addItem(capture)
        }

        menu.addItem(.separator())

        let reset = NSMenuItem(title: "重置分隔条位置", action: #selector(resetAction), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出 \(AppInfo.name)", action: #selector(quitAction), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        let bottom = button.isFlipped ? button.bounds.maxY + 2 : button.bounds.minY - 2
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bottom), in: button)
    }

    @objc private func requestNativeIconAccess() {
        guard !CGPreflightScreenCaptureAccess(), !CGRequestScreenCaptureAccess() else { return }
        if let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(settings)
        }
    }

    @objc private func openSettingsAction() { onOpenSettings?() }
    @objc private func toggleFromMenu() { setCollapsed(!model.isCollapsed, animated: true, source: "menu") }
    @objc private func resetAction() { resetSeparatorPosition() }
    @objc private func quitAction() { NSApp.terminate(nil) }

    // MARK: - Reset

    func resetSeparatorPosition() {
        guard !itemMoveInProgress else {
            model.showNotice("正在调整菜单栏图标，请稍候再重置")
            return
        }
        let d = UserDefaults.standard
        d.removeObject(forKey: "NSStatusItem Preferred Position \(toggleName)")
        d.removeObject(forKey: "NSStatusItem Preferred Position \(separatorName)")
        background.orderOut(nil)
        overflowPanel.orderOut(nil)
        stopMouseMonitor()
        stopClickMonitor()
        if let t = toggleItem { NSStatusBar.system.removeStatusItem(t) }
        if let sp = separatorItem { NSStatusBar.system.removeStatusItem(sp) }
        toggleItem = nil
        separatorItem = nil
        seedPositionIfNeeded()
        createItems()
        tried.removeAll()
        setCollapsed(model.collapseOnLaunch, animated: false, source: "applyInitial/reset")
    }

    // MARK: - Item scanning

    func rescan() {
        guard ready, !itemMoveInProgress else { return }
        itemMoveInProgress = true
        cancelPendingCollapse()
        separatorItem.length = 10
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if let screen = self.activeScreen, let window = self.separatorItem.button?.window,
               window.frame.width < 60 {
                let windows = StatusItemDetector.scan(excludingPid: getpid(), screen: screen)
                if !windows.isEmpty {
                    let found = Set(windows.map { $0.pid })
                    self.cache = self.cache.filter { found.contains($0.value.pid) }
                    self.itemMoveInProgress = false
                    self.refreshItems(manual: true)
                    self.itemMoveInProgress = true
                    self.tried.removeAll()
                }
            }
            self.separatorItem.length = (self.model.isCollapsed || self.usePanelMode) ? 10000 : 10
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.itemMoveInProgress = false
                self.refreshItems(manual: true)
            }
        }
    }

    func refreshItems(manual: Bool = false) {
        guard !itemMoveInProgress else { return }
        guard let screen = activeScreen else { return }
        let display = StatusItemDetector.bounds(screen)
        if display != lastDisplayBounds {
            lastDisplayBounds = display
            scheduleScreenRefresh()
        }
        let raws = StatusItemDetector.scan(excludingPid: getpid(), screen: screen)
        let trusted = AXIsProcessTrusted()
        if trusted != model.trusted {
            model.trusted = trusted
            tried.removeAll()
        }
        let usable = StatusItemDetector.usableBar(screen)
        guard let frame = separatorItem?.button?.window?.frame else { return }
        let sepX = frame.maxX

        var groups: [pid_t: [RawStatusWindow]] = [:]
        for raw in raws { groups[raw.pid, default: []].append(raw) }

        var infos: [MenuBarItemInfo] = []
        var seenKeys = Set<String>()

        for (pid, windows) in groups {
            let app = NSRunningApplication(processIdentifier: pid)
            let owner = windows.first?.ownerName ?? "未知"
            let key = cache.first { $0.value.pid == pid && $0.value.bundleIdentifier == app?.bundleIdentifier }?.key ?? "\(pid)-\(owner)"
            seenKeys.insert(key)
            let isCC = owner == "Control Center" || app?.bundleIdentifier == "com.apple.controlcenter"
            let name = isCC ? "控制中心" : owner
            let icon = app?.icon ?? NSWorkspace.shared.icon(for: .application)
            let visible = windows.filter {
                $0.frame.maxX > sepX + 1 && $0.isOnScreen && usable.contains($0.frame)
            }.count
            let hidden = windows.count - visible
            let minX = windows.map { $0.frame.minX }.min() ?? 0
            let lastVisibleMinX = windows.filter { display.intersects($0.frame) }
                .map { $0.frame.minX }
                .min()
            let lastKnownMinX = lastVisibleMinX ?? cache[key]?.lastMinX ?? minX
            let bundleID = isCC ? "com.apple.controlcenter" : app?.bundleIdentifier
            infos.append(MenuBarItemInfo(id: key,
                                         pid: pid,
                                         name: name,
                                         bundleIdentifier: bundleID,
                                         icon: icon,
                                         count: windows.count,
                                         hiddenCount: hidden,
                                         visibleCount: visible,
                                         minX: minX,
                                         isControlCenter: isCC))
            cache[key] = CachedGroup(pid: pid,
                                     ownerName: owner,
                                     name: name,
                                     bundleIdentifier: bundleID,
                                     icon: icon,
                                     count: windows.count,
                                     isControlCenter: isCC,
                                     lastMinX: lastKnownMinX)
        }

        // 收起（或换行模式展开）时，被分隔条挤出屏幕的图标不会出现在窗口列表里：用缓存补全
        let scanHidesItems = model.isCollapsed || usePanelMode
        for (key, cached) in cache where !seenKeys.contains(key) {
            if scanHidesItems {
                guard let app = NSRunningApplication(processIdentifier: cached.pid), !app.isTerminated, app.bundleIdentifier == cached.bundleIdentifier else {
                    cache.removeValue(forKey: key)
                    continue
                }
                infos.append(MenuBarItemInfo(id: key,
                                             pid: cached.pid,
                                             name: cached.name,
                                             bundleIdentifier: cached.bundleIdentifier,
                                             icon: cached.icon,
                                             count: cached.count,
                                             hiddenCount: cached.count,
                                             visibleCount: 0,
                                             minX: -1,
                                             isControlCenter: cached.isControlCenter))
            } else {
                // 展开状态下窗口仍不存在：说明对应 App 已退出或移除了菜单栏图标
                cache.removeValue(forKey: key)
            }
        }

        // A different display or Space may omit another app's original menu bar window.
        // Keep showing the requested setting while its original window is unavailable.
        let detectedPIDs = Set(infos.map(\.pid))
        for bundle in preferences.pinnedBundles {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                where !app.isTerminated && !detectedPIDs.contains(app.processIdentifier) {
                let pid = app.processIdentifier
                let name = app.localizedName ?? bundle
                let id = cache.first { $0.value.pid == pid && $0.value.bundleIdentifier == bundle }?.key
                    ?? "\(pid)-\(name)"
                infos.append(MenuBarItemInfo(id: id, pid: pid, name: name, bundleIdentifier: bundle,
                                             icon: app.icon ?? NSWorkspace.shared.icon(for: .application),
                                             count: 1, hiddenCount: 1, visibleCount: 0, minX: -1, isControlCenter: false))
            }
        }

        for i in infos.indices {
            infos[i].requestedVisibility = infos[i].bundleIdentifier.flatMap { preferences[$0] }
        }
        infos.sort { $0.minX < $1.minX }

        let signature = infos.map { "\($0.id)|\(String(describing: $0.requestedVisibility))|\($0.hiddenCount)|\($0.visibleCount)|\(Int($0.minX))" }
            .joined(separator: ",")
        if signature != lastSignature || manual {
            lastSignature = signature
            model.items = infos
        }

        if !model.isCollapsed {
            if usePanelMode {
                // 换行展示：隐藏图标不回到菜单栏，全部列在菜单栏下方的第二栏里（按菜单栏从左到右的顺序排列）
                background.orderOut(nil)
                let hiddenGroups = infos.filter { $0.hiddenCount > 0 }
                    .sorted { (cache[$0.id]?.lastMinX ?? $0.minX) < (cache[$1.id]?.lastMinX ?? $1.minX) }
                    .map { item in
                    MenuBarItemInfo(id: "pn-\(item.id)",
                                    pid: item.pid,
                                    name: item.name,
                                    bundleIdentifier: item.bundleIdentifier,
                                    icon: item.icon,
                                    count: item.hiddenCount,
                                    hiddenCount: item.hiddenCount,
                                    visibleCount: 0,
                                    minX: item.minX,
                                    isControlCenter: item.isControlCenter,
                                    nativeIconWindow: nativeIconWindow(for: item.pid, in: groups[item.pid] ?? []))
                }
                setPanelItems(hiddenGroups)
            } else {
                updateBackground(raws: raws)
                updateOverflow(raws: raws)
            }
        } else {
            // 收起时：不显示任何浮层，菜单栏保持干净
            background.orderOut(nil)
            setPanelItems([])
        }
        debugLog(raws: raws, sepX: sepX)
        if !manual && screenRefresh == nil && (frame.width > 1000 || (!model.isCollapsed && !usePanelMode)) {
            restoreNextPreference()
        }
    }

    // MARK: - Background bar

    private func updateBackground(raws: [RawStatusWindow]? = nil) {
        guard !model.isCollapsed, !usePanelMode else {
            background.orderOut(nil)
            return
        }
        guard let toggleFrame = toggleItem?.button?.window?.frame else {
            background.orderOut(nil)
            return
        }
        guard let screen = toggleItem.button?.window?.screen ?? NSScreen.main else {
            background.orderOut(nil)
            return
        }
        let rawList = raws ?? StatusItemDetector.scan(excludingPid: getpid(), screen: activeScreen)
        let onScreen = rawList.filter {
            $0.frame.minX >= screen.frame.minX + 40 && $0.frame.maxX <= screen.frame.maxX
        }
        guard let leftmost = onScreen.map({ $0.frame.minX }).min() else {
            background.orderOut(nil)
            return
        }
        let barHeight = StatusItemDetector.menuBarHeight(for: screen)
        let left = max(screen.frame.minX + 8, leftmost - 12)
        let right = toggleFrame.minX - 3
        guard right - left > 24 else {
            background.orderOut(nil)
            return
        }
        let rect = NSRect(x: left, y: screen.frame.maxY - barHeight, width: right - left, height: barHeight)
        background.setFrame(rect, display: true)
        if !background.isVisible {
            background.orderFront(nil)
        }
    }

    // MARK: - Overflow panel (second bar)

    private func updateOverflow(raws: [RawStatusWindow]) {
        guard let screen = activeScreen else { return }
        let usable = StatusItemDetector.usableBar(screen)
        let offscreen = raws.filter { !usable.contains($0.frame) }
        var groups: [pid_t: [RawStatusWindow]] = [:]
        for raw in offscreen { groups[raw.pid, default: []].append(raw) }

        var infos: [MenuBarItemInfo] = []
        var order: [Int] = []
        for (pid, windows) in groups {
            let app = NSRunningApplication(processIdentifier: pid)
            let owner = windows.first?.ownerName ?? "未知"
            let isCC = owner == "Control Center" || app?.bundleIdentifier == "com.apple.controlcenter"
            let icon = app?.icon ?? NSWorkspace.shared.icon(for: .application)
            let minX = windows.map { $0.frame.minX }.min() ?? 0
            let firstWindowID = windows.map { $0.windowID }.min() ?? 0
            order.append(firstWindowID)
            infos.append(MenuBarItemInfo(id: "ov-\(pid)-\(owner)",
                                         pid: pid,
                                         name: isCC ? "控制中心" : owner,
                                         bundleIdentifier: isCC ? "com.apple.controlcenter" : app?.bundleIdentifier,
                                         icon: icon,
                                         count: windows.count,
                                         hiddenCount: windows.count,
                                         visibleCount: 0,
                                         minX: minX,
                                         isControlCenter: isCC,
                                         nativeIconWindow: nativeIconWindow(for: pid, in: windows)))
        }
        let paired = Array(zip(order, infos)).sorted { $0.0 < $1.0 }.map { $0.1 }
        setPanelItems(paired)
    }

    private func nativeIconWindow(for pid: pid_t, in windows: [RawStatusWindow]) -> StatusIconWindow? {
        guard windows.count == 1, let window = windows.first, window.windowID > 0 else { return nil }
        return StatusIconWindow(id: CGWindowID(window.windowID), pid: pid)
    }

    private func setPanelItems(_ candidates: [MenuBarItemInfo]) {
        let items = candidates.filter(\.showsInOverflow)
        let signature = items.map { "\($0.id)|\($0.name)|\($0.count)|\($0.nativeIconWindow?.id ?? 0)" }.joined(separator: ",")
        if signature != overflowSignature || model.overflowItems.count != items.count {
            overflowSignature = signature
            model.overflowItems = items
        }
        // A collapsed panel clears its view items but keeps thumbnails for the next opening.
        if !model.isCollapsed {
            MainActor.assumeIsolated {
                overflowPanel.iconPreviews.setTargets(items.compactMap(\.nativeIconWindow))
            }
        }
        layoutOverflowPanel()
    }

    private func layoutOverflowPanel() {
        let items = model.overflowItems
        guard !model.isCollapsed, !items.isEmpty,
              let toggleFrame = toggleItem?.button?.window?.frame,
              let screen = toggleItem.button?.window?.screen ?? NSScreen.main else {
            overflowPanel.orderOut(nil)
            return
        }
        let maxWidth = screen.frame.width - 24
        let barHeight = StatusItemDetector.menuBarHeight(for: screen)
        let size = OverflowLayout.panelSize(count: items.count, maxWidth: maxWidth)
        let width = size.width
        let height = size.height
        var left = min(screen.frame.maxX - 12, toggleFrame.maxX + 16) - width
        if left < screen.frame.minX + 12 { left = screen.frame.minX + 12 }
        let y = screen.frame.maxY - barHeight - 6 - height
        let frame = NSRect(x: left, y: y, width: width, height: height)
        if overflowPanel.frame != frame {
            overflowPanel.setFrame(frame, display: true)
        }
        if !overflowPanel.isVisible {
            overflowPanel.orderFront(nil)
        }
    }

    // MARK: - Per-app visibility

    private var badgeReadInProgress = false

    private func refreshBadges() {
        guard !badgeReadInProgress else { return }
        guard AXIsProcessTrusted() else { applyBadges([:]); return }
        let items = model.overflowItems
        var seen = Set<pid_t>()
        let targets = items.compactMap { item -> DockBadgeReader.Target? in
            guard !item.isControlCenter, let id = item.bundleIdentifier, seen.insert(item.pid).inserted,
                  let app = NSRunningApplication(processIdentifier: item.pid), !app.isTerminated,
                  app.bundleIdentifier == id else { return nil }
            let path = app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path
            return DockBadgeReader.Target(pid: item.pid, bundleIdentifier: id, appPath: path)
        }
        guard !targets.isEmpty else { applyBadges([:]); return }
        let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        badgeReadInProgress = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let badges = DockBadgeReader.read(dockPID: dockPID, targets: targets)
            DispatchQueue.main.async {
                guard let self else { return }
                self.badgeReadInProgress = false
                self.applyBadges(AXIsProcessTrusted() ? badges : [:])
            }
        }
    }

    private func applyBadges(_ badges: [String: UnreadBadge]) {
        guard model.unreadBadges != badges else { return }
        model.unreadBadges = badges
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        guard event?.modifierFlags.contains(.command) != true else { return }
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu(from: sender)
        } else {
            setCollapsed(!model.isCollapsed, animated: true, source: "toggleClicked")
        }
    }

    private let preferences = VisibilityStore()
    private var tried = Set<String>()
    private var ready = false

    private func restoreNextPreference() {
        guard ready, model.trusted, !itemMoveInProgress, !showingMenu, StatusItemActions.inputFree,
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved) > 1,
              model.isCollapsed || !overflowPanel.isVisible,
              let screen = activeScreen, let toggle = toggleItem.button?.window?.frame,
              screen.frame.contains(toggle) else { return }
        // Reveal applications nearest to the boundary first, where the native items
        // are most likely to be reachable in the temporarily expanded menu bar.
        let candidates = model.items.sorted { $0.minX > $1.minX }
        for item in candidates where item.canMove && !tried.contains(item.id) {
            guard let visible = item.requestedVisibility, visible != (item.status == .visible) else { continue }
            move(item, visible: visible, automatic: true)
            return
        }
    }

    func setVisibility(of item: MenuBarItemInfo, visible: Bool) {
        guard item.canMove, let bundle = item.bundleIdentifier, !itemMoveInProgress else { return }
        preferences[bundle] = visible
        tried.remove(item.id)
        refreshItems(manual: true)
        guard visible != (item.status == .visible) else { return }
        guard AXIsProcessTrusted() else { model.openAccessibility(); return }
        move(item, visible: visible, automatic: false)
    }

    func clearVisibility(of item: MenuBarItemInfo) {
        guard let bundle = item.bundleIdentifier, !itemMoveInProgress else { return }
        preferences[bundle] = nil
        tried.remove(item.id)
        refreshItems(manual: true)
        model.showNotice("已清除「\(item.name)」的偏好，保留当前位置")
    }

    private func move(_ item: MenuBarItemInfo, visible: Bool, automatic: Bool) {
        guard item.canMove, let bundle = item.bundleIdentifier, !itemMoveInProgress,
              let screen = toggleItem.button?.window?.screen else {
            if !automatic { model.showNotice("菜单栏正在重新布局，偏好已保存") }
            return
        }
        tried.insert(item.id)
        itemMoveInProgress = true
        model.movingID = item.id
        cancelPendingCollapse()
        overflowPanel.orderOut(nil)
        background.orderOut(nil)
        separatorItem.length = 10

        func finish(_ error: String?) {
            DebugLog.write("move result \(item.name) \(error ?? "success")")
            self.separatorItem.length = (self.model.isCollapsed || self.usePanelMode) ? 10000 : 10
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.itemMoveInProgress = false
                self.model.movingID = nil
                self.refreshItems(manual: true)
                if !self.model.isCollapsed { self.startMouseMonitorIfNeeded(); self.startClickMonitor() }
                if !automatic {
                    let reached = self.model.items.contains {
                        $0.pid == item.pid && ($0.status == .visible) == visible
                    }
                    let message = error ?? (reached ? (visible ? "已原生常显" : "已收纳") : "菜单栏暂未显示请求的位置")
                    self.model.showNotice("「\(item.name)」\(message)")
                }
            }
        }

        func snapshot() -> (target: RawStatusWindow, divider: CGRect, toggle: CGRect)? {
            guard let toggleWindow = self.toggleItem.button?.window, toggleWindow.screen == screen,
                  let dividerWindow = self.separatorItem.button?.window,
                  let divider = StatusItemDetector.windowFrame(windowID: dividerWindow.windowNumber),
                  let toggle = StatusItemDetector.windowFrame(windowID: toggleWindow.windowNumber),
                  divider.width < 60,
                  NSRunningApplication(processIdentifier: item.pid)?.bundleIdentifier == bundle else { return nil }
            let windows = StatusItemDetector.scan(excludingPid: getpid(), screen: screen).filter { $0.pid == item.pid }
            guard windows.count == 1, let target = windows.first else { return nil }
            return (target, divider, toggle)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard let (target, divider, toggle) = snapshot() else {
                finish("原图标暂时无法定位，偏好已保存")
                return
            }
            let usable = StatusItemDetector.usableBar(screen)
            if visible && target.isOnScreen && usable.contains(target.frame) && target.frame.minX >= toggle.maxX - 1 {
                finish(nil)
                return
            }
            if !visible && target.frame.maxX <= divider.minX + 1 {
                finish(nil)
                return
            }
            DebugLog.write("native layout \(item.name): source=\(target.frame) shown=\(target.isOnScreen) divider=\(divider) toggle=\(toggle)")
            guard target.isOnScreen, let point = StatusItemActions.destination(source: target.frame,
                    separator: divider, toggle: toggle, visible: visible, usable: usable) else {
                finish("原图标暂时无法拖动，偏好已保存")
                return
            }
            if automatic && CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved) <= 0.45 {
                self.tried.remove(item.id)
                finish("鼠标正在使用，稍后重试")
                return
            }
            if let error = StatusItemActions.move(target, to: point) {
                finish(error)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                guard let (moved, divider, toggle) = snapshot(), moved.windowID == target.windowID,
                      visible ? (moved.frame.minX >= toggle.maxX - 1 && moved.isOnScreen && usable.contains(moved.frame))
                              : moved.frame.maxX <= divider.minX + 1 else {
                    finish("macOS 未接受移动，偏好已保存")
                    return
                }
                finish(nil)
            }
        }
    }

    // MARK: - Auto collapse

    func autoCollapseSettingChanged() {
        if model.isCollapsed || !model.autoCollapseOnMouseLeave {
            stopMouseMonitor()
        } else {
            startMouseMonitorIfNeeded()
        }
    }

    private func startMouseMonitorIfNeeded() {
        guard model.autoCollapseOnMouseLeave, mouseMonitor == nil else { return }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.handleMouseMoved()
            return event
        }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.handleMouseMoved()
        }
    }

    private func stopMouseMonitor() {
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor); self.localMouseMonitor = nil }
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
        cancelPendingCollapse()
    }

    private func interactiveZone() -> NSRect {
        Self.interactiveZone(frames: [
            background.isVisible ? background.frame : nil,
            overflowPanel.isVisible ? overflowPanel.frame : nil,
            toggleItem?.button?.window?.frame
        ])
    }

    static func interactiveZone(frames: [NSRect?]) -> NSRect {
        frames.compactMap { $0 }.reduce(NSRect.null) { $0.union($1) }
    }

    private func handleMouseMoved() {
        guard !itemMoveInProgress, !model.isCollapsed, model.autoCollapseOnMouseLeave else { return }
        let location = NSEvent.mouseLocation
        let zone = interactiveZone().insetBy(dx: -8, dy: -8)
        if zone.contains(location) {
            cancelPendingCollapse()
        } else {
            scheduleCollapse(after: 0.45)
        }
    }

    private func startClickMonitor() {
        guard clickMonitor == nil else { return }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.handleOutsideClick()
            return event
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.handleOutsideClick()
        }
    }

    private func stopClickMonitor() {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor); self.localClickMonitor = nil }
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
    }

    private func handleOutsideClick() {
        guard !itemMoveInProgress, !model.isCollapsed else { return }
        let location = NSEvent.mouseLocation
        let zone = interactiveZone()
        if !zone.contains(location) {
            setCollapsed(true, animated: true, source: "outsideClick loc=\(location)")
        }
    }

    private func scheduleCollapse(after delay: TimeInterval) {
        guard pendingCollapse == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.model.isCollapsed else { return }
            self.pendingCollapse = nil
            guard self.model.autoCollapseOnMouseLeave,
                  !self.interactiveZone().insetBy(dx: -8, dy: -8).contains(NSEvent.mouseLocation) else { return }
            self.setCollapsed(true, animated: true, source: "mouseLeave")
        }
        pendingCollapse = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelPendingCollapse() {
        pendingCollapse?.cancel()
        pendingCollapse = nil
    }

    // MARK: - Debug

    private func appendCallLog(_ text: String) {
        guard DebugLog.enabled else { return }
        let line = "\(Date().timeIntervalSince1970) \(text)\n"
        let url = URL(fileURLWithPath: "/tmp/barhider-calls.log")
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else { try? data.write(to: url) }
    }

    private func debugLog(raws: [RawStatusWindow], sepX: CGFloat) {
        guard DebugLog.enabled else { return }
        let tf = toggleItem?.button?.window?.frame ?? .zero
        let sf = separatorItem?.button?.window?.frame ?? .zero
        let rawText = raws.map { "\($0.ownerName)[\(Int($0.frame.minX)),\(Int($0.frame.maxX))]" }
            .joined(separator: " ")
        let overflowText = model.overflowItems.map { "\($0.name)×\($0.count)" }.joined(separator: ",")
        let itemsText = model.items.map { "\($0.name):\($0.hiddenCount)/\($0.visibleCount)" }.joined(separator: ",")
        let line = "collapsed=\(model.isCollapsed) toggle=\(tf) sep=\(sf) sepX=\(Int(sepX)) bg=\(background.frame) panel=\(overflowPanel.isVisible ? "\(overflowPanel.frame)" : "hidden") overflow=[\(overflowText)] items=[\(itemsText)] raws=\(rawText)\n"
        guard line != lastLogLine else { return }
        lastLogLine = line
        let url = URL(fileURLWithPath: "/tmp/barhider-debug.log")
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}
