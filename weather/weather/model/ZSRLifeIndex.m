#import "ZSRLifeIndex.h"
#import "WeatherData.h"
#import "MyData.h"
#import "ForecastPart.h"

@implementation ZSRLifeIndex

+ (instancetype)index:(NSString *)title symbol:(NSString *)symbol value:(NSString *)value detail:(NSString *)detail {
    ZSRLifeIndex *index = [self new];
    index->_title = title.copy;
    index->_symbolName = symbol.copy;
    index->_value = value.copy ?: @"暂无";
    index->_detail = detail.copy;
    return index;
}

+ (instancetype)clothing:(NSNumber *)feelsLike {
    if (!feelsLike) {
        return [self index:@"穿衣" symbol:@"tshirt.fill" value:nil detail:@"缺少近期体感温度，请刷新天气。"];
    }
    double degrees = feelsLike.doubleValue;
    NSString *outfit = degrees < 5 ? @"厚外套" : degrees < 15 ? @"夹克" :
                       degrees < 22 ? @"薄外套" : degrees < 28 ? @"短袖" : @"轻薄短袖";
    NSString *detail = [NSString stringWithFormat:@"当前体感 %.1f°C，可考虑穿%@，按个人体感增减衣物。", degrees, outfit];
    return [self index:@"穿衣" symbol:@"tshirt.fill" value:outfit detail:detail];
}

+ (instancetype)umbrella:(NSNumber *)rain {
    if (!rain) {
        return [self index:@"带伞" symbol:@"umbrella.fill" value:nil detail:@"缺少今天的降水概率，请刷新天气。"];
    }
    NSString *value = rain.doubleValue >= 60 ? @"建议带伞" : rain.doubleValue >= 30 ? @"可备伞" : @"降水概率低";
    NSString *tip = rain.doubleValue >= 60 ? @"出门建议带伞或雨衣" :
                    rain.doubleValue >= 30 ? @"外出时间较长可备一把伞" : @"降水可能性较小，出门前可再看逐时预报";
    NSString *detail = [NSString stringWithFormat:@"今天最高降水概率 %@%%，%@。", rain, tip];
    return [self index:@"带伞" symbol:@"umbrella.fill" value:value detail:detail];
}

+ (instancetype)ultraviolet:(NSNumber *)peak {
    if (!peak) {
        return [self index:@"紫外线" symbol:@"sun.max.fill" value:nil detail:@"缺少今天的紫外线预报，请刷新天气。"];
    }
    long uv = lround(peak.doubleValue);
    NSString *level = uv < 3 ? @"低" : uv < 6 ? @"中等" : uv < 8 ? @"高" : uv < 11 ? @"很高" : @"极高";
    NSString *detail = [NSString stringWithFormat:@"今天紫外线指数预计最高为 %ld，强度%@。全天峰值与当前强度可能不同。", uv, level];
    return [self index:@"紫外线" symbol:@"sun.max.fill" value:level detail:detail];
}

+ (instancetype)drying:(ForecastPart *)day {
    if (!day.rainProbability || !day.maxWind) {
        return [self index:@"晾晒" symbol:@"wind" value:nil detail:@"判断晾晒条件需要今天的降水概率和风速，请刷新天气。"];
    }
    double rain = day.rainProbability.doubleValue, wind = day.maxWind.doubleValue;
    NSString *value = (rain >= 60 || wind >= 30) ? @"室内晾晒" :
                      (rain >= 30 || wind >= 20) ? @"留意收衣" : @"适宜晾晒";
    NSString *detail = [NSString stringWithFormat:@"今天最高降水概率 %@%%，最大风速 %@ km/h。%@。", day.rainProbability, day.maxWind, value];
    return [self index:@"晾晒" symbol:@"wind" value:value detail:detail];
}

+ (NSArray<ZSRLifeIndex *> *)indicesForData:(MyData *)data now:(NSDate *)now {
    // Do not use yesterday's cached forecast after Beijing midnight, even when
    // that response contains a row for today. The UI can show it as a forecast.
    BOOL today = [WeatherData isSameDay:data.time asDate:now] && [data.time compare:now] != NSOrderedDescending;
    ForecastPart *day = today ? [WeatherData dayForData:data now:now] : nil;
    BOOL recent = today && [now timeIntervalSinceDate:data.time] < 2 * 3600;
    ZSRLifeIndex *umbrella = [self umbrella:day.rainProbability];
    ZSRLifeIndex *drying = [self drying:day];
    if (recent && data.hasPrecipitation) {
        NSString *weather = [NSString stringWithFormat:@"当前天气为%@，",data.conditions];
        umbrella = [self index:@"带伞" symbol:@"umbrella.fill" value:[data.conditions containsString:@"雪"] ? @"注意防雪" : @"建议带伞"
                        detail:[weather stringByAppendingString:@"外出可备雨具。此项优先参考当前天气，逐时降水概率可能不同。"]];
        drying = [self index:@"晾晒" symbol:@"wind" value:@"室内晾晒"
                      detail:[weather stringByAppendingString:@"暂不适合室外晾晒。"]];
    }
    return @[[self clothing:recent ? data.currentFeelsLike : nil], umbrella, [self ultraviolet:day.uvMax], drying];
}
@end
