import SwiftUI

struct SettingsView: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearanceMode") private var appearanceRaw = AppearanceMode.system.rawValue

    var body: some View {
        NavigationStack {
            List {
                Section("外觀模式") {
                    ForEach(AppearanceMode.allCases) { mode in
                        Button {
                            appearanceRaw = mode.rawValue
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mode.title)
                                        .foregroundStyle(palette.primaryText)
                                    Text(mode.detail)
                                        .font(.caption)
                                        .foregroundStyle(palette.secondaryText)
                                }
                                Spacer()
                                if appearanceRaw == mode.rawValue {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(palette.accent)
                                }
                            }
                        }
                        .listRowBackground(palette.card)
                    }
                }

                Section("關於") {
                    Text("雙北公車原生版 v1，資料來源為 TDX 即時公車資料，經既有 API proxy 取得。")
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryText)
                        .listRowBackground(palette.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
