import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark
    case oled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟隨系統"
        case .light: return "淺色"
        case .dark: return "深色"
        case .oled: return "OLED 純黑"
        }
    }

    var detail: String {
        switch self {
        case .system: return "依 iPhone 的外觀設定自動切換"
        case .light: return "白卡片＋品牌藍，和網站版一致"
        case .dark: return "深藍灰卡片，夜間柔和不刺眼"
        case .oled: return "背景純黑 #000000 省電，卡片深色邊框（非玻璃）"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        case .oled: return "moon.stars.fill"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark, .oled: return .dark
        }
    }
}

extension Color {
    /// 以 0xRRGGBB 建立顏色，色票與網站版 Tailwind 藍對齊時較直觀
    init(hex: UInt) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// 依外觀模式計算的色票。品牌藍與網站版一致（#2563eb）。
/// OLED 模式背景維持純黑 #000000，卡片改用極深藍灰 #0A0F1A＋藍灰邊框，
/// 讓畫面有層次、不再整片融成一團，同時仍接近全黑省電。
struct Palette {
    var background: Color
    var card: Color
    var cardElevated: Color
    var chip: Color
    var primaryText: Color
    var secondaryText: Color
    var border: Color
    var accent: Color
    var accentDeep: Color
    var accentSoft: Color
    var warning: Color
    var warningSoft: Color
    var isOLED: Bool
    var isDark: Bool

    /// 品牌漸層：網站藍 #2563eb → 天藍，徽章／按鈕／通勤卡片共用
    var brandGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0x2563EB), Color(hex: 0x0EA5E9)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var accentGradient: LinearGradient { brandGradient }

    static func make(mode: AppearanceMode, colorScheme: ColorScheme) -> Palette {
        switch mode {
        case .oled:
            return Palette(
                background: .black,
                card: Color(hex: 0x0A0F1A),
                cardElevated: Color(hex: 0x0D1526),
                chip: Color(hex: 0x12203A),
                primaryText: .white,
                secondaryText: Color(hex: 0x9FB0C7),
                border: Color(hex: 0x22365C),
                accent: Color(hex: 0x6EA8FF),
                accentDeep: Color(hex: 0x2563EB),
                accentSoft: Color(hex: 0x16294A),
                warning: Color(hex: 0xFDBA74),
                warningSoft: Color(hex: 0x2A1D0D),
                isOLED: true,
                isDark: true
            )
        case .dark:
            return Palette(
                background: Color(hex: 0x0B1220),
                card: Color(hex: 0x131E33),
                cardElevated: Color(hex: 0x18263F),
                chip: Color(hex: 0x1D2F4D),
                primaryText: .white,
                secondaryText: Color(hex: 0xA8B8CE),
                border: Color(hex: 0x26385A),
                accent: Color(hex: 0x5B9BFF),
                accentDeep: Color(hex: 0x2563EB),
                accentSoft: Color(hex: 0x1B3157),
                warning: Color(hex: 0xFDBA74),
                warningSoft: Color(hex: 0x33240F),
                isOLED: false,
                isDark: true
            )
        case .light:
            return Palette(
                background: Color(hex: 0xEEF4FF),
                card: .white,
                cardElevated: .white,
                chip: Color(hex: 0xE3EDFF),
                primaryText: Color(hex: 0x0F1B2D),
                secondaryText: Color(hex: 0x5B6B82),
                border: Color(hex: 0xD7E3F8),
                accent: Color(hex: 0x2563EB),
                accentDeep: Color(hex: 0x1D4ED8),
                accentSoft: Color(hex: 0xDBEAFE),
                warning: Color(hex: 0xC2410C),
                warningSoft: Color(hex: 0xFFF1E5),
                isOLED: false,
                isDark: false
            )
        case .system:
            return make(mode: colorScheme == .dark ? .dark : .light, colorScheme: colorScheme)
        }
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.make(mode: .system, colorScheme: .light)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
