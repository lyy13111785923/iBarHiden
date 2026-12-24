import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }
}

enum Theme {
    static let accent = Color(hex: 0x0A84FF)
    static let bg = Color(hex: 0x1B1B1E)
    static let card = Color.white.opacity(0.055)
    static let row = Color.white.opacity(0.055)
    static let rowSelected = Color(hex: 0x0A84FF)
    static let sidebarTop = Color(hex: 0x4B4B50)
    static let sidebarBottom = Color(hex: 0x2A2A2D)
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.55)
    static let divider = Color.white.opacity(0.07)
    static let orange = Color(hex: 0xFFB340)
    static let red = Color(hex: 0xFF6B6B)
}

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Theme.accent.opacity(configuration.isPressed ? 0.7 : 1.0))
            )
    }
}
