import SwiftUI
import WidgetKit
import XCTest
import CryptoKit
@testable import weather

final class WidgetTests: XCTestCase {
    func testWeatherConfigurationUsesSignedTargets() throws {
        let app = Bundle.main
        let directory = try XCTUnwrap(app.builtInPlugInsURL)
        let widget = try XCTUnwrap(Bundle(url: directory.appendingPathComponent("WeatherWidgets.appex")))
        let appURL = try XCTUnwrap(app.url(forResource: "PigWeatherService", withExtension: "bin"))
        let widgetURL = try XCTUnwrap(widget.url(forResource: "PigWeatherService", withExtension: "bin"))
        let appData = try Data(contentsOf: appURL)
        let widgetData = try Data(contentsOf: widgetURL)
        if appData.isEmpty {
            // A clean public checkout can run offline simulator tests.
            XCTAssertTrue(widgetData.isEmpty)
            XCTAssertNil(ZSRQWeather.configured())
        } else {
            XCTAssertTrue(ZSRQWeather.configured() != nil)
            XCTAssertEqual(widgetData.count, appData.count)
            XCTAssertTrue(widgetData != appData)
        }
        XCTAssertNil(WeatherServiceVault.openMaterial(Data(repeating: 0, count: 32)))
    }

    func testWeatherConfigurationRejectsWrongBindingAndCorruption() throws {
        let key = SymmetricKey(size: .bits256)
        let material = key.withUnsafeBytes { Data($0) }
        let binding = Data("example.app|1.0|2".utf8)
        let value = Data("sample".utf8)
        let box = try AES.GCM.seal(value, using: key, authenticating: binding)
        var data = try XCTUnwrap(box.combined)
        XCTAssertEqual(WeatherServiceVault.decode(data, material: material, binding: binding), value)
        for other in ["example.widget|1.0|2", "example.app|1.1|2", "example.app|1.0|3"] {
            XCTAssertNil(WeatherServiceVault.decode(data, material: material, binding: Data(other.utf8)))
        }
        data[data.startIndex] ^= 1
        XCTAssertNil(WeatherServiceVault.decode(data, material: material, binding: binding))
        XCTAssertNil(WeatherServiceVault.decode(Data(), material: material, binding: binding))
    }

    // 2026-12-30 in Asia/Shanghai, regardless of the device's timezone.
    private let midnight = 1_798_560_000
    private var now: Date { Date(timeIntervalSince1970: Double(midnight + 13 * 3600 + 900)) }
    private let city = WidgetCity(id: "101280601", name: "深圳", latitude: 22.543, longitude: 114.058)
    private let other = WidgetCity(id: "101010100", name: "北京", latitude: 39.904, longitude: 116.407)
    private var store: WidgetStore!

    override func setUp() {
        super.setUp()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = WidgetStore(file: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
    }

    private func data(at time: Date, temperature: Int = 24, count: Int = 7,
                      hours: Int = 48, unit: String = "°C") throws -> Data {
        let current = ["time": Int(time.timeIntervalSince1970), "temperature_2m": temperature,
                       "weather_code": 0, "is_day": 0]
        let hourly = ["time": (0..<hours).map { midnight + 3600 * $0 },
                      "temperature_2m": Array(repeating: temperature, count: hours),
                      "weather_code": Array(repeating: 2, count: hours)]
        let daily = ["time": (0..<count).map { midnight + 86400 * $0 },
                     "temperature_2m_min": [14, 18, 20, 13, 16, 17, 18],
                     "temperature_2m_max": [25, 22, 26, 25, 26, 27, 28],
                     "weather_code": [0, 1, 65, 63, 0, 81, 1],
                     "precipitation_probability_max": [15, 0, 90, 50, 10, 95, 15]]
        return try JSONSerialization.data(withJSONObject: [
            "current": current, "daily": daily, "hourly": hourly,
            "current_units": ["temperature_2m": unit]
        ] as [String: Any])
    }

    func testNothingSelectedDoesNotRequestOrShowGalleryData() async {
        let schedule = await WeatherProvider(store: store).load(now: { self.now }) { _ in
            XCTFail("No city should mean no request")
            return Data()
        }
        XCTAssertEqual(schedule.entries.first?.state, .chooseCity)
        XCTAssertEqual(schedule.entries.first?.city, "")
        XCTAssertTrue(schedule.entries.first?.temperature.isEmpty == true)
    }

    func testSelectionChangeClearsWeatherAndRejectsLateCompletion() async throws {
        let payload = try data(at: now)
        store.select(city, forecast: nil, now: now)
        let result = await WeatherProvider(store: store).load(now: { self.now }) { record in
            XCTAssertEqual(record.city, self.city)
            XCTAssertEqual(record.city.area.latitude, 22.543, accuracy: 0.0001)
            XCTAssertEqual(record.city.area.longitude, 114.058, accuracy: 0.0001)
            self.store.select(self.other, forecast: nil, now: self.now)
            return payload
        }
        XCTAssertEqual(result.entries.first?.state, .waiting)
        XCTAssertEqual(result.entries.first?.city, "北京")
        XCTAssertNil(store.read()?.forecast)
        store.select(other, forecast: payload, now: now)
        store.select(city, forecast: nil, now: now)
        XCTAssertNil(store.read()?.forecast)
        XCTAssertTrue(store.select(nil, forecast: nil, now: now))
        XCTAssertNil(store.read())
    }

    func testStaleRenderCannotReplaceNewerAppSnapshot() throws {
        store.select(city, forecast: nil, now: now)
        let request = try XCTUnwrap(store.read())
        let app = try data(at: now)
        XCTAssertTrue(store.select(city, forecast: app, now: now))
        XCTAssertFalse(store.accept(try data(at: now, temperature: 0), for: request, now: now))
        XCTAssertEqual(store.read()?.forecast, app)
        XCTAssertFalse(store.select(city, forecast: nil, now: now))
        XCTAssertFalse(store.select(city, forecast: app, now: now))
    }

    func testInvalidOrBackwardsResponsesPreserveCache() throws {
        let payload = try data(at: now)
        store.select(city, forecast: payload, now: now)
        let request = try XCTUnwrap(store.read())
        for invalid in [Data(), Data(repeating: 0, count: 262145), try data(at: now, unit: "°F"),
                        try data(at: now.addingTimeInterval(-900)), try data(at: now.addingTimeInterval(1)),
                        try data(at: now, count: 1), try data(at: now, hours: 0)] {
            XCTAssertFalse(store.accept(invalid, for: request, now: now))
            XCTAssertFalse(store.select(city, forecast: invalid, now: now))
            XCTAssertEqual(store.read()?.forecast, payload)
        }
    }

    func testFreshDataStaysLocalAndExpiresWithoutANetworkCallback() async throws {
        store.select(city, forecast: try data(at: now), now: now)
        let result = await WeatherProvider(store: store).load(now: { self.now }) { _ in
            XCTFail("Fresh shared cache must suppress download")
            return Data()
        }
        XCTAssertEqual(result.refresh, now.addingTimeInterval(1800))
        XCTAssertEqual(result.entries.map(\.state), [.current, .current, .current, .expired])
        let entry = try XCTUnwrap(result.entries.first)
        XCTAssertEqual(entry.symbol, "moon.stars.fill")
        XCTAssertEqual(entry.temperature, "24°")
        XCTAssertEqual(entry.time, "13:15")
        XCTAssertEqual(entry.range, "14° – 25°")
        XCTAssertEqual(entry.hours.count, 6)
        XCTAssertEqual(entry.hours.first?.label, "14时")
        XCTAssertEqual(result.entries[1].hours.first?.label, "15时")
        XCTAssertEqual(entry.days.count, 4)
        XCTAssertEqual(entry.days.first?.rain, "0%")
        XCTAssertEqual(result.entries.last?.date, now.addingTimeInterval(7200))
        XCTAssertEqual(result.entries.last?.temperature, "")
    }

    func testOfflineRetryAndRecovery() async throws {
        let provider = WeatherProvider(store: store)
        let old = try data(at: now.addingTimeInterval(-1500))
        store.select(city, forecast: old, now: now)
        let cached = await provider.load(now: { self.now }) { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(cached.entries.first?.state, .cached)
        XCTAssertEqual(cached.entries.first?.message, "缓存 12:50")
        XCTAssertEqual(cached.refresh, now.addingTimeInterval(1200))
        let bad = await provider.load(now: { self.now }) { _ in Data("{}".utf8) }
        XCTAssertEqual(bad.entries.first?.state, .cached)
        XCTAssertEqual(store.read()?.forecast, old)
        let result = await provider.load(now: { self.now }) { _ in try self.data(at: self.now, temperature: 0) }
        XCTAssertEqual(result.entries.first?.temperature, "0°")
        XCTAssertEqual(result.entries.first?.state, .current)
        XCTAssertEqual(store.read()?.weather?.time, now)
    }

    func testBeijingMidnightInvalidatesPreviousDay() throws {
        let late = now.addingTimeInterval(10 * 3600)
        store.select(city, forecast: try data(at: late), now: late)
        let plan = WeatherSchedule(store.read(), now: late, offline: true)
        XCTAssertEqual(plan.entries.first?.hours.first?.label, "明0时")
        XCTAssertEqual(plan.entries.last?.date.timeIntervalSince1970, Double(midnight + 86400))
        XCTAssertEqual(plan.entries.last?.state, .expired)
        XCTAssertEqual(plan.entries.last?.days.count, 0)
    }

    func testUpgradeKeepsCityAndRejectsProviderMismatch() throws {
        let old = WidgetRecord(city: city, forecast: try data(at: now), schema: nil)
        try PropertyListEncoder().encode(old).write(to: store.file)
        XCTAssertEqual(store.read()?.city, city)
        XCTAssertNil(store.read()?.weather)
        XCTAssertTrue(store.read()?.needsRefresh(at: now) == true)
        XCTAssertTrue(store.select(city, forecast: nil, now: now))
        XCTAssertNil(store.read()?.forecast)
        XCTAssertEqual(store.read()?.schema, 2)
    }

    func testLegacyCacheAndDamagedFile() throws {
        try Data("invalid".utf8).write(to: store.file)
        XCTAssertNil(store.read())
        store.select(city, forecast: try data(at: now, count: 1, hours: 0), now: now)
        let entry = WidgetEntry.make(store.read(), at: now)
        XCTAssertEqual(entry.state, .current)
        XCTAssertTrue(entry.hours.isEmpty && entry.days.isEmpty)
        XCTAssertFalse(entry.advice.isEmpty)
        XCTAssertEqual(WidgetEntry.make(store.read(), at: now.addingTimeInterval(-1)).state, .waiting)
    }

    @MainActor func testWidgetRendering() throws {
        store.select(city, forecast: try data(at: now, temperature: -26), now: now)
        var cold = WidgetEntry.make(store.read(), at: now, offline: true)
        cold.city = "鄂温克族自治旗"
        cold.range = "-31° – -18°"
        cold.advice = "气温低，外出注意保暖"
        for index in cold.days.indices {
            cold.days[index].low -= 45
            cold.days[index].high -= 45
        }
        let current = WidgetEntry.sample(now)
        let expired = WidgetEntry.make(store.read(), at: now.addingTimeInterval(7200))
        let cases: [(String, WidgetFamily, CGFloat, CGFloat, WidgetEntry)] = [
            ("Small", .systemSmall, 158, 158, current), ("Medium", .systemMedium, 338, 158, current),
            ("Large", .systemLarge, 338, 354, current), ("Inline", .accessoryInline, 210, 24, current),
            ("Circle", .accessoryCircular, 65, 65, current), ("Rectangle", .accessoryRectangular, 158, 72, current),
            ("Cold", .systemSmall, 141, 141, cold), ("Cached", .systemMedium, 292, 141, cold),
            ("Compact", .systemLarge, 292, 311, cold), ("LockCached", .accessoryRectangular, 150, 66, cold),
            ("Empty", .systemSmall, 141, 141, WidgetEntry.make(nil, at: now)),
            ("Expired", .systemSmall, 141, 141, expired)
        ]
        for (name, family, width, height, entry) in cases {
            let view = WeatherFace(entry: entry, family: family)
                .frame(width: width, height: height)
                .background {
                    if height > 100 { WeatherSky(entry: entry) } else { Color.black }
                }
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size, CGSize(width: width, height: height))
            let shot = XCTAttachment(image: image)
            shot.name = "Widget" + name
            shot.lifetime = .keepAlways
            add(shot)
        }
    }
}
