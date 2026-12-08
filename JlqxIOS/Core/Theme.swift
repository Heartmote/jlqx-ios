import SwiftUI

// ===== 与 Android Theme.kt 完全一致的浅色高级感配色 ======
// 层级：外衬灰 → 画布近白 → 卡片纯白 + 极淡边界 + 轻投影
extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

enum Theme {
    static let rootBg      = Color(hex: 0xF4F5F7)
    static let canvasBg    = Color(hex: 0xFAFAFB)
    static let cardBg      = Color(hex: 0xFFFFFF)
    static let cardBorder  = Color(hex: 0xECEEF1)
    static let inkBg       = Color(hex: 0xF7F8FA)

    static let textPrimary   = Color(hex: 0x14161A)
    static let textSecondary = Color(hex: 0x7A8394)
    static let textTertiary  = Color(hex: 0xA8B0BD)

    static let accent     = Color(hex: 0x2B6CF6)
    static let accentSoft = Color(hex: 0xEAF0FF)
    static let success    = Color(hex: 0x17A673)
    static let warning    = Color(hex: 0xE8A317)
    static let danger     = Color(hex: 0xE5484D)
}