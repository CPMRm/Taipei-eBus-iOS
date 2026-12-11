import SwiftUI

struct SettingsView: View {
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearanceMode") private var appearanceRaw = AppearanceMode.system.rawValue

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "外觀模式", systemImage: "paintpalette.fill",
                                      palette: palette)
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(AppearanceMode.allCases) { mode in
                                appearanceCard(mode)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "Liquid Glass", systemImage: "drop.fill",
                                      palette: palette)
                        HStack(spacing: 14) {
                            Image(systemName: "sparkles")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(palette.accent)
                                .frame(width: 48, height: 48)
                                .glassPill(palette)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("玻璃介面自動啟用")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.primaryText)
                                Text("iOS 26 使用真正的 Liquid Glass 材質，搜尋欄、卡片與按鈕會折射背景光暈；舊系統自動改用毛玻璃效果。OLED 純黑模式則維持深色邊框卡以省電。")
                                    .font(.footnote)
                                    .foregroundStyle(palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .glassCard(palette, cornerRadius: 20)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "關於", systemImage: "info.circle.fill",
                                      palette: palette)
                        HStack(spacing: 14) {
                            Image(systemName: "bus.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 50, height: 50)
                                .background(palette.brandGradient)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("雙北公車 v1.2")
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(palette.primaryText)
                                Text("原生 SwiftUI 版，資料來源為 TDX 即時公車資料，經既有 API proxy 取得。")
                                    .font(.footnote)
                                    .foregroundStyle(palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .cardSurface(palette, cornerRadius: 20)
                    }
                }
                .padding(18)
            }
            .background(AmbientBackground(palette: palette))
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    // MARK: 外觀預覽卡

    private func appearanceCard(_ mode: AppearanceMode) -> some View {
        let isSelected = appearanceRaw == mode.rawValue
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                appearanceRaw = mode.rawValue
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                preview(mode)
                HStack(spacing: 6) {
                    Image(systemName: mode.symbol)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(palette.accent)
                    Text(mode.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.body.weight(.bold))
                            .foregroundStyle(palette.accent)
                    }
                }
                Text(mode.detail)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(palette, cornerRadius: 18, elevated: true, interactive: true)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? palette.accent : Color.clear,
                            lineWidth: 2.2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title)，\(mode.detail)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 小色塊預覽：模擬該模式的底色、卡片與品牌藍徽章
    @ViewBuilder
    private func preview(_ mode: AppearanceMode) -> some View {
        if mode == .system {
            HStack(spacing: 0) {
                previewScene(Palette.make(mode: .light, colorScheme: .light))
                previewScene(Palette.make(mode: .dark, colorScheme: .dark))
            }
            .frame(height: 74)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(palette.border, lineWidth: 0.8)
            )
        } else {
            previewScene(Palette.make(mode: mode, colorScheme: .dark))
                .frame(height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(palette.border, lineWidth: 0.8)
                )
        }
    }

    private func previewScene(_ scene: Palette) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(scene.brandGradient)
                    .frame(width: 26, height: 15)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(scene.primaryText.opacity(0.75))
                    .frame(width: 34, height: 7)
            }
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(scene.cardElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(scene.border, lineWidth: 1)
                )
                .frame(height: 24)
                .overlay(alignment: .leading) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(hex: 0x16A34A))
                            .frame(width: 9, height: 9)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(scene.secondaryText.opacity(0.7))
                            .frame(width: 40, height: 6)
                    }
                    .padding(.leading, 8)
                }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(scene.background)
    }
}
