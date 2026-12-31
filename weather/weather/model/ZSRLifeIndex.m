#import "ZSRLifeIndex.h"
#import "WeatherData.h"
#import "MyData.h"
#import "ForecastPart.h"

// A 13:40–16:40 trip overlaps four precipitation/UV intervals, but only
// three instantaneous forecasts (14:00, 15:00, 16:00). Do not shift holes.
@interface ZSRAdviceWindow : NSObject
@property (strong) ZSRHourlyForecast *peakRain, *wetHour;
@property (strong) NSNumber *peakWind, *peakUV, *lowestFeelsLike;
@property BOOL rainComplete, windComplete, uvComplete;
@end

@implementation ZSRAdviceWindow
- (instancetype)initWithData:(MyData *)data now:(NSDate *)now until:(NSDate *)end {
    if (!(self = [super init])) return nil;
    NSInteger startHour = floor(now.timeIntervalSince1970 / 3600);
    NSInteger intervals = ceil(end.timeIntervalSince1970 / 3600) - startHour;
    NSInteger samples = floor(end.timeIntervalSince1970 / 3600) - startHour;
    NSInteger rain = 0, wind = 0, uv = 0;
    _peakWind = data.currentWindSpeed;
    _lowestFeelsLike = data.currentFeelsLike;
    for (ZSRHourlyForecast *h in [WeatherData hoursForData:data now:now]) {
        if ([h.time timeIntervalSinceDate:end] >= 3600) break;
        if (h.rainProbability) {
            rain++;
            if (!_peakRain || h.rainProbability.doubleValue > _peakRain.rainProbability.doubleValue) _peakRain = h;
        }
        if (!_wetHour && (h.hasPrecipitation || h.precipitation.doubleValue > 0)) _wetHour = h;
        if (h.uvIndex) {
            uv++;
            if (!_peakUV || h.uvIndex.doubleValue > _peakUV.doubleValue) _peakUV = h.uvIndex;
        }
        if ([h.time compare:end] == NSOrderedDescending) continue;
        if (h.windSpeed) {
            wind++;
            if (!_peakWind || h.windSpeed.doubleValue > _peakWind.doubleValue) _peakWind = h.windSpeed;
        }
        if (h.feelsLike && h.feelsLike.doubleValue < _lowestFeelsLike.doubleValue) _lowestFeelsLike = h.feelsLike;
    }
    _rainComplete = intervals > 0 && rain == intervals;
    _uvComplete = intervals > 0 && uv == intervals;
    _windComplete = data.currentWindSpeed && wind == samples;
    return self;
}
@end

@implementation ZSRLifeIndex

+ (instancetype)index:(NSString *)title symbol:(NSString *)symbol value:(NSString *)value detail:(NSString *)detail {
    ZSRLifeIndex *index = [self new];
    index->_title = title.copy;
    index->_symbolName = symbol.copy;
    index->_value = value.copy ?: @"暂无";
    index->_detail = detail.copy;
    return index;
}

+ (instancetype)clothing:(MyData *)data window:(ZSRAdviceWindow *)window {
    if (!data.currentFeelsLike)
        return [self index:@"穿衣" symbol:@"tshirt.fill" value:nil detail:@"缺少近期体感温度，请刷新天气。"];
    double degrees = window.lowestFeelsLike.doubleValue;
    NSString *outfit = degrees < 5 ? @"厚外套" : degrees < 15 ? @"夹克" :
                       degrees < 22 ? @"薄外套" : degrees < 28 ? @"短袖" : @"轻薄短袖";
    NSMutableString *detail = [NSMutableString stringWithFormat:@"当前体感 %.1f°C", data.currentFeelsLike.doubleValue];
    if (degrees < data.currentFeelsLike.doubleValue)
        [detail appendFormat:@"，未来 3 小时体感可能降至 %.1f°C", degrees];
    if (window.peakWind.doubleValue >= 20) {
        if (degrees >= 5 && degrees < 22) outfit = @"防风外套";
        [detail appendFormat:@"，当前及未来 3 小时已知风速最高 %@ km/h，注意防风", window.peakWind];
    }
    [detail appendFormat:@"。可考虑穿%@。", outfit];
    return [self index:@"穿衣" symbol:@"tshirt.fill" value:outfit detail:detail];
}

static NSString *period(ZSRHourlyForecast *hour, NSDate *now) {
    NSDate *start = [hour.time dateByAddingTimeInterval:-3600];
    NSInteger h = [WeatherData localTime:start format:@"H"].integerValue;
    return [NSString stringWithFormat:@"%@%ld–%ld 时",
        [WeatherData isSameDay:start asDate:now] ? @"" : @"明天", (long)h, (long)h+1];
}

+ (instancetype)rainForData:(MyData *)data day:(ForecastPart *)day window:(ZSRAdviceWindow *)window
                        now:(NSDate *)now outing:(BOOL)outing {
    NSString *text, *detail, *value;
    NSString *symbol = @"umbrella.fill";
    NSNumber *peak = window.peakRain.rainProbability;
    if (data.hasPrecipitation) {
        value = [data.conditions containsString:@"雪"] ? @"注意防雪" : @"建议带伞";
        BOOL wetLabel = [data.conditions containsString:@"雨"] || [data.conditions containsString:@"雪"] ||
                        [data.conditions containsString:@"冰雹"];
        text = [NSString stringWithFormat:@"当前%@，%@", wetLabel ? data.conditions : @"有降水", value];
        detail = [text stringByAppendingString:@"。当前天气优先，逐时降水概率可能不同。"];
    } else if (window.wetHour) {
        ZSRHourlyForecast *wet = window.wetHour;
        BOOL snow = [wet.conditions containsString:@"雪"];
        value = snow ? @"注意防雪" : @"建议带伞";
        text = [NSString stringWithFormat:@"%@或有%@，%@", period(wet,now), snow ? @"雪" : @"降水", value];
        NSString *basis = wet.precipitation.doubleValue > 0 ?
            [NSString stringWithFormat:@"预报降水量 %@ 毫米", wet.precipitation] :
            [NSString stringWithFormat:@"预报天气为%@", wet.conditions];
        detail = [NSString stringWithFormat:@"%@%@。降水量、天气图标和降水概率来自不同指标。", period(wet,now), basis];
    } else if (window.rainComplete || peak.doubleValue >= 30) {
        value = peak.doubleValue >= 60 ? @"建议带伞" : peak.doubleValue >= 30 ? @"可备伞" : @"降水概率低";
        text = peak.doubleValue >= 30 ?
            [NSString stringWithFormat:@"%@降水概率 %@%%，%@", period(window.peakRain,now), peak, value] :
            @"未来 3 小时降水概率较低";
        detail = [NSString stringWithFormat:@"未来 3 小时覆盖的%@时段中，%@降水概率最高，为 %@%%。按整小时比较，首尾时段可能只覆盖部分行程。",
                  window.rainComplete ? @"" : @"已知", period(window.peakRain,now), peak];
        if (peak.doubleValue == 0)
            detail = @"未来 3 小时涉及的各时段，预报降水概率均为 0%。概率按整小时提供，首尾时段可能只覆盖部分行程。";
        if (peak.doubleValue < 30) symbol = @"figure.walk";
    } else if (day.rainProbability) {
        value = day.rainProbability.doubleValue >= 60 ? @"建议带伞" :
                day.rainProbability.doubleValue >= 30 ? @"可备伞" : @"参考全天";
        text = [NSString stringWithFormat:@"今日最高降水概率 %@%%，%@", day.rainProbability,
                day.rainProbability.doubleValue >= 30 ? value : @"留意天气"];
        detail = [NSString stringWithFormat:@"逐时概率不全，仅参考今天昼夜两段中较高的降水概率 %@%%，无法判断具体降水时间。", day.rainProbability];
    } else {
        text = @"逐时降水数据不足，请刷新";
        detail = @"缺少完整的逐时和全天降水概率，请刷新天气。";
    }
    if (outing && !data.hasPrecipitation && !window.wetHour && window.rainComplete && peak.doubleValue < 30) {
        if (window.peakWind.doubleValue >= 30) {
            text = @"当前或未来 3 小时风较大，注意防风";
            symbol = @"wind";
            detail = [NSString stringWithFormat:@"当前及未来 3 小时已知风速最高 %@ km/h。%@", window.peakWind, detail];
        } else if (data.currentFeelsLike && data.currentFeelsLike.doubleValue - window.lowestFeelsLike.doubleValue >= 5) {
            text = @"未来 3 小时体感转凉，带件外套";
            symbol = @"tshirt.fill";
            detail = [NSString stringWithFormat:@"%@\n\n%@", [self clothing:data window:window].detail, detail];
        } else if (lround(window.peakUV.doubleValue) >= 6) {
            text = @"未来 3 小时紫外线较强，注意防晒";
            symbol = @"sun.max.fill";
            detail = [NSString stringWithFormat:@"未来 3 小时已知时段的紫外线指数最高约 %ld。%@", lround(window.peakUV.doubleValue), detail];
        }
    }
    return [self index:outing ? @"出行建议" : @"带伞" symbol:outing ? symbol : @"umbrella.fill"
                 value:outing ? text : value detail:detail];
}

+ (instancetype)ultraviolet:(ForecastPart *)day window:(ZSRAdviceWindow *)window {
    NSNumber *peak = window.uvComplete ? window.peakUV : day.uvMax;
    if (!peak) return [self index:@"紫外线" symbol:@"sun.max.fill" value:nil detail:@"缺少紫外线预报，请刷新天气。"];
    long uv = lround(peak.doubleValue);
    NSString *level = uv < 3 ? @"低" : uv < 6 ? @"中等" : uv < 8 ? @"高" : uv < 11 ? @"很高" : @"极高";
    NSString *detail = [NSString stringWithFormat:@"%@紫外线指数最高约 %ld，强度%@。",
                        window.uvComplete ? @"未来 3 小时覆盖的各时段中，逐时" : @"逐时数据不全。今天全天", uv, level];
    return [self index:@"紫外线" symbol:@"sun.max.fill" value:window.uvComplete ? level : [@"全天" stringByAppendingString:level] detail:detail];
}

+ (instancetype)drying:(MyData *)data day:(ForecastPart *)day now:(NSDate *)now {
    NSString *value, *detail;
    if (data.hasPrecipitation) {
        value = @"室内晾晒";
        detail = [NSString stringWithFormat:@"当前天气为%@，暂不适合室外晾晒。", data.conditions];
    } else if (!day.sunrise || !day.sunset) {
        detail = @"缺少今天的日出或日落时间，请刷新天气。";
    } else if ([now compare:day.sunrise] == NSOrderedAscending || [now compare:day.sunset] != NSOrderedAscending) {
        value = @"等天亮";
        detail = @"目前不在日照时段，建议日出后再看晾晒条件。";
    } else if ([day.sunset timeIntervalSinceDate:now] < 2 * 3600) {
        value = @"日照不足";
        detail = @"距日落不足两小时，建议改在室内晾晒。";
    } else {
        NSDate *end = [day.sunset earlierDate:[now dateByAddingTimeInterval:6 * 3600]];
        ZSRAdviceWindow *w = [[ZSRAdviceWindow alloc] initWithData:data now:now until:end];
        NSNumber *rain = w.peakRain.rainProbability;
        BOOL complete = w.rainComplete && w.windComplete;
        if (w.wetHour) {
            value = @"室内晾晒";
            detail = [NSString stringWithFormat:@"%@预报有降水，建议室内晾晒。", period(w.wetHour,now)];
        } else if (complete || rain.doubleValue >= 30 || w.peakWind.doubleValue >= 20) {
            value = rain.doubleValue >= 60 || w.peakWind.doubleValue >= 30 ? @"室内晾晒" :
                    rain.doubleValue >= 30 || w.peakWind.doubleValue >= 20 ? @"留意收衣" : @"适宜晾晒";
            detail = [NSString stringWithFormat:@"从现在到 %@ 的%@预报中，最高降水概率%@，最大风速%@。%@。",
                [WeatherData localTime:end format:@"HH:mm"], complete ? @"" : @"已知",
                rain ? [NSString stringWithFormat:@" %@%%",rain] : @"未知",
                w.peakWind ? [NSString stringWithFormat:@" %@ km/h", w.peakWind] : @"未知", value];
        } else if (day.rainProbability && day.maxWind) {
            value = day.rainProbability.doubleValue >= 60 || day.maxWind.doubleValue >= 30 ? @"室内晾晒" : @"留意收衣";
            detail = [NSString stringWithFormat:@"逐时数据不全，仅参考昼夜预报中较高的降水概率 %@%% 和风速 %@ km/h。", day.rainProbability, day.maxWind];
        } else {
            detail = @"缺少日照时段的降水概率或风速，请刷新天气。";
        }
    }
    return [self index:@"晾晒" symbol:@"wind" value:value detail:detail];
}

+ (NSArray<ZSRLifeIndex *> *)indicesForData:(MyData *)data now:(NSDate *)now {
    if ([WeatherData isObservationStale:data.time now:now]) data = nil;
    ForecastPart *day = [WeatherData dayForData:data now:now];
    ZSRAdviceWindow *window = [[ZSRAdviceWindow alloc] initWithData:data now:now until:[now dateByAddingTimeInterval:3 * 3600]];
    return @[[self clothing:data window:window], [self rainForData:data day:day window:window now:now outing:NO],
             [self ultraviolet:day window:window], [self drying:data day:day now:now]];
}

+ (ZSRLifeIndex *)outingForData:(MyData *)data now:(NSDate *)now {
    if ([WeatherData isObservationStale:data.time now:now])
        return [self index:@"出行建议" symbol:@"arrow.clockwise" value:@"天气数据已过期，请下拉刷新" detail:@"请刷新后查看近期出行建议。"];
    ZSRAdviceWindow *window = [[ZSRAdviceWindow alloc] initWithData:data now:now until:[now dateByAddingTimeInterval:3 * 3600]];
    return [self rainForData:data day:[WeatherData dayForData:data now:now] window:window now:now outing:YES];
}
@end
