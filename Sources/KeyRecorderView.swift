import SwiftUI
import AppKit

/// 用于录制全局快捷键的隐藏 NSView，录制时成为第一响应者捕获 keyDown
struct KeyRecorderView: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onCapture: (UInt32, UInt32) -> Void

    func makeNSView(context: Context) -> RecorderNSView {
        let view = RecorderNSView()
        view.onCapture = onCapture
        view.onEnd = { isRecording = false }
        return view
    }

    func updateNSView(_ nsView: RecorderNSView, context: Context) {
        nsView.onCapture = onCapture
        nsView.onEnd = { isRecording = false }
        if isRecording {
            DispatchQueue.main.async {
                if nsView.window?.firstResponder !== nsView {
                    nsView.window?.makeFirstResponder(nsView)
                }
            }
        }
    }
}

final class RecorderNSView: NSView {
    var onCapture: ((UInt32, UInt32) -> Void)?
    var onEnd: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc 取消
            onEnd?()
            return
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags.isEmpty {
            NSSound.beep()
            return
        }
        let carbon = KeyCodec.carbonModifiers(from: flags)
        onCapture?(UInt32(event.keyCode), carbon)
        onEnd?()
    }

    override func flagsChanged(with event: NSEvent) {
        // 仅按下修饰键时不做处理，等待完整组合
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.window?.firstResponder !== self else { return }
                // 不主动抢占焦点，等待 isRecording 触发
            }
        }
    }
}
