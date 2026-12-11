import SwiftUI
import CoreLocation

@MainActor
final class RouteViewModel: ObservableObject {
    let summary: RouteSummary

    @Published var stopsByDirection: [Int: [BusStop]] = [:]
    @Published var direction: Int = 0
    @Published var etaEntries: [ETAEntry] = []
    @Published var vehicles: [VehiclePosition] = []
    @Published var shapeByDirection: [Int: [CLLocationCoordinate2D]] = [:]
    @Published var alerts: [AlertEntry] = []
    @Published var lastBusByDirection: [Int: String] = [:]
    @Published var hasSchedule = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var lastUpdated: Date?

    private var routeID: String?

    init(summary: RouteSummary) {
        self.summary = summary
    }

    var directions: [Int] { stopsByDirection.keys.sorted() }
    var stops: [BusStop] { stopsByDirection[direction] ?? [] }
    var currentVehicles: [VehiclePosition] {
        vehicles.filter { ($0.Direction ?? 0) == direction && $0.coordinate != nil }
    }
    var polyline: [CLLocationCoordinate2D] {
        if let shape = shapeByDirection[direction], shape.count > 1 {
            return shape
        }
        // Shape 失敗或無資料時退回站牌連線（與網站一致）
        return stops.compactMap { $0.coordinate }
    }

    func destinationName(for dir: Int) -> String {
        stopsByDirection[dir]?.last?.name ?? ""
    }

    func eta(for stop: BusStop) -> ETAEntry? {
        etaEntries.first {
            ($0.Direction ?? 0) == direction
                && (($0.StopUID != nil && $0.StopUID == stop.StopUID)
                    || ($0.StopID != nil && $0.StopID == stop.StopID)
                    || $0.StopName?.text == stop.name)
        }
    }

    private func hasBus(_ dir: Int) -> Bool {
        vehicles.contains { ($0.Direction ?? 0) == dir }
            || etaEntries.contains {
                ($0.Direction ?? 0) == dir && ($0.StopStatus ?? 0) == 0 && $0.EstimateTime != nil
            }
    }

    func load(initialDirection: Int?) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let entries = try await APIClient.shared.stopsOfRoute(
                routeName: summary.routeName, city: summary.city)
            routeID = entries.first?.RouteID
            var grouped: [Int: [BusStop]] = [:]
            for entry in entries {
                let dir = entry.Direction ?? 0
                let stops = (entry.Stops ?? []).sorted { $0.sequence < $1.sequence }
                // 同方向多筆（支線變體）時取站數最多的一筆
                if stops.count > (grouped[dir]?.count ?? 0) {
                    grouped[dir] = stops
                }
            }
            stopsByDirection = grouped
            if let initialDirection, grouped[initialDirection] != nil {
                direction = initialDirection
            } else if grouped[0] != nil {
                direction = 0
            } else {
                direction = grouped.keys.sorted().first ?? 0
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "載入路線失敗，請稍後再試"
            return
        }
        await loadAuxiliary()
        await refreshLive(autoSwitchDirection: initialDirection == nil)
    }

    /// Shape / Alert / Schedule 為輔助資料，失敗不擋主畫面
    private func loadAuxiliary() async {
        if let shapes = try? await APIClient.shared.shapes(
            routeName: summary.routeName, city: summary.city) {
            var byDirection: [Int: [CLLocationCoordinate2D]] = [:]
            for shape in shapes {
                let coords = shape.coordinates
                if coords.count > (byDirection[shape.Direction ?? 0]?.count ?? 0) {
                    byDirection[shape.Direction ?? 0] = coords
                }
            }
            shapeByDirection = byDirection
        }
        if let allAlerts = try? await APIClient.shared.alerts(city: summary.city) {
            alerts = allAlerts.filter {
                $0.applies(toRoute: summary.routeName, routeID: routeID)
            }
        }
        if let schedules = try? await APIClient.shared.schedules(
            routeName: summary.routeName, city: summary.city) {
            hasSchedule = !schedules.isEmpty
            var byDirection: [Int: String] = [:]
            for schedule in schedules {
                if let last = schedule.lastDepartureHHmm {
                    let dir = schedule.Direction ?? 0
                    if last > (byDirection[dir] ?? "") {
                        byDirection[dir] = last
                    }
                }
            }
            lastBusByDirection = byDirection
        }
    }

    func refreshLive(autoSwitchDirection: Bool) async {
        do {
            async let etaTask = APIClient.shared.eta(routeName: summary.routeName, city: summary.city)
            async let vehicleTask = APIClient.shared.vehicles(routeName: summary.routeName, city: summary.city)
            etaEntries = try await etaTask
            vehicles = try await vehicleTask
            lastUpdated = Date()
            errorMessage = nil
            // 搜尋後自動切換到有車方向（只在初次載入判斷，與網站一致）
            if autoSwitchDirection {
                let other = 1 - direction
                if stopsByDirection[other] != nil, !hasBus(direction), hasBus(other) {
                    direction = other
                }
            }
        } catch {
            if etaEntries.isEmpty {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "即時資料載入失敗"
            }
        }
    }
}

struct RouteView: View {
    let summary: RouteSummary
    var initialDirection: Int? = nil

    @Environment(\.palette) private var palette
    @EnvironmentObject private var store: UserStore
    @EnvironmentObject private var locationManager: LocationManager
    @StateObject private var viewModel: RouteViewModel
    @State private var selectedVehicle: VehiclePosition?

    init(summary: RouteSummary, initialDirection: Int? = nil) {
        self.summary = summary
        self.initialDirection = initialDirection
        _viewModel = StateObject(wrappedValue: RouteViewModel(summary: summary))
    }

    var body: some View {
        List {
            if viewModel.directions.count > 1 {
                directionSection
            }
            if !viewModel.alerts.isEmpty {
                alertsSection
            }
            if let warning = lastBusWarning {
                Section {
                    Label(warning, systemImage: "moon.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)
                        .listRowBackground(palette.card)
                }
            }
            if !viewModel.stops.isEmpty {
                mapSection
                stopsSection
            }
            if viewModel.isLoading {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("載入中…")
                        Spacer()
                    }
                    .listRowBackground(palette.card)
                }
            }
            if let error = viewModel.errorMessage {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).foregroundStyle(.red)
                        Button("重新載入") {
                            Task { await viewModel.load(initialDirection: initialDirection) }
                        }
                    }
                    .listRowBackground(palette.card)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.background)
        .navigationTitle("\(summary.routeName) · \(summary.city.displayName)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.toggleFavorite(filledSummary)
                } label: {
                    Image(systemName: store.isFavorite(summary) ? "star.fill" : "star")
                        .foregroundStyle(store.isFavorite(summary) ? .yellow : palette.secondaryText)
                }
                .accessibilityLabel("收藏路線")
            }
        }
        .refreshable {
            await viewModel.refreshLive(autoSwitchDirection: false)
        }
        .sheet(item: $selectedVehicle) { vehicle in
            VehicleDetailView(vehicle: vehicle, city: summary.city)
                .presentationDetents([.height(280)])
        }
        .task {
            locationManager.requestIfNeeded()
            await viewModel.load(initialDirection: initialDirection)
            store.recordRecent(filledSummary)
            // 每 15 秒自動更新即時資料（與網站一致）
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if Task.isCancelled { break }
                await viewModel.refreshLive(autoSwitchDirection: false)
            }
        }
    }

    private var filledSummary: RouteSummary {
        var result = summary
        if result.departure.isEmpty {
            result.departure = viewModel.stopsByDirection[0]?.first?.name ?? ""
        }
        if result.destination.isEmpty {
            result.destination = viewModel.destinationName(for: 0)
        }
        return result
    }

    // MARK: 區塊

    private var directionSection: some View {
        Section {
            Picker("方向", selection: $viewModel.direction) {
                ForEach(viewModel.directions, id: \.self) { dir in
                    Text("往\(viewModel.destinationName(for: dir))").tag(dir)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(palette.card)
        }
    }

    private var alertsSection: some View {
        Section("營運通告") {
            ForEach(viewModel.alerts) { alert in
                VStack(alignment: .leading, spacing: 4) {
                    if let title = alert.Title, !title.isEmpty {
                        Text(title).fontWeight(.semibold)
                            .foregroundStyle(palette.primaryText)
                    }
                    if let description = alert.Description, !description.isEmpty {
                        Text(description)
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .listRowBackground(palette.card)
            }
        }
    }

    private var mapSection: some View {
        Section {
            RouteMapView(
                stops: viewModel.stops,
                vehicles: viewModel.currentVehicles,
                polyline: viewModel.polyline,
                nearestStopID: nearestStop?.id,
                fitKey: "\(summary.id)|\(viewModel.direction)"
            ) { vehicle in
                selectedVehicle = vehicle
            }
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .listRowInsets(EdgeInsets())
            .listRowBackground(palette.background)
        } header: {
            HStack {
                Text("往\(viewModel.destinationName(for: viewModel.direction))")
                Spacer()
                if let updated = viewModel.lastUpdated {
                    Text("更新 \(updated.formatted(date: .omitted, time: .standard))")
                        .font(.caption2)
                }
            }
        }
    }

    private var stopsSection: some View {
        Section("站牌（\(viewModel.stops.count) 站）") {
            ForEach(viewModel.stops) { stop in
                stopRow(stop)
            }
        }
    }

    private func stopRow(_ stop: BusStop) -> some View {
        let eta = viewModel.eta(for: stop)
        let pin = CommutePin(
            routeName: summary.routeName,
            cityRaw: summary.cityRaw,
            direction: viewModel.direction,
            destination: viewModel.destinationName(for: viewModel.direction),
            stopUID: stop.StopUID,
            stopID: stop.StopID,
            stopName: stop.name
        )
        return HStack(spacing: 10) {
            Text("\(stop.sequence)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.secondaryText)
                .frame(width: 28, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(stop.name)
                        .foregroundStyle(palette.primaryText)
                    if stop.id == nearestStop?.id {
                        Text("最近")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }
                if stop.id == nearestStop?.id, let distance = nearestDistance {
                    Text("距離約 \(distanceText(distance))")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }
            }
            Spacer()
            Text(eta?.displayText ?? "—")
                .fontWeight(.semibold)
                .foregroundStyle(eta?.isArrivingSoon == true ? .red : palette.accent)
            Button {
                store.togglePin(pin)
            } label: {
                Image(systemName: store.isPinned(pin) ? "pin.fill" : "pin")
                    .foregroundStyle(store.isPinned(pin) ? palette.accent : palette.secondaryText)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(store.isPinned(pin) ? "取消釘選通勤卡片" : "釘選為通勤卡片")
        }
        .padding(.vertical, 2)
        .listRowBackground(palette.card)
    }

    // MARK: 最近站牌 / 末班車

    private var nearestStop: BusStop? {
        guard let location = locationManager.location else { return nil }
        return viewModel.stops
            .compactMap { stop -> (BusStop, CLLocationDistance)? in
                guard let coordinate = stop.coordinate else { return nil }
                let stopLocation = CLLocation(latitude: coordinate.latitude,
                                              longitude: coordinate.longitude)
                return (stop, location.distance(from: stopLocation))
            }
            .min { $0.1 < $1.1 }?.0
    }

    private var nearestDistance: CLLocationDistance? {
        guard let location = locationManager.location,
              let coordinate = nearestStop?.coordinate else { return nil }
        return location.distance(from: CLLocation(latitude: coordinate.latitude,
                                                  longitude: coordinate.longitude))
    }

    private func distanceText(_ meters: CLLocationDistance) -> String {
        meters < 1000 ? "\(Int(meters.rounded())) 公尺"
                      : String(format: "%.1f 公里", meters / 1000)
    }

    private var lastBusWarning: String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        let now = Date()
        let hour = calendar.component(.hour, from: now)
        let minute = calendar.component(.minute, from: now)
        let nowMinutes = hour * 60 + minute

        if let last = viewModel.lastBusByDirection[viewModel.direction] {
            let parts = last.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2 else { return nil }
            let diff = parts[0] * 60 + parts[1] - nowMinutes
            if diff >= 0 && diff <= 45 {
                return "末班車將至：往\(viewModel.destinationName(for: viewModel.direction))末班 \(last) 發車"
            }
            if diff < 0 && diff >= -180 {
                return "往\(viewModel.destinationName(for: viewModel.direction))末班車已於 \(last) 發車"
            }
            return nil
        }
        // 無班表資料時保守提醒（與網站一致，不顯示推測時間）
        if !viewModel.hasSchedule && hour >= 22 {
            return "接近末班時段，請留意末班車時間"
        }
        return nil
    }
}

struct VehicleDetailView: View {
    let vehicle: VehiclePosition
    let city: City

    @Environment(\.palette) private var palette
    @State private var info: VehicleInfo?

    var body: some View {
        NavigationStack {
            List {
                row("車牌", vehicle.plate)
                if let speed = vehicle.Speed {
                    row("速度", "\(Int(speed.rounded())) km/h")
                }
                if let gps = vehicle.GPSTime {
                    row("GPS 時間", gpsTimeText(gps))
                }
                if let lowFloor = info?.IsLowFloor {
                    row("低地板", lowFloor ? "是" : "否")
                }
                if let electric = info?.IsElectric, electric {
                    row("電動公車", "是")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("車輛資訊")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                info = try? await APIClient.shared.vehicleInfo(plate: vehicle.plate, city: city)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(palette.secondaryText)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(palette.primaryText)
        }
        .listRowBackground(palette.card)
    }

    private func gpsTimeText(_ iso: String) -> String {
        let parts = iso.split(separator: "T")
        guard parts.count == 2 else { return iso }
        return String(parts[1].prefix(8))
    }
}
