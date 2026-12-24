import SwiftUI

struct GuidePage: View {
    var body: some View {
        ScrollView(showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("使用教程")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Theme.textPrimary)
                    Text("三步把菜单栏里多余的图标收起来")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(.bottom, 2)

                SettingsCard(title: "三步上手") {
                    stepRow(index: "1",
                            title: "认识菜单栏开关",
                            detail: "菜单栏开关默认显示为「⋯」，可在通用设置更换。单击可展开或收起，右键可打开设置。")
                    cardDivider
                    stepRow(index: "2",
                            title: "选择常显应用",
                            detail: "在菜单栏布局页进入辅助功能设置，允许 \(AppInfo.name) 后开启或关闭常显开关。操作期间请暂停使用鼠标。系统图标和同一进程的多个图标暂不支持独立调整。")
                    cardDivider
                    stepRow(index: "3",
                            title: "展开时查看并使用隐藏图标",
                            detail: "展开后被收纳的图标会换行显示在菜单栏下方的深色圆角“第二栏”里（对齐在菜单栏开关下方，不会被刘海屏遮挡），单击优先调用原生菜单，右键可打开应用、打开主页面或退出应用。如想改为在菜单栏内原地展开，可在“通用设置”中关闭“展开时换行到下方第二栏”。点击其他位置或按 ⌥⌘B 即可再次收起。")
                }

                SettingsCard(title: "小技巧") {
                    tipRow(symbol: "keyboard", text: "默认全局快捷键 ⌥⌘B，在任意应用中都能收起 / 展开，可在“通用设置”里重新录制。")
                    cardDivider
                    tipRow(symbol: "eye.slash", text: "图标过多时，可先关闭暂时不用的菜单栏项目，再尝试调整被遮挡的图标。")
                    cardDivider
                    tipRow(symbol: "display", text: "刘海屏 Mac 的菜单栏空间有限：展开后仍放不下的图标，会自动显示在菜单栏下方的第二栏浮层里，点击即可打开对应 App。")
                    cardDivider
                    tipRow(symbol: "gearshape.2", text: "想减少系统图标？打开“系统设置 → 控制中心”，关闭不需要常驻的模块即可。")
                }
            }
            .padding(.top, 32)
            .padding(.horizontal, 26)
            .padding(.bottom, 24)
        }
    }

    private func stepRow(index: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(index)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.accent))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 11)
    }

    private func tipRow(symbol: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(hex: 0x4FC3FF))
                .frame(width: 20, height: 20)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundColor(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }

    private var cardDivider: some View {
        Rectangle().fill(Theme.divider).frame(height: 1)
    }
}
