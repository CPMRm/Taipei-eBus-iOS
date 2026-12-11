import SwiftUI
import MapKit

struct RouteMapView: View {
    let stops: [BusStop]
    let vehicles: [VehiclePosition]
    let polyline: [CLLocationCoordinate2D]
    let nearestStopID: String?
    /// 點站牌列選取的站，標記放大變色並顯示站名標籤
    var selectedStopID: String? = nil
    /// 初次載入／方向切換時變化，觸發 fit 全路線
    let fitKey: String
    /// 「顯示全路線」按鈕計數，變化時重新 fit
    var fitRequest: Int = 0
    /// 點站牌列要放大置中的座標與計數
    var focusCoordinate: CLLocationCoordinate2D? = nil
    var focusRequest: Int = 0
    var onVehicleTap: (VehiclePosition) -> Void
    /// 點地圖站牌標記選取該站（與點站牌列雙向連動）
    var onStopTap: ((BusStop) -> Void)? = nil

    @Environment(\.palette) private var palette
    @State private var camera: MapCameraPosition = .automatic
    /// 地圖夠近（span 緯度差 < 0.02）時顯示每個站名標籤；
    /// 只在跨越門檻時改變狀態，避免 camera 每幀變化都重建標記
    @State private var showStopLabels = false

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()

            if polyline.count > 1 {
                // 白色描邊墊底，品牌藍主線在上，深淺地圖都清楚
                MapPolyline(coordinates: polyline)
                    .stroke(Color.white.opacity(0.85), lineWidth: 7)
                MapPolyline(coordinates: polyline)
                    .stroke(palette.accentDeep, lineWidth: 4.5)
            }

            ForEach(stops) { stop in
                if let coordinate = stop.coordinate {
                    Annotation(stop.name, coordinate: coordinate) {
                        stopMarker(stop)
                    }
                    .annotationTitles(.hidden)
                }
            }

            ForEach(vehicles) { vehicle in
                if let coordinate = vehicle.coordinate {
                    Annotation(vehicle.plate, coordinate: coordinate) {
                        Button {
                            onVehicleTap(vehicle)
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "bus.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(8)
                                    .background(palette.brandGradient)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(.white, lineWidth: 2.2))
                                    .shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 2)
                                Text(vehicle.plate)
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.68))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("車輛 \(vehicle.plate)，點按查看資訊")
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        // 平面地圖關閉 3D 建築、排除 POI，站牌標記才看得清楚
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll,
                            showsTraffic: false))
        .onMapCameraChange(frequency: .continuous) { context in
            let shouldShow = context.region.span.latitudeDelta < 0.02
            if shouldShow != showStopLabels {
                showStopLabels = shouldShow
            }
        }
        .overlay {
            // OLED 純黑模式降低地圖亮度；濃度降低避免蓋住站名標籤，不擋互動
            if palette.isOLED {
                Color.black.opacity(0.20)
                    .allowsHitTesting(false)
            }
        }
        .task(id: fitKey) {
            // 初次載入與方向切換才 fit；15 秒資料更新不碰 camera
            fitCamera(animated: false)
        }
        .task(id: fitRequest) {
            guard fitRequest > 0 else { return }
            fitCamera(animated: true)
        }
        .task(id: focusRequest) {
            guard focusRequest > 0, let focusCoordinate else { return }
            focusCamera(on: focusCoordinate)
        }
    }

    @ViewBuilder
    private func stopMarker(_ stop: BusStop) -> some View {
        let isSelected = stop.id == selectedStopID
        let isNearest = stop.id == nearestStopID
        let isEndpoint = stop.id == stops.first?.id || stop.id == stops.last?.id
        // 全景只顯示起訖站＋最近站＋選取站；放大到 span < 0.02 後每站都顯示
        let showsLabel = isSelected || isNearest || isEndpoint || showStopLabels
        Button {
            onStopTap?(stop)
        } label: {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(Color(hex: 0x2563EB).opacity(0.30))
                        .frame(width: 36, height: 36)
                }
                Circle()
                    .fill(isSelected ? Color(hex: 0x2563EB)
                          : (isNearest ? Color(hex: 0xEA580C) : Color.white))
                    .frame(width: isSelected ? 19 : (isNearest ? 16 : 10),
                           height: isSelected ? 19 : (isNearest ? 16 : 10))
                    .overlay(
                        Circle().stroke(isSelected || isNearest ? Color.white : palette.accentDeep,
                                        lineWidth: isSelected ? 3 : 2)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 3, x: 0, y: 1)
            }
            .frame(width: 34, height: 34)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if showsLabel {
                    Text(stop.name)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            isSelected ? Color(hex: 0x2563EB)
                                : (isNearest ? Color(hex: 0xEA580C)
                                   : Color.black.opacity(0.68))
                        )
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                        .offset(y: isSelected ? -24 : -20)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.22), value: isSelected)
        .accessibilityLabel("站牌 \(stop.name)，點按選取")
    }

    /// 平滑放大置中到選取站牌，約 500m 範圍（span 0.005 度）
    private func focusCamera(on coordinate: CLLocationCoordinate2D) {
        withAnimation(.easeInOut(duration: 0.65)) {
            camera = .region(MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
            ))
        }
    }

    private func fitCamera(animated: Bool) {
        let coords = stops.compactMap { $0.coordinate }
        guard let first = coords.first else { return }
        var minLat = first.latitude, maxLat = first.latitude
        var minLon = first.longitude, maxLon = first.longitude
        for coord in coords {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLon = min(minLon, coord.longitude)
            maxLon = max(maxLon, coord.longitude)
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.25, 0.01),
            longitudeDelta: max((maxLon - minLon) * 1.25, 0.01)
        )
        let region = MKCoordinateRegion(center: center, span: span)
        if animated {
            withAnimation(.easeInOut(duration: 0.65)) {
                camera = .region(region)
            }
        } else {
            camera = .region(region)
        }
    }
}
