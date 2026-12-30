import Foundation
import WidgetKit

/// Keep I/O off the main thread and preserve the order of swipes and deletions.
@objc final class WidgetSync: NSObject {
    private static let queue = DispatchQueue(label: "weather.widget.selection", qos: .userInitiated)

    @objc static func clearSelection() {
        publish(nil, cache: nil)
    }

    @objc(publishArea:cacheURL:) static func publish(area: ZSRArea, cache: URL) {
        let city = WidgetCity(id: area.areaid, name: area.displayName,
                              latitude: area.latitude, longitude: area.longitude)
        publish(city, cache: cache)
    }

    private static func publish(_ city: WidgetCity?, cache: URL?) {
        queue.async {
            let data = cache.flatMap { try? Data(contentsOf: $0) }
            if WidgetStore.shared?.select(city, forecast: data, now: Date()) == true {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.kind)
            }
        }
    }
}
