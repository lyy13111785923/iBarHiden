import AppKit
import SwiftUI

final class ScreenRecordingSetupWindow: NSWindowController {
    init(onRequest: @escaping () -> Void) {
        let content = ScreenRecordingSetupView(onRequest: onRequest)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.styleMask = [.titled]
        window.title = AppInfo.name
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct ScreenRecordingSetupView: View {
    let onRequest: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("需要屏幕录制权限", systemImage: "menubar.rectangle")
                .font(.title2.bold())
            Text("授权后，\(AppInfo.name) 才能读取收纳栏中应用的原生菜单栏图标。收纳栏可见时才截取对应的图标窗口。")
            Text("请在「系统设置 → 隐私与安全性」中允许 \(AppInfo.name) 录制屏幕。若 macOS 提示退出并重新打开，请按提示操作。")
                .foregroundStyle(.secondary)
            HStack {
                Button("退出") { NSApp.terminate(nil) }
                Spacer()
                Button("前往授权", action: onRequest)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 445)
    }
}
