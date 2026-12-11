import Foundation
import CoreLocation

/// 收藏 / 最近查詢 / 通勤卡片的本機持久化（UserDefaults + Codable）
@MainActor
final class UserStore: ObservableObject {
    @Published var favorites: [RouteSummary] { didSet { save(favorites, key: "favorites") } }
    @Published var recents: [RouteSummary] { didSet { save(recents, key: "recents") } }
    @Published var pins: [CommutePin] { didSet { save(pins, key: "commutePins") } }

    init() {
        favorites = Self.load([RouteSummary].self, key: "favorites") ?? []
        recents = Self.load([RouteSummary].self, key: "recents") ?? []
        pins = Self.load([CommutePin].self, key: "commutePins") ?? []
    }

    func isFavorite(_ summary: RouteSummary) -> Bool {
        favorites.contains { $0.id == summary.id }
    }

    func toggleFavorite(_ summary: RouteSummary) {
        if isFavorite(summary) {
            favorites.removeAll { $0.id == summary.id }
        } else {
            favorites.insert(summary, at: 0)
        }
    }

    func recordRecent(_ summary: RouteSummary) {
        recents.removeAll { $0.id == summary.id }
        recents.insert(summary, at: 0)
        if recents.count > 5 { recents = Array(recents.prefix(5)) }
    }

    func isPinned(_ pin: CommutePin) -> Bool {
        pins.contains { $0.id == pin.id }
    }

    func togglePin(_ pin: CommutePin) {
        if isPinned(pin) {
            pins.removeAll { $0.id == pin.id }
        } else {
            pins.insert(pin, at: 0)
        }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

/// 使用者定位（最近站牌提示 / 地圖顯示）
@MainActor
final class LocationManager: NSObject, ObservableObject {
    @Published var location: CLLocation?
    @Published var authorized = false
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestIfNeeded() {
        authorizationStatus = manager.authorizationStatus
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            authorized = true
            manager.startUpdatingLocation()
        default:
            authorized = false
        }
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            authorizationStatus = manager.authorizationStatus
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                authorized = true
                manager.startUpdatingLocation()
            default:
                authorized = false
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            location = latest
        }
    }
}
