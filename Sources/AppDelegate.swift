import AppKit

enum AppInfo {
    static let name = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "晚星barHiden"
    static let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let model = AppModel()
    private var statusController: StatusBarController!
    private var settingsController: SettingsWindowController!
    private var screenRecordingSetup: ScreenRecordingSetupWindow?
    private var permissionTimer: Timer?
    private var didRequestScreenRecording = false
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupKeyMonitor()
        if CGPreflightScreenCaptureAccess() {
            startApplication()
        } else {
            showScreenRecordingSetup()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: AppInfo.name)
        appMenu.addItem(withTitle: "关于 \(AppInfo.name)", action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 \(AppInfo.name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    private func setupKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyDown(event)
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command else { return event }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "w":
            guard let window = settingsController?.window, window.isKeyWindow,
                  event.window == nil || event.window === window,
                  window.attachedSheet == nil else { return event }
            if !event.isARepeat { window.performClose(nil) }
            return nil
        case "q":
            if !event.isARepeat { NSApp.terminate(nil) }
            return nil
        default:
            return event
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        settingsController != nil
    }

    @objc private func showAbout() {
        guard settingsController != nil else { return }
        model.page = .about
        showSettings()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        continueAfterScreenRecordingGrant()
    }

    private func showScreenRecordingSetup() {
        let setup = ScreenRecordingSetupWindow { [weak self] in
            self?.requestScreenRecording()
        }
        screenRecordingSetup = setup
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.continueAfterScreenRecordingGrant()
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
        setup.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        setup.window?.makeKeyAndOrderFront(nil)
    }

    private func requestScreenRecording() {
        if !didRequestScreenRecording {
            didRequestScreenRecording = true
            _ = CGRequestScreenCaptureAccess()
        }
        if CGPreflightScreenCaptureAccess() {
            continueAfterScreenRecordingGrant()
        } else if let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(settings)
        }
    }

    private func continueAfterScreenRecordingGrant() {
        guard screenRecordingSetup != nil, CGPreflightScreenCaptureAccess() else { return }
        permissionTimer?.invalidate()
        permissionTimer = nil
        let setup = screenRecordingSetup
        screenRecordingSetup = nil
        setup?.close()
        startApplication()
    }

    private func startApplication() {
        let defaults = UserDefaults.standard
        let firstLaunch = !defaults.bool(forKey: "BarHider.didLaunchBefore")
        defaults.set(true, forKey: "BarHider.didLaunchBefore")

        statusController = StatusBarController(model: model)
        model.controller = statusController

        settingsController = SettingsWindowController(model: model)
        statusController.onOpenSettings = { [weak self] in
            self?.showSettings()
        }

        HotKeyCenter.shared.onTrigger = { [weak self] in
            guard let self = self else { return }
            self.statusController.setCollapsed(!self.model.isCollapsed, animated: true, source: "hotkey")
        }
        HotKeyCenter.shared.refresh(model: model)

        statusController.applyInitialState()

        if defaults.bool(forKey: "BarHider.debugSimulateToggle") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                self?.statusController.setCollapsed(true, animated: false, source: "debugSimCollapse")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                self?.statusController.setCollapsed(false, animated: false, source: "debugSimExpand")
            }
        }

        if defaults.bool(forKey: "BarHider.debugTestLogin") {
            let enableErr = LaunchAtLogin.set(true)
            let afterEnable = LaunchAtLogin.isEnabled
            let disableErr = LaunchAtLogin.set(false)
            let afterDisable = LaunchAtLogin.isEnabled
            DebugLog.write("loginTest enableErr=\(String(describing: enableErr)) enabled=\(afterEnable) disableErr=\(String(describing: disableErr)) after=\(afterDisable)")
        }

        if firstLaunch || defaults.bool(forKey: "BarHider.forceShowSettings") || ProcessInfo.processInfo.environment["BARHIDER_SHOW_SETTINGS"] == "1" {
            showSettings()
        }
    }

    @objc func showSettings() {
        guard let settingsController else { return }
        NSApp.activate(ignoringOtherApps: true)
        settingsController.showWindow(nil)
        settingsController.window?.makeKeyAndOrderFront(nil)
        settingsController.window?.orderFrontRegardless()
        if DebugLog.enabled {
            let w = settingsController.window
            let msg = "showSettings: visible=\(w?.isVisible ?? false) frame=\(String(describing: w?.frame)) isKey=\(w?.isKeyWindow ?? false) appActive=\(NSApp.isActive)\n"
            if let d = msg.data(using: .utf8) {
                let url = URL(fileURLWithPath: "/tmp/barhider-calls.log")
                if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(d); try? h.close() } else { try? d.write(to: url) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
