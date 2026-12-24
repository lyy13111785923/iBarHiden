import SwiftUI

/// 每行最多可容纳的图标数（与 StatusBarController.layoutOverflowPanel 保持一致）
enum OverflowLayout {
    static let iconSize: CGFloat = 38
    static let hSpacing: CGFloat = 2
    static let vSpacing: CGFloat = 4
    static let hPadding: CGFloat = 10
    static let vPadding: CGFloat = 8

    static func perRow(forWidth maxWidth: CGFloat) -> Int {
        max(1, Int((maxWidth - hPadding * 2 + hSpacing) / (iconSize + hSpacing)))
    }

    /// 把图标切成多行，超出一行时自动换行
    static func rows<T>(_ items: [T], maxWidth: CGFloat) -> [[T]] {
        let limit = perRow(forWidth: maxWidth)
        var result: [[T]] = []
        var index = 0
        while index < items.count {
            let end = min(index + limit, items.count)
            result.append(Array(items[index..<end]))
            index = end
        }
        return result
    }

    /// 面板尺寸（一行时就是 54 高）
    static func panelSize(count: Int, maxWidth: CGFloat) -> (width: CGFloat, height: CGFloat) {
        guard count > 0 else { return (0, 0) }
        let limit = perRow(forWidth: maxWidth)
        let cols = min(count, limit)
        let rowCount = (count + limit - 1) / limit
        let width = min(maxWidth, hPadding * 2 + CGFloat(cols) * iconSize + CGFloat(cols - 1) * hSpacing)
        let height = vPadding * 2 + CGFloat(rowCount) * iconSize + CGFloat(rowCount - 1) * vSpacing
        return (width, height)
    }
}

/// 菜单栏下方第二栏的内容视图（仅图标，悬停显示名称；超过一行宽度自动换行）
struct OverflowBarView: View {
    let onIconHover: (MenuBarItemInfo, Bool) -> Void
    @EnvironmentObject var model: AppModel
    @ObservedObject var iconPreviews: NativeStatusIconPreviews

    var body: some View {
        GeometryReader { geo in
            let rows = OverflowLayout.rows(model.overflowItems, maxWidth: geo.size.width)
            VStack(alignment: .leading, spacing: OverflowLayout.vSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: OverflowLayout.hSpacing) {
                        ForEach(row) { item in
                            OverflowIconButton(item: item, nativeIcon: item.nativeIconWindow.flatMap { iconPreviews.images[$0] }) {
                                model.openOverflowItem(item)
                            } onHover: { hovered in
                                onIconHover(item, hovered)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, OverflowLayout.hPadding)
            .padding(.vertical, OverflowLayout.vPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(hex: 0x131315, alpha: 0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
        .preferredColorScheme(.dark)
    }
}

struct OverflowIconButton: View {
    let item: MenuBarItemInfo
    let nativeIcon: NativeStatusIcon?
    @EnvironmentObject var model: AppModel
    let action: () -> Void
    let onHover: (Bool) -> Void
    @State private var hovered = false

    private var unread: UnreadBadge? {
        item.bundleIdentifier.flatMap { model.unreadBadges[$0] }
    }

    @ViewBuilder private var icon: some View {
        if let nativeIcon {
            Image(decorative: nativeIcon.image, scale: 2)
                .resizable()
                .scaledToFit()
                .frame(width: 26, height: 20)
                .padding(2)
                .background(nativeIcon.needsLightBackground ? Color.white : Color.clear,
                            in: RoundedRectangle(cornerRadius: 5))
        } else {
            Image(nsImage: MenuBarIcon.image(for: item))
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundColor(.white.opacity(0.91))
                .frame(width: 26, height: 20)
        }
    }

    var body: some View {
        Button(action: action) {
            icon
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(hovered ? 0.16 : 0.0))
                )
                .overlay(alignment: .topTrailing) {
                    if let unread, nativeIcon == nil {
                        Text(unread.text)
                            .font(.system(size: 9, weight: .semibold).monospacedDigit())
                            .foregroundColor(.white)
                            .padding(.horizontal, unread.text.isEmpty ? 0 : 3)
                            .frame(minWidth: unread.text.isEmpty ? 7 : 13, minHeight: unread.text.isEmpty ? 7 : 13)
                            .background(.red, in: Capsule())
                            .padding(2)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .accessibilityLabel(unread.map { "\(item.name)，\($0.accessibilityDescription)" } ?? item.name)
        .buttonStyle(.plain)
        .contextMenu {
            Button("打开应用") {
                model.openOverflowApp(item)
            }
            Button("打开主页面") {
                model.openOverflowApp(item, preferMainWindow: true)
            }
            Divider()
            Button("退出应用", role: .destructive) {
                model.quitOverflowApp(item)
            }
            .disabled(!model.canQuitOverflowApp(item))
        }
        .onHover { hovering in
            hovered = hovering
            onHover(hovering)
        }
        .onDisappear { onHover(false) }
    }
}
