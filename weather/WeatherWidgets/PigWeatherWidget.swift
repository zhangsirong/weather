import WidgetKit
import SwiftUI

@main
struct PigWeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.kind, provider: WeatherProvider()) { entry in
            WidgetContent(entry: entry)
        }
        .configurationDisplayName("小猪天气")
        .description("跟随 App 当前城市，轻点查看详细预报。北京时间 · Open-Meteo")
        .supportedFamilies(families)
        .contentMarginsDisabled()
    }

    private var families: [WidgetFamily] {
        var list: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
        if #available(iOS 16.0, *) {
            list += [.accessoryCircular, .accessoryRectangular, .accessoryInline]
        }
        return list
    }
}
