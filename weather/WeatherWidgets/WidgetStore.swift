import Foundation

/// The only location in the shared file is a selected city's public reference point.
struct WidgetCity: Codable, Equatable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double

    var valid: Bool {
        !id.isEmpty && !name.isEmpty && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    var area: ZSRArea {
        let area = ZSRArea()
        area.latitude = latitude
        area.longitude = longitude
        area.areaid = id
        area.namecn = name
        return area
    }

    func parse(_ bytes: Data?) -> MyData? {
        guard let bytes, bytes.count <= 256 * 1024,
              let json = try? JSONSerialization.jsonObject(with: bytes) else { return nil }
        if let document = json as? [String: Any], document["source"] != nil,
           document["cityID"] as? String != id { return nil }
        return WeatherData.parse(json, city: name)
    }
}

struct WidgetRecord: Codable, Equatable {
    let city: WidgetCity
    var forecast: Data?
    // A v1 record retains the selected city but cannot supply a QWeather snapshot.
    var schema: Int? = 2
    var weather: MyData? { schema == 2 ? city.parse(forecast) : nil }

    func needsRefresh(at date: Date) -> Bool {
        guard let time = weather?.time else { return true }
        return WeatherData.stale(time, now: date) || date.timeIntervalSince(time) >= 20 * 60
    }
}

struct WidgetStore {
    static let kind = "PigWeather"
    static let shared: WidgetStore? = {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WeatherGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        return WidgetStore(file: root.appendingPathComponent("widget-v1.plist"))
    }()

    let file: URL

    // An atomic replacement binds the city to its weather even for unlocked readers.
    func read() -> WidgetRecord? {
        guard let bytes = try? Data(contentsOf: file),
              let record = try? PropertyListDecoder().decode(WidgetRecord.self, from: bytes),
              record.city.valid else { return nil }
        return record
    }

    // Serialize read/modify/write across the host and every widget instance.
    @discardableResult
    private func edit(_ change: (WidgetRecord?) -> WidgetRecord?) -> Bool {
        var changed = false
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordinationError) { url in
            let old = read()
            let next = change(old)
            guard next != old else { return }
            do {
                if let next {
                    let bytes = try PropertyListEncoder().encode(next)
                    try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    var location = url
                    var flags = URLResourceValues()
                    flags.isExcludedFromBackup = true
                    try? location.setResourceValues(flags)
                } else {
                    try FileManager.default.removeItem(at: url)
                }
                changed = true
            } catch {
                NSLog("Widget snapshot write failed (%ld)", (error as NSError).code)
            }
        }
        return changed
    }

    /// Only the host may select a city, including a city that has no cache yet.
    @discardableResult
    func select(_ city: WidgetCity?, forecast: Data?, now: Date) -> Bool {
        edit { old in
            guard let city, city.valid else { return nil }
            let same = old?.city == city
            let previous = same ? old?.weather : nil
            guard let new = city.parse(forecast), new.time <= now else {
                return same && old?.schema == 2 ? old : WidgetRecord(city: city, forecast: nil)
            }
            if let previous, previous.time <= now {
                if new.time < previous.time { return old }
                if !WeatherData.stale(new.time, now: now),
                   WeatherData.rejection(new, previous: previous, now: now) != nil { return old }
            }
            return WidgetRecord(city: city, forecast: forecast)
        }
    }

    /// Reject late completions, including a change away from the original city.
    @discardableResult
    func accept(_ bytes: Data, for request: WidgetRecord, now: Date) -> Bool {
        guard let new = request.city.parse(bytes),
              WeatherData.rejection(new, previous: request.weather, now: now) == nil else { return false }
        return edit { current in
            guard current == request else { return current }
            return WidgetRecord(city: request.city, forecast: bytes)
        }
    }
}
