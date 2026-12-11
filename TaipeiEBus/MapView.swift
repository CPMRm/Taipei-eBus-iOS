import SwiftUI
import MapKit

struct RouteMapView: View {
    let stops: [BusStop]
    let vehicles: [VehiclePosition]
    let polyline: [CLLocationCoordinate2D]
    let nearestStopID: String?
    let fitKey: String
    var onVehicleTap: (VehiclePosition) -> Void

    @Environment(\.palette) private var palette
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()

            if polyline.count > 1 {
                MapPolyline(coordinates: polyline)
                    .stroke(palette.accent, lineWidth: 4)
            }

            ForEach(stops) { stop in
                if let coordinate = stop.coordinate {
                    Annotation(stop.name, coordinate: coordinate) {
                        Circle()
                            .fill(stop.id == nearestStopID ? Color.orange : Color.white)
                            .frame(width: stop.id == nearestStopID ? 16 : 10,
                                   height: stop.id == nearestStopID ? 16 : 10)
                            .overlay(Circle().stroke(palette.accent, lineWidth: 2))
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
                            VStack(spacing: 1) {
                                Image(systemName: "bus.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(7)
                                    .background(palette.accent)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(.white, lineWidth: 2))
                                Text(vehicle.plate)
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 4)
                                    .background(.black.opacity(0.65))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .overlay {
            // OLED 純黑模式降低地圖亮度；不擋標記互動
            if palette.isOLED {
                Color.black.opacity(0.38)
                    .allowsHitTesting(false)
            }
        }
        .task(id: fitKey) {
            fitCamera()
        }
    }

    private func fitCamera() {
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
        camera = .region(MKCoordinateRegion(center: center, span: span))
    }
}
