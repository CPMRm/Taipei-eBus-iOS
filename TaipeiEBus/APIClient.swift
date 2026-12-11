import Foundation
import CoreLocation

/// 透過既有 Cloudflare Worker proxy 呼叫 TDX。
/// Worker 目前只回 CORS header、不擋無 Origin 的請求，原生 App 不受 CORS 限制可直接呼叫；
/// 仍帶自訂 header 預留日後 Worker 端識別 / 放行 App 流量用。
struct APIClient {
    static let shared = APIClient()
    private let baseURL = "https://bus-api-tw.rmcpmstore.workers.dev/api/bus"

    enum APIError: LocalizedError {
        case badURL
        case http(Int)
        var errorDescription: String? {
            switch self {
            case .badURL: return "請求網址錯誤"
            case .http(let code): return "伺服器回應錯誤（HTTP \(code)），請稍後再試"
            }
        }
    }

    private func fetch<T: Decodable>(_ type: [T].Type, resource: String, city: City,
                                     filter: String?, spatial: String? = nil) async throws -> [T] {
        var urlString = "\(baseURL)/\(resource)/City/\(city.rawValue)?$format=JSON"
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        if let filter {
            let encoded = filter.addingPercentEncoding(withAllowedCharacters: allowed) ?? filter
            urlString += "&$filter=\(encoded)"
        }
        if let spatial {
            let encoded = spatial.addingPercentEncoding(withAllowedCharacters: allowed) ?? spatial
            urlString += "&$spatialFilter=\(encoded)"
        }
        guard let url = URL(string: urlString) else { throw APIError.badURL }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ios/1.2", forHTTPHeaderField: "X-TaipeiEBus-Client")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw APIError.http(http.statusCode)
        }
        return try JSONDecoder().decode([T].self, from: data)
    }

    private func exactFilter(_ routeName: String) -> String {
        "RouteName/Zh_tw eq '\(routeName.replacingOccurrences(of: "'", with: ""))'"
    }

    // MARK: 路線搜尋（精準優先，查無再 contains 模糊，與網站一致）

    func searchRoutes(keyword: String) async throws -> [RouteSummary] {
        let trimmed = keyword.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }

        async let taipeiExact = fetch([StopsOfRoute].self, resource: "DisplayStopOfRoute",
                                      city: .taipei, filter: exactFilter(trimmed))
        async let newTaipeiExact = fetch([StopsOfRoute].self, resource: "DisplayStopOfRoute",
                                         city: .newTaipei, filter: exactFilter(trimmed))
        var results = summarize(try await taipeiExact, city: .taipei)
            + summarize(try await newTaipeiExact, city: .newTaipei)

        if results.isEmpty {
            let fuzzy = "contains(RouteName/Zh_tw, '\(trimmed.replacingOccurrences(of: "'", with: ""))')"
            async let taipeiFuzzy = fetch([StopsOfRoute].self, resource: "DisplayStopOfRoute",
                                          city: .taipei, filter: fuzzy)
            async let newTaipeiFuzzy = fetch([StopsOfRoute].self, resource: "DisplayStopOfRoute",
                                             city: .newTaipei, filter: fuzzy)
            results = summarize(try await taipeiFuzzy, city: .taipei)
                + summarize(try await newTaipeiFuzzy, city: .newTaipei)
        }

        return results.sorted {
            if $0.routeName == trimmed && $1.routeName != trimmed { return true }
            if $1.routeName == trimmed && $0.routeName != trimmed { return false }
            return $0.routeName.localizedStandardCompare($1.routeName) == .orderedAscending
        }
    }

    /// 同一縣市同路線名合併成一筆，起訖站取 Direction 0 首末站（無 0 則取任一方向）
    private func summarize(_ entries: [StopsOfRoute], city: City) -> [RouteSummary] {
        var grouped: [String: [StopsOfRoute]] = [:]
        for entry in entries {
            guard let name = entry.RouteName?.text, !name.isEmpty else { continue }
            grouped[name, default: []].append(entry)
        }
        return grouped.map { name, group in
            let base = group.first { ($0.Direction ?? 0) == 0 } ?? group[0]
            let stops = (base.Stops ?? []).sorted { $0.sequence < $1.sequence }
            return RouteSummary(
                routeName: name,
                cityRaw: city.rawValue,
                departure: stops.first?.name ?? "",
                destination: stops.last?.name ?? ""
            )
        }
    }

    // MARK: 路線頁資料

    func stopsOfRoute(routeName: String, city: City) async throws -> [StopsOfRoute] {
        try await fetch([StopsOfRoute].self, resource: "DisplayStopOfRoute",
                        city: city, filter: exactFilter(routeName))
    }

    func eta(routeName: String, city: City) async throws -> [ETAEntry] {
        try await fetch([ETAEntry].self, resource: "EstimatedTimeOfArrival",
                        city: city, filter: exactFilter(routeName))
    }

    func vehicles(routeName: String, city: City) async throws -> [VehiclePosition] {
        try await fetch([VehiclePosition].self, resource: "RealTimeByFrequency",
                        city: city, filter: exactFilter(routeName))
    }

    func shapes(routeName: String, city: City) async throws -> [ShapeEntry] {
        try await fetch([ShapeEntry].self, resource: "Shape",
                        city: city, filter: exactFilter(routeName))
    }

    func alerts(city: City) async throws -> [AlertEntry] {
        // Alert 無路線欄位可篩，查全市公告後依 Scope 比對（與網站一致）
        try await fetch([AlertEntry].self, resource: "Alert", city: city, filter: nil)
    }

    func schedules(routeName: String, city: City) async throws -> [ScheduleEntry] {
        try await fetch([ScheduleEntry].self, resource: "Schedule",
                        city: city, filter: exactFilter(routeName))
    }

    // MARK: 附近站牌 / 站牌看板

    /// 附近站位：臺北＋新北都查、合併依距離排序。
    /// Worker 只允許 Station/Stop 帶 $spatialFilter=nearby(lat, lon, 半徑公尺)。
    /// 單一縣市失敗不擋另一邊；兩邊都失敗才丟錯。
    func nearbyStations(latitude: Double, longitude: Double,
                        radius: Int) async throws -> [NearbyStation] {
        let spatial = String(format: "nearby(%.6f, %.6f, %d)", latitude, longitude, radius)
        async let taipei = fetch([StationEntry].self, resource: "Station",
                                 city: .taipei, filter: nil, spatial: spatial)
        async let newTaipei = fetch([StationEntry].self, resource: "Station",
                                    city: .newTaipei, filter: nil, spatial: spatial)
        let taipeiResult = try? await taipei
        let newTaipeiResult = try? await newTaipei
        guard taipeiResult != nil || newTaipeiResult != nil else {
            throw APIError.http(502)
        }
        let origin = CLLocation(latitude: latitude, longitude: longitude)
        var merged: [NearbyStation] = []
        for (entries, city) in [(taipeiResult ?? [], City.taipei),
                                (newTaipeiResult ?? [], City.newTaipei)] {
            for entry in entries {
                guard let name = entry.StationName?.text, !name.isEmpty,
                      let coordinate = entry.StationPosition?.coordinate else { continue }
                let distance = origin.distance(
                    from: CLLocation(latitude: coordinate.latitude,
                                     longitude: coordinate.longitude))
                merged.append(NearbyStation(
                    stationID: entry.StationID ?? name,
                    name: name,
                    cityRaw: city.rawValue,
                    distance: distance,
                    stops: entry.Stops ?? []
                ))
            }
        }
        // 同站位去重（保留距離近的），依距離排序
        var seen = Set<String>()
        return merged
            .sorted { $0.distance < $1.distance }
            .filter { seen.insert($0.id).inserted }
    }

    /// 站牌看板：以站位的 StopID 逐一查 ETA（Worker 允許 StopID eq 篩選），
    /// 合併所有路線的到站資訊。單一 StopID 失敗就跳過。
    func etaForStation(_ station: NearbyStation) async -> [ETAEntry] {
        let stopIDs = Array(Set(station.stops.compactMap { $0.StopID })).prefix(30)
        return await withTaskGroup(of: [ETAEntry].self) { group in
            for stopID in stopIDs {
                group.addTask {
                    let filter = "StopID eq '\(stopID.replacingOccurrences(of: "'", with: ""))'"
                    return (try? await self.fetch([ETAEntry].self,
                                                  resource: "EstimatedTimeOfArrival",
                                                  city: station.city,
                                                  filter: filter)) ?? []
                }
            }
            var all: [ETAEntry] = []
            for await entries in group {
                all.append(contentsOf: entries)
            }
            return all
        }
    }

    func vehicleInfo(plate: String, city: City) async throws -> VehicleInfo? {
        let filter = "PlateNumb eq '\(plate.replacingOccurrences(of: "'", with: ""))'"
        let results = try await fetch([VehicleInfo].self, resource: "Vehicle",
                                      city: city, filter: filter)
        return results.first
    }
}
