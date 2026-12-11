import SwiftUI

struct HomeView: View {
    @Environment(\.palette) private var palette
    @EnvironmentObject private var store: UserStore
    @EnvironmentObject private var locationManager: LocationManager

    @State private var keyword = ""
    @State private var results: [RouteSummary] = []
    @State private var hasSearched = false
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var pinETA: [String: String] = [:]
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                searchSection
                if !store.pins.isEmpty { pinsSection }
                if !results.isEmpty || hasSearched { resultsSection }
                if !store.favorites.isEmpty { favoritesSection }
                if !store.recents.isEmpty { recentsSection }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("雙北公車")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("設定")
                }
            }
            .navigationDestination(for: RouteDestination.self) { destination in
                RouteView(summary: destination.summary,
                          initialDirection: destination.initialDirection)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .refreshable {
                await loadPinETA()
            }
            .task {
                locationManager.requestIfNeeded()
                await loadPinETA()
            }
        }
    }

    // MARK: 搜尋

    private var searchSection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(palette.secondaryText)
                TextField("輸入路線，如 307、667、承德", text: $keyword)
                    .foregroundStyle(palette.primaryText)
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }
                    .autocorrectionDisabled()
                if isSearching {
                    ProgressView()
                } else if !keyword.isEmpty {
                    Button("搜尋") { Task { await search() } }
                        .fontWeight(.semibold)
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(palette.card)

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .listRowBackground(palette.card)
            }
        }
    }

    private var resultsSection: some View {
        Section("搜尋結果") {
            if results.isEmpty {
                Text("找不到符合的路線，請確認路線名稱")
                    .foregroundStyle(palette.secondaryText)
                    .listRowBackground(palette.card)
            }
            ForEach(results) { summary in
                routeRow(summary)
            }
        }
    }

    private var favoritesSection: some View {
        Section("收藏路線") {
            ForEach(store.favorites) { summary in
                routeRow(summary)
            }
        }
    }

    private var recentsSection: some View {
        Section("最近查詢") {
            ForEach(store.recents) { summary in
                routeRow(summary)
            }
        }
    }

    private func routeRow(_ summary: RouteSummary) -> some View {
        NavigationLink(value: RouteDestination(summary: summary)) {
            HStack(spacing: 12) {
                Text(summary.routeName)
                    .font(.title3.bold())
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: 64, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(summary.departure) → \(summary.destination)")
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Text(summary.city.displayName)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }
                Spacer()
                Button {
                    store.toggleFavorite(summary)
                } label: {
                    Image(systemName: store.isFavorite(summary) ? "star.fill" : "star")
                        .foregroundStyle(store.isFavorite(summary) ? .yellow : palette.secondaryText)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(store.isFavorite(summary) ? "取消收藏" : "加入收藏")
            }
            .padding(.vertical, 2)
        }
        .listRowBackground(palette.card)
    }

    // MARK: 通勤卡片

    private var pinsSection: some View {
        Section("通勤卡片") {
            ForEach(store.pins) { pin in
                NavigationLink(value: RouteDestination(
                    summary: RouteSummary(routeName: pin.routeName, cityRaw: pin.cityRaw,
                                          departure: "", destination: pin.destination),
                    initialDirection: pin.direction
                )) {
                    HStack(spacing: 12) {
                        Image(systemName: "pin.fill")
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(pin.routeName) 往\(pin.destination)")
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.primaryText)
                            Text("\(pin.stopName) · \(pin.city.displayName)")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Text(pinETA[pin.id] ?? "讀取中…")
                            .fontWeight(.bold)
                            .foregroundStyle(palette.accent)
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(palette.card)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        store.togglePin(pin)
                    } label: {
                        Label("取消釘選", systemImage: "pin.slash")
                    }
                }
            }
        }
    }

    // MARK: 動作

    private func search() async {
        let query = keyword.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, !isSearching else { return }
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            results = try await APIClient.shared.searchRoutes(keyword: query)
            hasSearched = true
        } catch {
            results = []
            hasSearched = false
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "搜尋失敗，請稍後再試"
        }
    }

    private func loadPinETA() async {
        for pin in store.pins {
            do {
                let entries = try await APIClient.shared.eta(routeName: pin.routeName, city: pin.city)
                let match = entries.first {
                    ($0.Direction ?? 0) == pin.direction
                        && (($0.StopUID != nil && $0.StopUID == pin.stopUID)
                            || ($0.StopID != nil && $0.StopID == pin.stopID)
                            || $0.StopName?.text == pin.stopName)
                }
                pinETA[pin.id] = match?.displayText ?? "—"
            } catch {
                pinETA[pin.id] = "讀取失敗"
            }
        }
    }
}
