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
    @State private var searchGeneration = 0
    @State private var lastSearchedKeyword = ""
    @FocusState private var searchFocused: Bool

    private let quickRoutes = ["307", "667", "265", "668"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    searchCard
                    quickChips
                    if let errorMessage {
                        errorCard(errorMessage)
                    }
                    if isSearching || hasSearched {
                        resultsSection
                    }
                    pinsSection
                    favoritesSection
                    if !store.recents.isEmpty {
                        recentsSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background(palette.background)
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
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
            .task(id: keyword) {
                // 輸入即搜尋：停頓約 400ms 後自動查，空字串清除結果
                let query = keyword.trimmingCharacters(in: .whitespaces)
                if query.isEmpty {
                    results = []
                    hasSearched = false
                    errorMessage = nil
                    lastSearchedKeyword = ""
                    return
                }
                if query == lastSearchedKeyword && hasSearched { return }
                try? await Task.sleep(nanoseconds: 400_000_000)
                if Task.isCancelled { return }
                await search()
            }
            .task {
                locationManager.requestIfNeeded()
                await loadPinETA()
                // 通勤卡片 ETA 每 15 秒更新（與路線頁一致）
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    if Task.isCancelled { break }
                    await loadPinETA()
                }
            }
        }
    }

    // MARK: 品牌區

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "bus.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(palette.brandGradient)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .shadow(color: Color(hex: 0x2563EB).opacity(palette.isDark ? 0.35 : 0.30),
                        radius: 10, x: 0, y: 5)

            VStack(alignment: .leading, spacing: 2) {
                Text("雙北公車")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(palette.primaryText)
                Text("即時到站 · 臺北 / 新北")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryText)
            }

            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .frame(width: 46, height: 46)
                    .background(palette.cardElevated)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("設定")
        }
        .padding(.top, 6)
    }

    // MARK: 搜尋

    private var searchCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.bold))
                .foregroundStyle(palette.accent)
                .frame(width: 38, height: 38)
                .background(palette.accentSoft)
                .clipShape(Circle())

            TextField("輸入路線，如 307、667、承德", text: $keyword)
                .font(.body)
                .foregroundStyle(palette.primaryText)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused($searchFocused)
                .onSubmit { Task { await search() } }

            if !keyword.isEmpty {
                Button {
                    keyword = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 36, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜尋")
            }

            Button {
                searchFocused = false
                Task { await search() }
            } label: {
                Group {
                    if isSearching {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text("搜尋")
                            .font(.subheadline.weight(.bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(minWidth: 58, minHeight: 44)
                .background(palette.brandGradient)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(keyword.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
            .accessibilityLabel("搜尋路線")
        }
        .padding(8)
        .cardSurface(palette, cornerRadius: 24, elevated: true)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(searchFocused ? palette.accent : Color.clear, lineWidth: 1.6)
        )
    }

    private var quickChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                Text("熱門")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryText)
                ForEach(quickRoutes, id: \.self) { route in
                    Button {
                        keyword = route
                        searchFocused = false
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bus.fill")
                                .font(.caption2.weight(.bold))
                            Text(route)
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(keyword == route ? Color.white : palette.accent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background {
                            if keyword == route {
                                Capsule().fill(palette.brandGradient)
                            } else {
                                Capsule().fill(palette.chip)
                            }
                        }
                        .overlay(Capsule().stroke(palette.border, lineWidth: keyword == route ? 0 : 0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("搜尋 \(route) 路線")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func errorCard(_ message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.warning)
            Text(message)
                .font(.footnote)
                .foregroundStyle(palette.primaryText)
            Spacer()
            Button("重試") { Task { await search() } }
                .font(.footnote.weight(.bold))
                .foregroundStyle(palette.accent)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(palette.warningSoft)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(palette.warning.opacity(0.45), lineWidth: 1)
        )
    }

    // MARK: 路線卡片列（搜尋結果 / 收藏 / 最近查詢共用）

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "搜尋結果", systemImage: "magnifyingglass",
                          trailing: isSearching ? "搜尋中…" : "\(results.count) 條路線",
                          palette: palette)
            if isSearching && results.isEmpty {
                HStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在查詢臺北與新北路線…")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                }
                .padding(18)
                .cardSurface(palette)
            } else if results.isEmpty {
                EmptyHintCard(systemImage: "bus",
                              title: "找不到符合的路線",
                              message: "確認一下路線名稱，或試試只輸入數字，例如 307。",
                              palette: palette)
            } else {
                ForEach(results) { summary in
                    routeCard(summary)
                }
            }
        }
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "收藏路線", systemImage: "star.fill", palette: palette)
            if store.favorites.isEmpty {
                EmptyHintCard(systemImage: "star",
                              title: "還沒有收藏路線",
                              message: "搜尋結果或路線頁點星號，就能把常用路線放在這裡一鍵開啟。",
                              palette: palette)
            } else {
                ForEach(store.favorites) { summary in
                    routeCard(summary)
                }
            }
        }
    }

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "最近查詢", systemImage: "clock.arrow.circlepath", palette: palette)
            ForEach(store.recents) { summary in
                routeCard(summary)
            }
        }
    }

    private func routeCard(_ summary: RouteSummary) -> some View {
        HStack(spacing: 6) {
            NavigationLink(value: RouteDestination(summary: summary)) {
                HStack(spacing: 13) {
                    RouteBadge(name: summary.routeName, palette: palette)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(routeEndpoints(summary))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                        CityTag(city: summary.city, palette: palette)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.secondaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            FavoriteStarButton(summary: summary, palette: palette)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .cardSurface(palette, cornerRadius: 18)
    }

    private func routeEndpoints(_ summary: RouteSummary) -> String {
        if summary.departure.isEmpty && summary.destination.isEmpty {
            return "點按查看即時到站"
        }
        if summary.departure.isEmpty { return "往\(summary.destination)" }
        if summary.destination.isEmpty { return summary.departure }
        return "\(summary.departure) → \(summary.destination)"
    }

    // MARK: 通勤卡片

    private var pinsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "通勤卡片", systemImage: "pin.fill",
                          trailing: store.pins.isEmpty ? nil : "每 15 秒更新",
                          palette: palette)
            if store.pins.isEmpty {
                EmptyHintCard(systemImage: "pin",
                              title: "把常搭的站牌釘在這裡",
                              message: "進入路線頁，點站牌右邊的圖釘，這裡就會即時顯示你的公車還有幾分鐘到。",
                              palette: palette)
            } else {
                ForEach(store.pins) { pin in
                    pinCard(pin)
                }
            }
        }
    }

    private func pinCard(_ pin: CommutePin) -> some View {
        NavigationLink(value: RouteDestination(
            summary: RouteSummary(routeName: pin.routeName, cityRaw: pin.cityRaw,
                                  departure: "", destination: pin.destination),
            initialDirection: pin.direction
        )) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(pin.routeName)
                            .font(.title2.weight(.heavy))
                            .foregroundStyle(.white)
                        Text("往\(pin.destination)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.caption.weight(.bold))
                        Text("\(pin.stopName) · \(pin.city.displayName)")
                            .font(.footnote)
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color.white.opacity(0.82))
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    ETAPill(text: pinETA[pin.id] ?? "讀取中…", palette: palette, onGradient: true)
                    HStack(spacing: 2) {
                        Text("查看路線")
                            .font(.caption2.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(Color.white.opacity(0.75))
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.brandGradient)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(palette.isDark ? 0.16 : 0), lineWidth: 1)
            )
            .shadow(color: Color(hex: 0x2563EB).opacity(palette.isDark ? 0.30 : 0.28),
                    radius: 12, x: 0, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                store.togglePin(pin)
            } label: {
                Label("取消釘選", systemImage: "pin.slash")
            }
        }
        .accessibilityHint("長按可取消釘選")
    }

    // MARK: 動作

    private func search() async {
        let query = keyword.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        searchGeneration += 1
        let generation = searchGeneration
        isSearching = true
        errorMessage = nil
        do {
            let found = try await APIClient.shared.searchRoutes(keyword: query)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            results = found
            hasSearched = true
            lastSearchedKeyword = query
            isSearching = false
        } catch is CancellationError {
            if generation == searchGeneration { isSearching = false }
        } catch {
            guard generation == searchGeneration, !Task.isCancelled else { return }
            results = []
            hasSearched = false
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "搜尋失敗，請稍後再試"
            isSearching = false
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
                if pinETA[pin.id] == nil {
                    pinETA[pin.id] = "讀取失敗"
                }
            }
        }
    }
}
