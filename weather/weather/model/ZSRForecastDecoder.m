#import "ZSRForecastDecoder.h"
#import "WeatherData.h"

@implementation ZSRForecastDecoder

static NSDictionary *dict(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSNumber *number(id value) {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
        isfinite([value doubleValue]) ? value : nil;
}

static NSNumber *measure(id field, NSString *unit) {
    return [dict(field)[@"unit"] isEqual:unit] ? number(field[@"value"]) : nil;
}

static NSNumber *speed(NSDictionary *row) {
    NSNumber *mps = measure(dict(row[@"wind"])[@"speed"], @"m/s");
    return mps && mps.doubleValue >= 0 && mps.doubleValue <= 138 ? @(round(mps.doubleValue * 36) / 10) : nil;
}

static NSNumber *percent(id fraction) {
    NSNumber *n = number(fraction);
    return n && n.doubleValue >= 0 && n.doubleValue <= 1 ? @(lround(n.doubleValue * 100)) : nil;
}

static NSString *summary(NSDictionary *row) {
    NSString *text = dict(row[@"condition"])[@"text"];
    return [text isKindOfClass:NSString.class] && text.length && text.length <= 32 ? text : nil;
}

+ (NSDate *)date:(id)value {
    if (![value isKindOfClass:NSString.class] || [value length] > 32) return nil;
    static NSISO8601DateFormatter *iso;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ iso = [NSISO8601DateFormatter new]; });
    // v1 omits seconds. Keep the provider's explicit zone even if the phone is abroad.
    if ([value length] >= 17 && [value characterAtIndex:16] != ':') {
        value = [value stringByReplacingCharactersInRange:NSMakeRange(16,0) withString:@":00"];
    }
    return [iso dateFromString:value];
}

+ (NSArray<NSString *> *)attributions:(NSDictionary *)response {
    id rows = dict(dict(response)[@"metadata"])[@"attributions"];
    if (!rows) return @[];
    if (![rows isKindOfClass:NSArray.class]) return nil;
    for (id item in rows) if (![item isKindOfClass:NSString.class]) return nil;
    return rows;
}

static NSNumber *seconds(id time) {
    NSDate *d = [ZSRForecastDecoder date:time];
    return d ? @(d.timeIntervalSince1970) : nil;
}

static NSNumber *isDaytime(NSDate *date, NSDictionary *days) {
    for (NSDictionary *astro in days.allValues) {
        NSDate *start = astro[@"start"];
        if (![WeatherData isSameDay:date asDate:start]) continue;
        NSDate *rise = astro[@"rise"], *set = astro[@"set"];
        if (rise && set && [rise compare:set] == NSOrderedAscending)
            return @([date compare:rise] != NSOrderedAscending && [date compare:set] == NSOrderedAscending);
    }
    NSInteger hour = [[WeatherData localTime:date format:@"H"] integerValue];
    return @(hour >= 6 && hour < 18);
}

static NSDictionary *conditions(NSDictionary *row, NSDate *date, NSDictionary *sun) {
    NSDictionary *rain = dict(row[@"precipitation"]);
    NSNumber *amount = measure(rain[@"amount"],@"mm");
    if (row[@"validTime"]) {
        NSNumber *intensity = measure(rain[@"intensity"],@"mm/h");
        if (intensity) amount = intensity;
    }
    return @{@"time":@(date.timeIntervalSince1970), @"weather_code":summary(row) ?: NSNull.null,
             @"temperature_2m":measure(row[@"temperature"], @"°C") ?: NSNull.null,
             @"apparent_temperature":measure(row[@"feelsLike"], @"°C") ?: NSNull.null,
             @"relative_humidity_2m":percent(row[@"humidity"]) ?: NSNull.null,
             @"wind_speed_10m":speed(row) ?: NSNull.null,
             @"wind_direction_10m":number(dict(dict(row[@"wind"])[@"direction"])[@"degree"]) ?: NSNull.null,
             @"uv_index":number(row[@"uvIndex"]) ?: NSNull.null,
             @"precipitation":amount ?: NSNull.null,
             @"precipitation_probability":percent(rain[@"probability"]) ?: NSNull.null,
             @"is_day":isDaytime(date,sun).integerValue ? @1 : @0};
}

static void append(NSMutableDictionary *series, NSDictionary *row) {
    for (NSString *key in row) {
        if (!series[key]) series[key] = [NSMutableArray array];
        [series[key] addObject:row[key]];
    }
}

+ (NSDictionary *)snapshot:(NSDictionary *)parts {
    NSDictionary *observation = dict(parts[@"current"]);
    NSDate *observed = [self date:observation[@"validTime"]];
    NSArray *days = dict(parts[@"daily"])[@"days"], *hours = dict(parts[@"hourly"])[@"hours"];
    if (!observed || ![days isKindOfClass:NSArray.class] || days.count != 7 ||
        ![hours isKindOfClass:NSArray.class] || hours.count < 24 || hours.count > 48) return nil;
    NSMutableOrderedSet *sources = [NSMutableOrderedSet orderedSet];
    for (NSString *part in @[@"current",@"daily",@"hourly"]) {
        NSArray *items = [self attributions:parts[part]];
        if (!items) return nil;
        [sources addObjectsFromArray:items];
    }
    NSMutableDictionary *daily = [NSMutableDictionary dictionary], *hourly = [NSMutableDictionary dictionary];
    NSMutableDictionary *sun = [NSMutableDictionary dictionary];
    for (id item in days) {
        NSDictionary *row = dict(item), *day = dict(row[@"daytime"]), *night = dict(row[@"nighttime"]);
        NSDictionary *astro = dict(row[@"astro"]);
        NSDate *start = [self date:row[@"forecastStartTime"]];
        if (!start || !summary(day)) return nil;
        NSDate *rise = [self date:astro[@"sunrise"]], *set = [self date:astro[@"sunset"]];
        if (rise && set && [WeatherData isSameDay:rise asDate:start] && [WeatherData isSameDay:set asDate:start])
            sun[start] = @{@"rise":rise, @"set":set, @"start":start};
        NSNumber *a = percent(dict(day[@"precipitation"])[@"probability"]);
        NSNumber *b = percent(dict(night[@"precipitation"])[@"probability"]);
        NSNumber *light = speed(day), *dark = speed(night);
        NSDictionary *wind = dark.doubleValue > light.doubleValue ? night : day;
        append(daily, @{@"time":@(start.timeIntervalSince1970), @"weather_code":summary(day),
                        @"temperature_2m_min":measure(row[@"temperatureMin"],@"°C") ?: NSNull.null,
                        @"temperature_2m_max":measure(row[@"temperatureMax"],@"°C") ?: NSNull.null,
                        @"sunrise":seconds(astro[@"sunrise"]) ?: NSNull.null,
                        @"sunset":seconds(astro[@"sunset"]) ?: NSNull.null,
                        @"wind_speed_10m_max":light && dark ? speed(wind) : NSNull.null,
                        @"wind_direction_10m_dominant":number(dict(dict(wind[@"wind"])[@"direction"])[@"degree"]) ?: NSNull.null,
                        @"uv_index_max":number(row[@"uvIndexMax"]) ?: NSNull.null,
                        @"precipitation_probability_max":a && b ? @(MAX(a.integerValue,b.integerValue)) : NSNull.null});
    }
    NSDate *last = nil;
    for (id item in hours) {
        NSDictionary *row = dict(item);
        NSDate *date = [self date:row[@"forecastTime"]];
        if (!date || !summary(row) || !measure(row[@"temperature"],@"°C") ||
            (last && [date timeIntervalSinceDate:last] != 3600)) return nil;
        append(hourly, conditions(row,date,sun));
        last = date;
    }
    return @{@"current":conditions(observation,observed,sun), @"daily":daily, @"hourly":hourly,
             @"attributions":sources.array};
}
@end
