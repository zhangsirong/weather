#import "WeatherData.h"
#import "ZSRForecastDecoder.h"
#import "MyData.h"
#import "ForecastPart.h"

NSTimeInterval const ZSRWeatherRefreshInterval = 600;
NSTimeInterval const ZSRObservationLifetime = 2 * 3600;

@implementation WeatherData

static NSNumber *number(id value) {
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
    return isfinite([value doubleValue]) ? value : nil;
}

static NSNumber *element(NSDictionary *series, NSString *key, NSUInteger index) {
    NSArray *values = series[key];
    return [values isKindOfClass:NSArray.class] && index < values.count ? number(values[index]) : nil;
}

static NSNumber *inRange(NSNumber *value, double minimum, double maximum) {
    return value && value.doubleValue >= minimum && value.doubleValue <= maximum ? value : nil;
}

static NSString *rounded(NSNumber *value) {
    return value ? @(lround(value.doubleValue)).stringValue : @"—";
}

static NSString *direction(NSNumber *degrees) {
    if (!degrees || degrees.doubleValue < 0 || degrees.doubleValue > 360) return @"";
    return @[@"北风",@"东北风",@"东风",@"东南风",@"南风",@"西南风",@"西风",@"西北风"][lround(degrees.doubleValue / 45) % 8];
}

// The app model accepts a localized condition or an older WMO symbol.
static NSString *condition(id code) {
    if ([code isKindOfClass:NSString.class]) return [code length] ? code : nil;
    if (!inRange(number(code), 0, 99) || [code doubleValue] != [code integerValue]) return nil;
    switch ([code integerValue]) {
        case 0: return @"晴";
        case 1: return @"少云";
        case 2: return @"多云";
        case 3: return @"阴";
        case 45: case 48: return @"雾";
        case 51: case 53: case 55: return @"毛毛雨";
        case 56: case 57: case 66: case 67: return @"冻雨";
        case 61: return @"小雨";
        case 63: return @"中雨";
        case 65: return @"大雨";
        case 71: case 77: return @"小雪";
        case 73: return @"中雪";
        case 75: return @"大雪";
        case 80: case 81: case 82: return @"阵雨";
        case 85: case 86: return @"阵雪";
        case 95: return @"雷雨";
        case 96: case 99: return @"雷暴伴冰雹";
        default: return @"未知";
    }
}

static NSString *seriesCondition(NSDictionary *series, NSUInteger index) {
    NSArray *values = series[@"weather_code"];
    return [values isKindOfClass:NSArray.class] && index < values.count ? condition(values[index]) : nil;
}

static BOOL precipitation(NSString *label) {
    return [label containsString:@"雨"] || [label containsString:@"雪"] || [label containsString:@"冰雹"];
}

+ (NSString *)symbolCondition:(NSString *)label {
    if ([label containsString:@"雹"]) return @"雷暴伴冰雹";
    if ([label containsString:@"雷"]) return @"雷雨";
    if ([label containsString:@"雨夹雪"] || [label containsString:@"冻雨"]) return @"冻雨";
    if ([label containsString:@"暴雪"]) return @"大雪";
    if ([label containsString:@"暴雨"]) return @"大雨";
    if ([label containsString:@"雾"] || [label containsString:@"霾"] || [label containsString:@"沙"] || [label containsString:@"尘"]) return @"雾";
    if ([label containsString:@"云"] && ![label isEqual:@"少云"]) return @"多云";
    if ([label containsString:@"雪"] && ![@[@"小雪",@"中雪",@"大雪",@"阵雪"] containsObject:label]) return @"阵雪";
    if ([label containsString:@"雨"] && ![@[@"毛毛雨",@"小雨",@"中雨",@"大雨",@"阵雨"] containsObject:label]) return @"阵雨";
    return label;
}

+ (NSString *)iconForCondition:(NSString *)condition {
    condition = [self symbolCondition:condition];
    return @{@"晴":@"sunny", @"少云":@"cloudy1", @"多云":@"cloudy3", @"阴":@"overcast", @"雾":@"fog",
             @"毛毛雨":@"light_rain", @"冻雨":@"sleet", @"小雨":@"light_rain", @"中雨":@"shower2",
             @"大雨":@"shower3", @"小雪":@"snow1", @"中雪":@"snow2", @"大雪":@"snow3",
             @"阵雨":@"shower1", @"阵雪":@"snow4", @"雷雨":@"tstorm1", @"雷暴伴冰雹":@"hail"}[condition];
}

// The forecast, today's label and the rollover timer share one clock, even abroad.
+ (NSCalendar *)weatherCalendar {
    static NSCalendar *calendar;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        calendar.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    });
    return calendar;
}

+ (BOOL)isSameDay:(NSDate *)date asDate:(NSDate *)reference {
    return date && reference && [self.weatherCalendar isDate:date inSameDayAsDate:reference];
}

+ (ForecastPart *)dayForData:(MyData *)data now:(NSDate *)now {
    for (ForecastPart *day in data.forecast) {
        if ([self isSameDay:day.day asDate:now]) return day;
    }
    return nil;
}

+ (NSArray<ZSRHourlyForecast *> *)hoursForData:(MyData *)data now:(NSDate *)now {
    if (!data.hours.count || !now) return @[];
    NSDate *start = nil;
    if (![self.weatherCalendar rangeOfUnit:NSCalendarUnitHour startDate:&start interval:NULL forDate:now]) return @[];
    // Show the next 24 forecast points in the selected city’s time zone.
    NSMutableArray *window = [NSMutableArray arrayWithCapacity:24];
    for (ZSRHourlyForecast *hour in data.hours) {
        NSTimeInterval offset = [hour.time timeIntervalSinceDate:start];
        if (offset > 24 * 3600) break;
        if (offset > 0) [window addObject:hour];
    }
    return window.copy;
}

+ (NSDate *)nextMidnightAfter:(NSDate *)date {
    NSCalendar *calendar = self.weatherCalendar;
    return [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:[calendar startOfDayForDate:date] options:0];
}

+ (NSString *)forecastLabelForDate:(NSDate *)date now:(NSDate *)now {
    return [self isSameDay:date asDate:now] ? @"今天" : [self localTime:date format:@"M/d E"];
}

+ (BOOL)shouldRefreshSince:(NSDate *)lastSuccess now:(NSDate *)now {
    if (![self isSameDay:lastSuccess asDate:now]) return YES;
    NSTimeInterval age = [now timeIntervalSinceDate:lastSuccess];
    return age < 0 || age >= ZSRWeatherRefreshInterval;
}

+ (BOOL)isObservationStale:(NSDate *)time now:(NSDate *)now {
    if (![self isSameDay:time asDate:now]) return YES;
    NSTimeInterval age = [now timeIntervalSinceDate:time];
    return age < 0 || age >= ZSRObservationLifetime;
}

+ (NSString *)rejectionForWeather:(MyData *)weather previous:(MyData *)previous now:(NSDate *)now {
    if ([WeatherData isObservationStale:weather.time now:now]) return @"天气数据未更新";
    // A future-dated cache must not block recovery after a clock correction.
    if (!previous || [previous.time compare:now] == NSOrderedDescending) return nil;
    if ([weather.time compare:previous.time] == NSOrderedAscending) return @"天气数据未更新";
    // Compare the remaining forecast, not the number of days/hours originally downloaded.
    if ([weather.forecast.lastObject.day compare:previous.forecast.lastObject.day] == NSOrderedAscending ||
        [WeatherData hoursForData:weather now:now].count < [WeatherData hoursForData:previous now:now].count)
        return @"天气数据不完整，请重试";
    return nil;
}

+ (NSString *)summaryForData:(MyData *)data lastSuccess:(NSDate *)lastSuccess now:(NSDate *)now {
    if (!data.time) return @"暂无天气";
    BOOL expired = [self isObservationStale:data.time now:now];
    NSString *state = expired ? @" · 缓存已过期" : ([self shouldRefreshSince:lastSuccess now:now] ? @" · 缓存" : @"");
    NSString *time = [self localTime:data.time format:expired ? @"M/d HH:mm" : @"HH:mm"];
    return [NSString stringWithFormat:@"%@° · 北京时间 %@%@", data.wendu, time, state];
}

+ (NSString *)localTime:(NSDate *)date format:(NSString *)format {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    formatter.timeZone = self.weatherCalendar.timeZone;
    formatter.dateFormat = format;
    return [formatter stringFromDate:date];
}

// The hourly section is optional, including in caches written before 1.2.0.
// Index all arrays with the original timestamp index, even after skipping a bad slot.
+ (NSArray<ZSRHourlyForecast *> *)parseHourly:(NSDictionary *)hourly units:(NSDictionary *)units {
    if (![hourly isKindOfClass:NSDictionary.class]) return @[];
    NSArray *times = hourly[@"time"];
    if (![times isKindOfClass:NSArray.class] || times.count > 7 * 24) return @[];
    // A bad optional unit should not take the temperature curve down with it.
    BOOL windOK = [self units:units match:@{@"wind_speed_10m":@"km/h"}];
    BOOL rainOK = [self units:units match:@{@"precipitation":@"mm"}];
    BOOL feelsOK = [self units:units match:@{@"apparent_temperature":@"°C"}];
    BOOL uvOK = [self units:units match:@{@"uv_index":@""}];
    NSMutableDictionary<NSNumber *, ZSRHourlyForecast *> *byTime = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < times.count; i++) {
        NSNumber *time = number(times[i]);
        NSNumber *temperature = inRange(element(hourly, @"temperature_2m", i), -100, 100);
        NSString *label = seriesCondition(hourly,i);
        if (!time || fmod(time.doubleValue, 3600) != 0 || byTime[time] ||
            !temperature || !label) continue;
        ZSRHourlyForecast *hour = [ZSRHourlyForecast new];
        hour.time = [NSDate dateWithTimeIntervalSince1970:time.doubleValue];
        hour.temperature = rounded(temperature);
        hour.conditions = label;
        hour.hasPrecipitation = precipitation(label);
        if (windOK) hour.windSpeed = inRange(element(hourly, @"wind_speed_10m", i), 0, 500);
        if (rainOK) hour.precipitation = inRange(element(hourly, @"precipitation", i), 0, 500);
        if (feelsOK) hour.feelsLike = inRange(element(hourly, @"apparent_temperature", i), -150, 150);
        if (uvOK) hour.uvIndex = inRange(element(hourly, @"uv_index", i), 0, 50);
        hour.night = [element(hourly, @"is_day", i) isEqual:@0];
        hour.rainProbability = inRange(element(hourly, @"precipitation_probability", i), 0, 100);
        byTime[time] = hour;
    }
    return [byTime.allValues sortedArrayUsingComparator:^NSComparisonResult(ZSRHourlyForecast *a, ZSRHourlyForecast *b) {
        return [a.time compare:b.time];
    }];
}

+ (NSDate *)solarTime:(NSNumber *)seconds forDay:(NSDate *)day {
    if (!seconds || fabs(seconds.doubleValue - day.timeIntervalSince1970) >= 86400) return nil;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:seconds.doubleValue];
    return [self isSameDay:date asDate:day] ? date : nil;
}

// Older caches can omit unit metadata. Never label a different unit as the one requested.
+ (BOOL)units:(NSDictionary *)units match:(NSDictionary<NSString *, NSString *> *)expected {
    if (!units) return YES;
    if (![units isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *key in expected) {
        if (units[key] && ![units[key] isEqual:expected[key]]) return NO;
    }
    return YES;
}

+ (MyData *)parse:(id)json city:(NSString *)name {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    BOOL qweather = [json[@"source"] isEqual:@"qweather.v1"];
    NSNumber *received = qweather ? number(json[@"currentAt"]) : nil;
    if (qweather) json = [ZSRForecastDecoder snapshot:json];
    NSDictionary *now = json[@"current"], *daily = json[@"daily"];
    if (![now isKindOfClass:NSDictionary.class] || ![daily isKindOfClass:NSDictionary.class]) return nil;
    if (![self units:json[@"current_units"] match:@{@"time":@"unixtime", @"temperature_2m":@"°C",
             @"apparent_temperature":@"°C", @"relative_humidity_2m":@"%", @"wind_speed_10m":@"km/h",
             @"wind_direction_10m":@"°"}] ||
        ![self units:json[@"daily_units"] match:@{@"time":@"unixtime", @"temperature_2m_min":@"°C",
             @"temperature_2m_max":@"°C", @"wind_speed_10m_max":@"km/h", @"wind_direction_10m_dominant":@"°",
             @"precipitation_probability_max":@"%", @"sunrise":@"unixtime", @"sunset":@"unixtime"}]) return nil;
    NSArray *dates = daily[@"time"];
    NSNumber *timestamp = inRange(number(now[@"time"]), 1, 253402300799.0);
    NSNumber *temperature = inRange(number(now[@"temperature_2m"]), -100, 100);
    NSString *label = condition(now[@"weather_code"]);
    if (![dates isKindOfClass:NSArray.class] || !dates.count || dates.count > 7 ||
        !temperature || !label || !timestamp) return nil;

    MyData *data = [MyData new];
    data.city = name;
    data.time = [NSDate dateWithTimeIntervalSince1970:timestamp.doubleValue];
    data.attributions = qweather ? json[@"attributions"] : @[];
    data.conditions = label;
    data.hasPrecipitation = precipitation(label) || number(now[@"precipitation"]).doubleValue > 0;
    data.wendu = rounded(temperature);
    data.night = [number(now[@"is_day"]) isEqual:@0];
    data.currentFeelsLike = inRange(number(now[@"apparent_temperature"]), -150, 150);
    data.feelsLike = rounded(data.currentFeelsLike);
    data.humidity = rounded(inRange(number(now[@"relative_humidity_2m"]), 0, 100));
    NSString *wind = direction(number(now[@"wind_direction_10m"]));
    data.currentWindSpeed = inRange(number(now[@"wind_speed_10m"]), 0, 500);
    data.wind = [NSString stringWithFormat:@"%@ %@ km/h", wind, rounded(data.currentWindSpeed)];
    BOOL hourlyUnits = [self units:json[@"hourly_units"] match:@{@"time":@"unixtime",
        @"temperature_2m":@"°C", @"precipitation_probability":@"%"}];
    data.hours = hourlyUnits ? [self parseHourly:json[@"hourly"] units:json[@"hourly_units"]] : @[];

    NSMutableArray *forecast = [NSMutableArray array];
    NSDate *expectedDay = [self.weatherCalendar startOfDayForDate:data.time];
    for (NSUInteger i = 0; i < dates.count; i++) {
        NSString *dayLabel = seriesCondition(daily,i);
        NSNumber *low = inRange(element(daily, @"temperature_2m_min", i), -100, 100);
        NSNumber *high = inRange(element(daily, @"temperature_2m_max", i), -100, 100);
        NSNumber *time = number(dates[i]);
        if (!dayLabel || !low || !high || !time || low.doubleValue > high.doubleValue ||
            time.doubleValue != expectedDay.timeIntervalSince1970) return nil;
        ForecastPart *day = [ForecastPart new];
        day.day = expectedDay;
        expectedDay = [self nextMidnightAfter:expectedDay];
        day.type = dayLabel;
        day.high = rounded(high);
        day.low = rounded(low);
        day.fengxiang = direction(element(daily, @"wind_direction_10m_dominant", i));
        day.maxWind = inRange(element(daily, @"wind_speed_10m_max", i), 0, 500);
        day.fengli = rounded(day.maxWind);
        day.rainProbability = inRange(element(daily, @"precipitation_probability_max", i), 0, 100);
        if (day.rainProbability) day.rain = [rounded(day.rainProbability) stringByAppendingString:@"%"];
        day.uvMax = inRange(element(daily, @"uv_index_max", i), 0, 50);
        day.sunrise = [self solarTime:element(daily, @"sunrise", i) forDay:day.day];
        day.sunset = [self solarTime:element(daily, @"sunset", i) forDay:day.day];
        if (day.sunrise && day.sunset && [day.sunrise compare:day.sunset] != NSOrderedAscending) {
            day.sunrise = day.sunset = nil;
        }
        [forecast addObject:day];
    }
    if (qweather && data.hours.count != [json[@"hourly"][@"time"] count]) return nil;
    if (qweather && received) {
        if (!inRange(received, 1, 253402300799.0)) return nil;
        NSDate *requested = [NSDate dateWithTimeIntervalSince1970:received.doubleValue];
        if ([self hoursForData:data now:requested].count != 24) return nil;
    }
    data.forecast = forecast;
    return data;
}
@end
