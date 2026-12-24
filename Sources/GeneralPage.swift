import SwiftUI

struct SettingsCard<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .padding(.bottom, 8)
                .padding(.leading, 2)
            VStack(spacing: 0) {
                content
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.05), lineWidth: 1))
        }
    }
}

struct ToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .controlSize(.small)
        }
        .padding(.vertical, 10)
    }
}

struct GeneralPage: View {
    @EnvironmentObject var model: AppModel
    @State private var recording = false

    var body: some View {
        ScrollView(showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("通用设置")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Theme.textPrimary)
                    Text("调整菜单栏图标、收纳行为、全局快捷键与开机启动")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(.bottom, 2)

                SettingsCard(title: "菜单栏图标") {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("展开 / 收起图标")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.textPrimary)
                            Text("选择菜单栏开关使用的符号")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: model.menuBarSymbol.rawValue)
                            .foregroundColor(Theme.textPrimary)
                            .accessibilityHidden(true)
                        Picker("展开 / 收起图标", selection: $model.menuBarSymbol) {
                            ForEach(MenuBarSymbol.allCases, id: \.self) { symbol in
                                Label(symbol.title, systemImage: symbol.rawValue).tag(symbol)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 150)
                    }
                    .padding(.vertical, 10)
                }

                SettingsCard(title: "收纳行为") {
                    ToggleRow(title: "启动时默认收起",
                              subtitle: "打开 \(AppInfo.name) 后自动隐藏分隔条左侧的图标",
                              isOn: $model.collapseOnLaunch)
                    cardDivider
                    ToggleRow(title: "展开时换行到下方第二栏",
                              subtitle: "把所有被收纳的图标列在菜单栏下方，避免刘海屏遮挡；关闭则在菜单栏内原地展开",
                              isOn: $model.expandInPanel)
                    cardDivider
                    ToggleRow(title: "鼠标移出后自动收起",
                              subtitle: "展开后鼠标离开隐藏区域约 0.5 秒，自动恢复隐藏",
                              isOn: $model.autoCollapseOnMouseLeave)
                    cardDivider
                    ToggleRow(title: "切换应用时自动收起",
                              subtitle: "点击隐藏图标或切换到其他 App 后，自动恢复隐藏",
                              isOn: $model.autoCollapseOnAppSwitch)
                }

                SettingsCard(title: "全局快捷键") {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("展开 / 收起快捷键")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.textPrimary)
                            Text(model.hotKeyError ?? "在任意应用中按下即可切换，点击右侧按钮重新录制")
                                .font(.system(size: 11))
                                .foregroundColor(model.hotKeyError == nil ? Theme.textSecondary : Theme.red)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 8)
                        Button {
                            recording.toggle()
                        } label: {
                            Text(recording ? "请按下快捷键…" : KeyCodec.display(keyCode: model.hotKeyCode,
                                                                              modifiers: model.hotKeyModifiers))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(minWidth: 118)
                                .frame(height: 30)
                                .padding(.horizontal, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(recording ? Theme.accent.opacity(0.35) : Color.white.opacity(0.10))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(recording ? Theme.accent : Color.white.opacity(0.16), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .background(
                            KeyRecorderView(isRecording: $recording) { code, mods in
                                model.hotKeyCode = code
                                model.hotKeyModifiers = mods
                            }
                            .frame(width: 1, height: 1)
                            .opacity(0)
                        )
                        Toggle("", isOn: $model.hotKeyEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Theme.accent)
                            .controlSize(.small)
                    }
                    .padding(.vertical, 10)
                }

                SettingsCard(title: "启动") {
                    ToggleRow(title: "登录时自动启动",
                              subtitle: "开机登录后自动在菜单栏运行 \(AppInfo.name)",
                              isOn: Binding(get: { model.launchAtLogin },
                                            set: { model.updateLaunchAtLogin($0) }))
                    if let error = model.launchError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.orange)
                            .padding(.bottom, 10)
                    }
                }

                SettingsCard(title: "分隔条") {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("重置分隔条到默认位置")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.textPrimary)
                            Text("把菜单栏开关和分隔条移回系统图标左侧")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Button("重置位置") {
                            model.resetSeparatorPosition()
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.top, 32)
            .padding(.horizontal, 26)
            .padding(.bottom, 24)
        }
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Theme.divider)
            .frame(height: 1)
    }
}
