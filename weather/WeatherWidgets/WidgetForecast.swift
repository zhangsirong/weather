import Foundation
import WidgetKit

struct WidgetEntry: TimelineEntry {
    enum State { case chooseCity, waiting, current, cached, expired }
    struct Hour {
        var label: String
        var symbol: String
        var temperature: String
    }
    struct Day {
        var label: String
        var symbol: String
        var rain: String
        var low: Int
        var high: Int
    }

    var date: Date
    var state: State
    var city = ""
    var temperature = ""
    var condition = ""
    var symbol = "cloud.sun.fill"
    var time = ""
    var range = ""
    var advice = ""
    var night = false
    var attributions: [String] = []
    var hours: [Hour] = []
    var days: [Day] = []

    var usable: Bool { state == .current || state == .cached }
    var message: String {
        switch state {
        case .chooseCity: return "打开小猪天气选城"
        case .waiting: return "打开 App 更新天气"
        case .expired: return "预报已过期"
        case .cached: return "缓存 " + time
        case .current: return time
        }
    }

    static func icon(_ condition: String, night: Bool = false) -> String {
        switch WeatherData.symbol(condition) ?? condition {
        case "晴": return night ? "moon.stars.fill" : "sun.max.fill"
        case "多云", "少云": return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case "阴": return "cloud.fill"
        case "雾": return "cloud.fog.fill"
        case "小雪", "中雪", "大雪", "阵雪": return "cloud.snow.fill"
        case "冻雨": return "cloud.sleet.fill"
        case "雷雨", "雷暴伴冰雹": return "cloud.bolt.rain.fill"
        case "毛毛雨": return "cloud.drizzle.fill"
        case "大雨": return "cloud.heavyrain.fill"
        case "小雨", "中雨", "阵雨": return "cloud.rain.fill"
        default: return "questionmark.circle"
        }
    }

    static func make(_ record: WidgetRecord?, at date: Date, offline: Bool = false) -> Self {
        guard let record else { return Self(date: date, state: .chooseCity) }
        var entry = Self(date: date, state: .waiting, city: record.city.name)
        guard let weather = record.weather, let observed = weather.time, observed <= date else { return entry }
        if WeatherData.stale(observed, now: date) {
            entry.state = .expired
            entry.time = WeatherData.localTime(observed, format: "M/d HH:mm")
            return entry
        }
        entry.state = offline ? .cached : .current
        entry.time = WeatherData.localTime(observed, format: "HH:mm")
        entry.temperature = weather.wendu + "°"
        entry.condition = weather.conditions
        entry.attributions = weather.attributions ?? []
        entry.night = weather.night
        entry.symbol = icon(weather.conditions, night: weather.night)
        if let today = WeatherData.day(weather, now: date), let low = today.low, let high = today.high {
            entry.range = "\(low)° – \(high)°"
        }
        entry.advice = ZSRLifeIndex.outing(for: weather, now: date).value
        let forecasts = WeatherData.hours(weather, now: date) ?? []
        entry.hours = forecasts.prefix(6).map { hour in
            let label = WeatherData.localTime(hour.time, format: "H") ?? ""
            return Hour(label: label == "0" ? "明0时" : label + "时",
                        symbol: icon(hour.conditions, night: hour.night),
                        temperature: hour.temperature + "°")
        }
        entry.days = weather.forecast.dropFirst().prefix(4).compactMap { day in
            guard let low = Int(day.low), let high = Int(day.high) else { return nil }
            return Day(label: WeatherData.localTime(day.day, format: "M/d E"),
                       symbol: icon(day.type), rain: day.rain ?? "—", low: low, high: high)
        }
        return entry
    }

    // Gallery only. Live widgets must never silently fall back to a sample city.
    static func sample(_ date: Date) -> Self {
        Self(date: date, state: .current, city: "深圳", temperature: "24°", condition: "多云",
             time: "09:30", range: "19° – 26°", advice: "未来 3 小时降水概率较低",
             hours: [24,25,25,26,25,24].enumerated().map {
                 Hour(label: "\($0.offset + 10)时", symbol: $0.offset < 2 ? "cloud.sun.fill" : "sun.max.fill",
                      temperature: "\($0.element)°")
             },
             days: ["明天","后天","周四","周五"].enumerated().map {
                 Day(label: $0.element, symbol: $0.offset == 2 ? "cloud.rain.fill" : "cloud.sun.fill",
                     rain: ["10%","20%","60%","15%"][$0.offset], low: [20,19,16,18][$0.offset],
                     high: [27,26,23,25][$0.offset])
             })
    }
}

struct WeatherSchedule {
    let entries: [WidgetEntry]
    let refresh: Date

    init(_ record: WidgetRecord?, now: Date, offline: Bool) {
        var dates = [now]
        var next = now.addingTimeInterval(record == nil ? 6 * 3600 : (offline ? 1200 : 1800))
        if let observed = record?.weather?.time, !WeatherData.stale(observed, now: now) {
            let expiry = min(observed.addingTimeInterval(ZSRObservationLifetime), WeatherData.midnight(after: now))
            // Advance hourly labels even if WidgetKit defers the next network refresh.
            var hour = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
            while hour < expiry {
                dates.append(hour)
                hour = hour.addingTimeInterval(3600)
            }
            dates.append(expiry)
            next = min(next, expiry)
        }
        entries = dates.map { WidgetEntry.make(record, at: $0, offline: offline) }
        refresh = next
    }
}

struct WeatherProvider: TimelineProvider {
    var store: WidgetStore? = .shared

    func placeholder(in context: Context) -> WidgetEntry { .sample(Date()) }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        completion(context.isPreview ? .sample(Date()) : .make(store?.read(), at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        Task {
            let schedule = await load()
            completion(Timeline(entries: schedule.entries, policy: .after(schedule.refresh)))
        }
    }

    func load(now: () -> Date = Date.init,
              fetch: (WidgetRecord) async throws -> Data = WeatherProvider.download) async -> WeatherSchedule {
        let before = store?.read()
        var failed = false
        if let store, let before, before.needsRefresh(at: now()) {
            do {
                let bytes = try await fetch(before)
                let changed = store.accept(bytes, for: before, now: now())
                failed = !changed && bytes != before.forecast
            } catch {
                failed = true
            }
        }
        let latest = store?.read()
        return WeatherSchedule(latest, now: now(), offline: failed && latest == before)
    }

    static func download(_ record: WidgetRecord) async throws -> Data {
        try await WidgetDownloads.shared.fetch(record)
    }
}

// Different widget sizes often request a new timeline together.
private actor WidgetDownloads {
    static let shared = WidgetDownloads()
    private var active: [String: Task<Data, Error>] = [:]

    func fetch(_ record: WidgetRecord) async throws -> Data {
        let id = record.city.id
        if let task = active[id] { return try await task.value }
        let task = Task<Data, Error> {
            try await withCheckedThrowingContinuation { continuation in
                _ = ZSRQWeather.download(record.city.area, previous: record.schema == 2 ? record.forecast : nil) {
                    data, status, error in
                    if let data, status == 200 {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: error ?? URLError(.badServerResponse))
                    }
                }
            }
        }
        active[id] = task
        defer { active[id] = nil }
        return try await task.value
    }
}
