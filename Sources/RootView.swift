import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 236)
            Rectangle()
                .fill(Theme.divider)
                .frame(width: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
        }
        .ignoresSafeArea(.all)
        .frame(minWidth: 900, minHeight: 580)
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                Text(notice)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color(hex: 0x2C2C31, alpha: 0.98)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 5)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 24)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.notice)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        switch model.page {
        case .layout: LayoutPage()
        case .general: GeneralPage()
        case .guide: GuidePage()
        case .about: AboutPage()
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 32)

            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 82, height: 82)
                .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 4)

            Text("\(AppInfo.name) \(AppInfo.version)")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .padding(.top, 10)

            Text(statusText)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.65))
                .padding(.top, 4)

            Text("纯本地运行 · 无需联网")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .padding(.top, 10)

            VStack(spacing: 8) {
                ForEach(Page.allCases, id: \.self) { page in
                    SidebarButton(page: page, selected: model.page == page) {
                        model.page = page
                    }
                }
            }
            .padding(.top, 26)
            .padding(.horizontal, 12)

            Spacer(minLength: 12)

            Button {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                    Text("退出 \(AppInfo.name)")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundColor(.white.opacity(0.72))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(colors: [Theme.sidebarTop, Theme.sidebarBottom],
                           startPoint: .top,
                           endPoint: .bottom)
        )
    }

    private var statusText: String {
        if model.items.isEmpty { return "正在读取菜单栏…" }
        return model.isCollapsed ? "已收纳 \(model.hiddenTotal) 个图标" : "已展开 \(model.hiddenTotal) 个图标"
    }
}

struct SidebarButton: View {
    let page: Page
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(LinearGradient(colors: page.tint, startPoint: .top, endPoint: .bottom))
                    )
                Text(page.title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundColor(.white.opacity(selected ? 1.0 : 0.88))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 11)
                    .fill(selected ? Theme.accent : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }
}
