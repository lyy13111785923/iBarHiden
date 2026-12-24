import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {
    init(model: AppModel) {
        let root = RootView().environmentObject(model)
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = AppInfo.name
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(srgbRed: 0.106, green: 0.106, blue: 0.118, alpha: 1)
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(NSSize(width: 1000, height: 660))
        window.minSize = NSSize(width: 900, height: 580)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("BarHiderSettingsWindow")
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
