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
        case .light: return "固定淺色介面"
        case .dark: return "固定深色介面"
        case .oled: return "背景純黑 #000000，OLED 螢幕像素關閉更省電"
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

/// 依外觀模式計算的色票。OLED 模式背景與卡片皆純黑，只用細邊框區隔。
struct Palette {
    var background: Color
    var card: Color
    var primaryText: Color
    var secondaryText: Color
    var border: Color
    var accent: Color
    var isOLED: Bool

    static func make(mode: AppearanceMode, colorScheme: ColorScheme) -> Palette {
        switch mode {
        case .oled:
            return Palette(
                background: .black,
                card: .black,
                primaryText: .white,
                secondaryText: Color(white: 0.72),
                border: Color(white: 0.28),
                accent: Color(red: 0.45, green: 0.72, blue: 1.0),
                isOLED: true
            )
        case .dark:
            return Palette(
                background: Color(red: 0.04, green: 0.07, blue: 0.13),
                card: Color(red: 0.09, green: 0.13, blue: 0.22),
                primaryText: .white,
                secondaryText: Color(white: 0.72),
                border: Color(white: 0.25),
                accent: Color(red: 0.45, green: 0.72, blue: 1.0),
                isOLED: false
            )
        case .light:
            return Palette(
                background: Color(red: 0.95, green: 0.97, blue: 1.0),
                card: .white,
                primaryText: Color(red: 0.06, green: 0.09, blue: 0.16),
                secondaryText: Color(white: 0.42),
                border: Color(white: 0.85),
                accent: Color(red: 0.15, green: 0.39, blue: 0.92),
                isOLED: false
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

extension View {
    func cardStyle(_ palette: Palette) -> some View {
        self
            .background(palette.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(palette.border, lineWidth: palette.isOLED ? 1 : 0.5)
            )
    }
}
