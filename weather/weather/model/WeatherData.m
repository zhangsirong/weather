#import "WeatherData.h"
#import "MyData.h"
#import "ForecastPart.h"

NSTimeInterval const ZSRWeatherRefreshInterval = 600;

@implementation WeatherData

static NSNumber *number(id value) {
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
    return isfinite([value doubleValue]) ? value : nil;
}

static NSNumber *element(NSDictionary *daily, NSString *key, NSUInteger index) {
    NSArray *values = daily[key];
    return [values isKindOfClass:NSArray.class] && index < values.count ? number(values[index]) : nil;
}

static NSString *rounded(NSNumber *value) {
    return value ? @(lround(value.doubleValue)).stringValue : @"—";
}

static NSString *direction(NSNumber *degrees) {
    if (!degrees || degrees.doubleValue < 0 || degrees.doubleValue > 360) return @"";
    return @[@"北风",@"东北风",@"东风",@"东南风",@"南风",@"西南风",@"西风",@"西北风"][lround(degrees.doubleValue / 45) % 8];
}

static NSString *condition(NSNumber *code) {
    switch (code.integerValue) {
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

+ (NSString *)iconForCondition:(NSString *)condition {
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

+ (NSString *)summaryForData:(MyData *)data lastSuccess:(NSDate *)lastSuccess now:(NSDate *)now {
    if (!data.time) return @"暂无天气";
    BOOL expired = ![self isSameDay:data.time asDate:now];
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

+ (MyData *)parse:(id)json city:(NSString *)name {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *now = json[@"current"], *daily = json[@"daily"];
    if (![now isKindOfClass:NSDictionary.class] || ![daily isKindOfClass:NSDictionary.class]) return nil;
    NSArray *dates = daily[@"time"];
    if (![dates isKindOfClass:NSArray.class] || !dates.count || dates.count > 7 ||
        !number(now[@"temperature_2m"]) || !number(now[@"weather_code"]) || !number(now[@"time"])) return nil;

    MyData *data = [MyData new];
    data.city = name;
    data.time = [NSDate dateWithTimeIntervalSince1970:[now[@"time"] doubleValue]];
    data.conditions = condition(now[@"weather_code"]);
    data.wendu = rounded(now[@"temperature_2m"]);
    data.night = [number(now[@"is_day"]) isEqual:@0];
    data.feelsLike = rounded(number(now[@"apparent_temperature"]));
    data.humidity = rounded(number(now[@"relative_humidity_2m"]));
    NSString *wind = direction(number(now[@"wind_direction_10m"]));
    data.wind = [NSString stringWithFormat:@"%@ %@ km/h", wind, rounded(number(now[@"wind_speed_10m"]))];

    NSMutableArray *forecast = [NSMutableArray array];
    for (NSUInteger i = 0; i < dates.count; i++) {
        NSNumber *code = element(daily, @"weather_code", i);
        NSNumber *low = element(daily, @"temperature_2m_min", i);
        NSNumber *high = element(daily, @"temperature_2m_max", i);
        NSNumber *time = number(dates[i]);
        if (!code || !low || !high || !time || low.doubleValue > high.doubleValue ||
            (i && time.doubleValue <= [dates[i-1] doubleValue])) return nil;
        ForecastPart *day = [ForecastPart new];
        day.day = [NSDate dateWithTimeIntervalSince1970:time.doubleValue];
        day.type = condition(code);
        day.high = rounded(high);
        day.low = rounded(low);
        day.fengxiang = direction(element(daily, @"wind_direction_10m_dominant", i));
        day.fengli = rounded(element(daily, @"wind_speed_10m_max", i));
        NSNumber *rain = element(daily, @"precipitation_probability_max", i);
        if (rain) day.rain = [rounded(rain) stringByAppendingString:@"%"];
        [forecast addObject:day];
    }
    data.forecast = forecast;
    return data;
}
@end
