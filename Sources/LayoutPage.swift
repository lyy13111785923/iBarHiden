import SwiftUI

struct LayoutPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            columnHeader
            if model.items.isEmpty {
                emptyState
            } else {
                list
            }
            footer
        }
        .padding(.top, 32)
        .padding(.leading, 26)
        .padding(.trailing, 22)
        .padding(.bottom, 16)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("菜单栏布局")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                Text("开启常显保留在菜单栏，关闭后放入收纳栏")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            statChip(title: "已收纳", value: "\(model.hiddenTotal)", color: Color(hex: 0x4FC3FF))
            statChip(title: "常显", value: "\(model.visibleTotal)", color: Color.white.opacity(0.7))
            Button {
                model.refreshItems()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.82))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("短暂展开菜单栏，重新扫描并重试已保存的偏好")
        }
        .padding(.bottom, 14)
    }

    private func statChip(title: String, value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Theme.textSecondary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(color)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    // MARK: - Columns

    private var columnHeader: some View {
        HStack(spacing: 10) {
            Text("常显").frame(width: 92, alignment: .leading)
            Text("图标").frame(width: 46, alignment: .center)
            Text("应用").frame(maxWidth: .infinity, alignment: .leading)
            Text("当前状态").frame(width: 96, alignment: .trailing)
            Text("操作").frame(width: 62, alignment: .center)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundColor(Theme.textSecondary)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .help("开关控制单个应用，系统和多图标项目只读")
    }

    // MARK: - List

    private var list: some View {
        ScrollView(showsIndicators: true) {
            VStack(spacing: 5) {
                ForEach(model.items) { item in
                    ItemRow(item: item, selected: model.selectedItemID == item.id)
                }
            }
            .padding(.trailing, 4)
            .padding(.bottom, 4)
        }
        .frame(maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "menubar.rectangle")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(.white.opacity(0.3))
            Text("暂时没有读取到菜单栏图标")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
            Text("请确认菜单栏上有其他图标，然后点击右上角的刷新按钮")
                .font(.system(size: 12))
                .foregroundColor(Theme.textSecondary)
            Button("重新扫描") { model.refreshItems() }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                if !model.trusted {
                    Button("授权辅助功能…") { model.openAccessibility() }
                        .buttonStyle(PillButtonStyle())
                    hint("允许 \(AppInfo.name) 调整单个图标并调用原生菜单，授权后会自动检测。")
                } else {
                    hint("点击菜单栏开关展开收纳栏。系统项目、多图标或身份不明的应用仅供查看。")
                    hint("调整时菜单栏会短暂展开，请稍候。右键开关可清除已保存的偏好。")
                }
            }
            Spacer(minLength: 8)
            Button {
                model.toggleCollapsed()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: model.isCollapsed ? "eye" : "eye.slash")
                        .font(.system(size: 13, weight: .semibold))
                    Text(model.isCollapsed ? "展开隐藏图标" : "收起隐藏图标")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(width: 218, height: 36)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 14)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundColor(Theme.textSecondary)
            .lineLimit(1)
    }
}

struct ItemRow: View {
    let item: MenuBarItemInfo
    let selected: Bool
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            statusControl
                .frame(width: 92, alignment: .leading)

            Image(nsImage: item.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .frame(width: 46, alignment: .center)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if item.count > 1 {
                        Text("×\(item.count)")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.white.opacity(selected ? 0.24 : 0.12)))
                    }
                }
                Text(item.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(selected ? 0.8 : 0.45))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(item.currentStatusLabel)
                .help(item.currentStatusLabel == "待常显" ? "已保存常显偏好。原图标可用时会尝试恢复，也可以腾出菜单栏空间后刷新。" : item.currentStatusLabel)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(selected ? 0.85 : 0.42))
                .frame(width: 96, alignment: .trailing)

            Button {
                model.openApp(item)
            } label: {
                Text(item.isControlCenter ? "系统设置" : "打开")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 62, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(selected ? 0.24 : 0.10)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Theme.rowSelected : Theme.row))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            model.selectedItemID = item.id
        }
    }

    // MARK: - Status control

    @ViewBuilder private var statusControl: some View {
        if model.movingID == item.id {
            ProgressView().controlSize(.small)
        } else if item.canMove {
            Toggle("常显", isOn: Binding(
                get: { item.requestedVisibility ?? (item.status == .visible) },
                set: { model.setItemVisibility(item, visible: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(model.movingID != nil || !model.trusted)
            .help(model.trusted ? "调整此应用的菜单栏位置" : "请先授权辅助功能")
            .contextMenu {
                Button("清除此应用的收纳偏好") {
                    model.clearItemVisibility(item)
                }
            }
        } else {
            Text("只读").font(.caption).foregroundColor(Theme.textSecondary)
        }
    }
}
