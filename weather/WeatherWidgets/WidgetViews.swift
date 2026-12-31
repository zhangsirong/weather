import SwiftUI
import WidgetKit

struct WidgetContent: View {
    let entry: WidgetEntry
    @Environment(\.widgetFamily) private var family

    @ViewBuilder var body: some View {
        if #available(iOS 17.0, *) {
            WeatherFace(entry: entry, family: family)
                .containerBackground(for: .widget) { WeatherSky(entry: entry) }
        } else if family == .systemSmall || family == .systemMedium || family == .systemLarge {
            WeatherFace(entry: entry, family: family).background(WeatherSky(entry: entry))
        } else {
            WeatherFace(entry: entry, family: family)
        }
    }
}

struct WeatherSky: View {
    let entry: WidgetEntry

    var body: some View {
        let palette: [Color] = entry.night
            ? [Color(red: 0.22, green: 0.25, blue: 0.50), Color(red: 0.06, green: 0.10, blue: 0.23)]
            : [Color(red: 0.12, green: 0.44, blue: 0.70), Color(red: 0.06, green: 0.18, blue: 0.37)]
        LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .topTrailing) {
                RadialGradient(colors: [.white.opacity(0.15), .clear], center: .topTrailing,
                               startRadius: 0, endRadius: 160)
            }
    }
}

struct WeatherFace: View {
    let entry: WidgetEntry
    let family: WidgetFamily

    @ViewBuilder var body: some View {
        if #available(iOS 16.0, *), family == .accessoryInline {
            if entry.usable {
                Label("\(entry.city) \(entry.temperature) \(entry.condition)\(entry.state == .cached ? " · 缓存" : "") · 和风天气",
                      systemImage: entry.symbol).privacySensitive()
            } else {
                Label(entry.message, systemImage: "cloud")
            }
        } else if #available(iOS 16.0, *), family == .accessoryCircular {
            circle
        } else if #available(iOS 16.0, *), family == .accessoryRectangular {
            rectangle
        } else {
            HomeForecast(entry: entry, small: family == .systemSmall, large: family == .systemLarge)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var circle: some View {
        VStack(spacing: 0) {
            Image(systemName: entry.usable ? entry.symbol : "cloud")
                .font(.system(size: 15, weight: .semibold))
            if entry.usable {
                Text(entry.temperature).font(.system(size: 19, weight: .semibold, design: .rounded))
                Text(entry.state == .cached ? "缓存 · 和风天气" : "和风天气")
                    .font(.system(size: 10, weight: .medium)).privacySensitive()
            } else {
                Text(entry.state == .chooseCity ? "选城" : "更新").font(.caption.bold())
            }
        }
        .accessibilityLabel(entry.usable ? "\(entry.city) \(entry.temperature) \(entry.message) · 和风天气" : entry.message)
        .frame(maxWidth: 49).lineLimit(1).minimumScaleFactor(0.55)
        .accessibilityElement(children: .combine)
    }

    private var rectangle: some View {
        VStack(alignment: .leading, spacing: 1) {
            if entry.usable {
                HStack(spacing: 4) {
                    Text(entry.city).bold().privacySensitive()
                    Spacer(minLength: 2)
                    Text(entry.message).opacity(0.85)
                }
                HStack(spacing: 5) {
                    Image(systemName: entry.symbol)
                    Text(entry.temperature).font(.system(size: 21, weight: .bold, design: .rounded))
                    Text(entry.condition).font(.system(size: 14, weight: .medium))
                }
                Text(entry.range + " · 和风天气").opacity(0.9)
            } else {
                Text(entry.city.isEmpty ? "小猪天气" : entry.city).bold().privacySensitive()
                Text(entry.message)
                if entry.state == .expired { Text("打开 App 更新天气") }
            }
        }
        .font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct HomeForecast: View {
    let entry: WidgetEntry
    let small: Bool
    let large: Bool

    var body: some View {
        GeometryReader { geo in
            let short = geo.size.height < 158
            let inset: CGFloat = short ? 11 : 14
            VStack(alignment: .leading, spacing: 0) {
                if entry.usable {
                    if small {
                        compact(short)
                    } else {
                        overview(short)
                        if large { daily }
                    }
                } else {
                    empty
                }
            }
            .padding(.horizontal, inset)
            .padding(.vertical, short ? 9 : 12)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
    }

    private var city: some View {
        HStack(spacing: 4) {
            Image(systemName: "mappin.and.ellipse").font(.system(size: 12, weight: .semibold))
            Text(entry.city.isEmpty ? "小猪天气" : entry.city)
                .font(.system(size: 16, weight: .semibold)).privacySensitive()
        }
    }

    private var stamp: some View {
        HStack(spacing: 3) {
            if entry.state == .cached {
                Image(systemName: "clock.arrow.circlepath").accessibilityLabel("缓存")
            }
            Text(entry.time).monospacedDigit()
        }
        .font(.system(size: 11, weight: .medium)).opacity(0.88)
        .accessibilityLabel("北京时间 " + entry.message)
    }

    private func glyph(_ name: String, size: CGFloat) -> some View {
        Image(systemName: name)
            .symbolRenderingMode(.multicolor)
            .font(.system(size: size, weight: .regular))
            .frame(width: size * 1.3, height: size * 1.1)
    }

    @ViewBuilder private var credit: some View {
        if let item = entry.attributions.first, let url = URL(string: item), url.scheme == "https",
           url.host == "developer.qweather.com", !small {
            Link("和风天气 ↗", destination: url)
        } else {
            Text("和风天气")
        }
    }

    private func compact(_ short: Bool) -> some View {
        let longName = entry.city.count > (short ? 3 : 4)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                city
                Spacer(minLength: 0)
                if !longName { stamp }
            }
            Spacer(minLength: 2)
            HStack(spacing: 0) {
                Text(entry.temperature).font(.system(size: short ? 38 : 45, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
                glyph(entry.symbol, size: short ? 28 : 32)
            }
            Spacer(minLength: 2)
            HStack(spacing: 2) {
                Text(entry.condition).font(.system(size: 15, weight: .semibold))
                if longName {
                    Spacer(minLength: 0)
                    stamp
                }
            }
            Text(entry.range).font(.system(size: 14, weight: .medium, design: .rounded))
                .padding(.top, 2)
            Spacer(minLength: 3)
            HStack(spacing: 4) {
                if entry.state == .cached { Text("缓存").bold() }
                Spacer(minLength: 0)
                credit
            }.font(.system(size: 10)).opacity(0.8)
        }
    }

    private func overview(_ short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                city
                Spacer(minLength: 2)
                if entry.state == .cached { Text("缓存").font(.system(size: 11)) }
                stamp
                credit.font(.system(size: 10)).opacity(0.8)
            }
            Spacer(minLength: 2)
            HStack(spacing: 7) {
                glyph(entry.symbol, size: short ? 26 : 30)
                Text(entry.temperature).font(.system(size: short ? 32 : 38, weight: .medium, design: .rounded))
                Text(entry.condition).font(.system(size: 15, weight: .medium))
                Spacer(minLength: 2)
                Text(entry.range).font(.system(size: 15, weight: .medium, design: .rounded))
            }
            Spacer(minLength: 3)
            if !entry.hours.isEmpty {
                HStack(spacing: 0) {
                    ForEach(Array(entry.hours.enumerated()), id: \.offset) { _, hour in
                        VStack(spacing: short ? 2 : 3) {
                            Text(hour.label).font(.system(size: 11)).opacity(0.88)
                            glyph(hour.symbol, size: short ? 15 : 17)
                            Text(hour.temperature).font(.system(size: 14, weight: .semibold, design: .rounded))
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, short ? 4 : 6)
                .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
            } else {
                Text(entry.advice).font(.system(size: 14, weight: .medium))
                Spacer(minLength: 0)
            }
        }.frame(height: large ? 138 : nil)
    }

    private var daily: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !entry.hours.isEmpty {
                Label(entry.advice, systemImage: "figure.walk")
                    .font(.system(size: 13, weight: .medium)).padding(.vertical, 9)
            }
            let minimum = entry.days.map(\.low).min() ?? 0
            let maximum = entry.days.map(\.high).max() ?? 0
            if entry.days.isEmpty {
                Spacer()
                Label("打开 App 刷新多日预报", systemImage: "arrow.clockwise")
                    .font(.system(size: 14, weight: .medium))
                Spacer()
            }
            ForEach(Array(entry.days.enumerated()), id: \.offset) { _, day in
                HStack(spacing: 5) {
                    Text(day.label).frame(width: 80, alignment: .leading)
                    glyph(day.symbol, size: 17)
                    Text(day.rain).font(.system(size: 12)).opacity(0.9).frame(width: 35)
                        .accessibilityLabel(day.rain == "—" ? "暂无降水概率" : "降水概率" + day.rain)
                    Text("\(day.low)°").frame(width: 35, alignment: .trailing)
                    GeometryReader { geo in
                        let span = CGFloat(maximum - minimum)
                        let step = max(0, geo.size.width - 5) / max(1, span)
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(LinearGradient(colors: [.cyan, .yellow], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 5 + CGFloat(day.high - day.low) * step)
                            .offset(x: span > 0 ? CGFloat(day.low - minimum) * step : (geo.size.width - 5) / 2)
                    }.frame(height: 5).accessibilityHidden(true)
                    Text("\(day.high)°").frame(width: 35, alignment: .leading)
                }
                .font(.system(size: 13, weight: .medium))
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            city
            Spacer(minLength: 0)
            Image(systemName: entry.state == .expired ? "clock.arrow.circlepath" : "cloud.sun.fill")
                .font(.system(size: 26)).symbolRenderingMode(.multicolor)
            Text(entry.message).font(.system(size: 15, weight: .semibold))
            if entry.state == .expired {
                Text("上次 " + entry.time).font(.system(size: 11))
            }
            Text(entry.state == .chooseCity ? "轻点添加城市" : "轻点查看天气")
                .font(.system(size: 12)).opacity(0.85)
        }
    }
}
