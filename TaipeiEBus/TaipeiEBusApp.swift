import SwiftUI

@main
struct TaipeiEBusApp: App {
    @AppStorage("appearanceMode") private var appearanceRaw = AppearanceMode.system.rawValue
    @StateObject private var store = UserStore()
    @StateObject private var locationManager = LocationManager()

    private var mode: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    var body: some Scene {
        WindowGroup {
            RootView(mode: mode)
                .environmentObject(store)
                .environmentObject(locationManager)
                .preferredColorScheme(mode.preferredColorScheme)
        }
    }
}

private struct RootView: View {
    let mode: AppearanceMode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HomeView()
            .environment(\.palette, Palette.make(mode: mode, colorScheme: colorScheme))
    }
}
