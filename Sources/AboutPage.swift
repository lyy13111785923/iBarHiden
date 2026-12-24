import SwiftUI

struct AboutPage: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .shadow(color: .black.opacity(0.35), radius: 12, x: 0, y: 5)
            Text(AppInfo.name)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(Theme.textPrimary)
                .padding(.top, 14)
            Text("版本 \(AppInfo.version)")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textSecondary)
                .padding(.top, 4)
            Text("一个轻量的 macOS 菜单栏收纳工具：一键隐藏多余的菜单栏图标，让菜单栏保持清爽。")
                .font(.system(size: 12.5))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 420)
                .padding(.top, 14)

            VStack(spacing: 0) {
                infoRow("运行方式", "原生 SwiftUI / AppKit，仅驻留菜单栏")
                cardDivider
                infoRow("隐私", "本地运行。调整单个图标和调用原生菜单需要辅助功能权限")
                cardDivider
                infoRow("系统要求", "macOS 13 及以上，Apple Silicon")
                cardDivider
                infoRow("默认快捷键", "⌥⌘B（可在通用设置中修改）")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
            .frame(maxWidth: 480)
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.05), lineWidth: 1))
            .padding(.top, 22)

            Spacer(minLength: 20)
            Text("\(AppInfo.name) · 让菜单栏只留下你真正需要的图标")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.35))
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 26)
        .padding(.top, 20)
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(key)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 78, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundColor(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }

    private var cardDivider: some View {
        Rectangle().fill(Theme.divider).frame(height: 1)
    }
}
