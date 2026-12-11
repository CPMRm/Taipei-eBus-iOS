import SwiftUI

// MARK: - 卡片表面

/// 統一卡片外觀：圓角、邊框，淺色模式加柔和陰影，
/// 深色／OLED 靠卡片底色與邊框建立層次（OLED 卡片為極深藍灰，非全黑融底）。
struct CardSurface: ViewModifier {
    let palette: Palette
    var cornerRadius: CGFloat = 18
    var elevated: Bool = false

    func body(content: Content) -> some View {
        content
            .background(elevated ? palette.cardElevated : palette.card)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(palette.border, lineWidth: palette.isOLED ? 1 : 0.8)
            )
            .shadow(
                color: palette.isDark ? .clear : Color(hex: 0x2563EB).opacity(0.10),
                radius: 10, x: 0, y: 4
            )
    }
}

extension View {
    func cardSurface(_ palette: Palette, cornerRadius: CGFloat = 18, elevated: Bool = false) -> some View {
        modifier(CardSurface(palette: palette, cornerRadius: cornerRadius, elevated: elevated))
    }

    /// 舊名相容（v1 的 cardStyle）
    func cardStyle(_ palette: Palette) -> some View {
        cardSurface(palette)
    }
}

// MARK: - 路線號徽章

/// 路線號放在品牌藍漸層圓角徽章裡，白字粗體，與網站版標籤同一語言。
struct RouteBadge: View {
    let name: String
    let palette: Palette
    var large: Bool = false

    var body: some View {
        Text(name)
            .font(large ? .title2.weight(.heavy) : .headline.weight(.heavy))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, large ? 14 : 10)
            .padding(.vertical, large ? 10 : 7)
            .frame(minWidth: large ? 84 : 62)
            .background(palette.brandGradient)
            .clipShape(RoundedRectangle(cornerRadius: large ? 14 : 11, style: .continuous))
            .accessibilityLabel("路線 \(name)")
    }
}

// MARK: - ETA 膠囊標籤

/// ETA 狀態色階：進站中綠、3 分內橘紅、一般藍、未發車紫、無車灰。
/// 由 displayText 推導，首頁通勤卡片與路線頁站牌列共用，靠右成整齊一欄。
struct ETAPill: View {
    let text: String
    let palette: Palette
    /// 放在藍色漸層卡片上時，灰階狀態改用半透明白底維持可讀性
    var onGradient: Bool = false

    private enum Tone {
        case arriving, urgent, normal, pending, inactive
    }

    private var tone: Tone {
        if text.contains("進站中") { return .arriving }
        if text.contains("尚未發車") { return .pending }
        if text.contains("末班") || text.contains("未營運")
            || text.contains("不停靠") || text == "—" || text.contains("失敗") {
            return .inactive
        }
        if let minutes = Self.minutes(in: text), minutes <= 3 { return .urgent }
        return .normal
    }

    private static func minutes(in text: String) -> Int? {
        let digits = text.filter { $0.isNumber }
        return digits.isEmpty ? nil : Int(digits)
    }

    private var background: Color {
        switch tone {
        case .arriving: return Color(hex: 0x16A34A)
        case .urgent: return Color(hex: 0xEA580C)
        case .normal: return onGradient ? Color.white.opacity(0.22) : palette.accentSoft
        case .pending: return onGradient ? Color.white.opacity(0.22)
            : (palette.isDark ? Color(hex: 0x2A2150) : Color(hex: 0xEDE9FE))
        case .inactive: return onGradient ? Color.white.opacity(0.18) : palette.chip
        }
    }

    private var foreground: Color {
        switch tone {
        case .arriving, .urgent: return .white
        case .normal: return onGradient ? .white : palette.accent
        case .pending: return onGradient ? .white
            : (palette.isDark ? Color(hex: 0xC4B5FD) : Color(hex: 0x6D28D9))
        case .inactive: return onGradient ? Color.white.opacity(0.85) : palette.secondaryText
        }
    }

    private var icon: String? {
        switch tone {
        case .arriving: return "bus.fill"
        case .urgent: return "timer"
        case .normal, .pending, .inactive: return nil
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 78)
        .background(background)
        .clipShape(Capsule())
    }
}

// MARK: - 區塊標題 / 小標籤

struct SectionHeader: View {
    let title: String
    var systemImage: String? = nil
    var trailing: String? = nil
    let palette: Palette

    var body: some View {
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.accent)
            }
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.primaryText)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryText)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct CityTag: View {
    let city: City
    let palette: Palette

    var body: some View {
        Text(city.displayName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(palette.accentSoft)
            .clipShape(Capsule())
    }
}

// MARK: - 收藏星號（獨立按鈕，避免巢狀在 NavigationLink 裡點不到）

struct FavoriteStarButton: View {
    let summary: RouteSummary
    let palette: Palette
    @EnvironmentObject private var store: UserStore

    var body: some View {
        let isFavorite = store.isFavorite(summary)
        Button {
            store.toggleFavorite(summary)
        } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.body.weight(.semibold))
                .foregroundStyle(isFavorite ? Color(hex: 0xF59E0B) : palette.secondaryText)
                .frame(width: 44, height: 44)
                .background(isFavorite ? Color(hex: 0xF59E0B).opacity(palette.isDark ? 0.18 : 0.14)
                                       : palette.chip.opacity(0.6))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? "取消收藏 \(summary.routeName)" : "收藏 \(summary.routeName)")
    }
}

// MARK: - 空狀態提示卡 / 警示卡

struct EmptyHintCard: View {
    let systemImage: String
    let title: String
    let message: String
    let palette: Palette

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 48, height: 48)
                .background(palette.accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryText)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(palette)
    }
}

struct WarningCard: View {
    let systemImage: String
    let title: String?
    let message: String
    let palette: Palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.bold))
                .foregroundStyle(palette.warning)
                .frame(width: 38, height: 38)
                .background(palette.warning.opacity(palette.isDark ? 0.18 : 0.14))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 3) {
                if let title, !title.isEmpty {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryText)
                }
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.warningSoft)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(palette.warning.opacity(0.45), lineWidth: 1)
        )
    }
}
