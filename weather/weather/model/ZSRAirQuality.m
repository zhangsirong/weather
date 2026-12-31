#import "ZSRAirQuality.h"
#import "ZSRArea.h"
#import "WeatherData.h"
#import "ZSRHttpTool.h"
#import "ZSRQWeather.h"
#import "ZSRForecastDecoder.h"

@implementation ZSRAirQuality

static NSNumber *nonnegativeNumber(id value) {
    if (![value isKindOfClass:NSNumber.class] ||
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
    double n = [value doubleValue];
    return isfinite(n) && n >= 0 ? value : nil;
}

+ (instancetype)parse:(id)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *payload = json[@"air"];
    NSNumber *timestamp = nonnegativeNumber(json[@"receivedAt"]);
    if (![payload isKindOfClass:NSDictionary.class] || !timestamp || timestamp.doubleValue <= 0 ||
        timestamp.doubleValue >= 253402300800.0 || ![payload[@"indexes"] isKindOfClass:NSArray.class]) return nil;
    NSDictionary *chosen;
    for (NSString *code in @[@"cn-mee",@"cn-mee-1h",@"us-epa"]) {
        for (id item in payload[@"indexes"]) {
            if ([item isKindOfClass:NSDictionary.class] && [item[@"code"] isEqual:code]) {
                chosen = item;
                break;
            }
        }
        if (chosen) break;
    }
    NSNumber *index = nonnegativeNumber(chosen[@"aqi"]);
    if (!index || index.doubleValue > 500) return nil;
    ZSRAirQuality *air = [self new];
    air->_attributions = [ZSRForecastDecoder attributions:payload];
    if (!air.attributions) return nil;
    air->_time = [NSDate dateWithTimeIntervalSince1970:timestamp.doubleValue];
    air->_index = lround(index.doubleValue);
    air->_standard = [chosen[@"code"] isEqual:@"cn-mee"] ? @"国标 AQI" :
                     [chosen[@"code"] isEqual:@"cn-mee-1h"] ? @"国标 AQI-1H" : @"美标 AQI";
    if ([payload[@"pollutants"] isKindOfClass:NSArray.class]) {
        for (id item in payload[@"pollutants"]) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *c = item[@"concentration"];
            if (![c isKindOfClass:NSDictionary.class] ||
                ![@[@"μg/m³",@"μg/m3",@"µg/m³",@"µg/m3"] containsObject:c[@"unit"] ?: @""]) continue;
            if ([item[@"code"] isEqual:@"pm2p5"]) air->_pm25 = nonnegativeNumber(c[@"value"]);
            if ([item[@"code"] isEqual:@"pm10"]) air->_pm10 = nonnegativeNumber(c[@"value"]);
        }
    }
    return air;
}

- (NSString *)category {
    if ([self.standard hasPrefix:@"国标"]) {
        if (self.index <= 50) return @"优";
        if (self.index <= 100) return @"良";
        if (self.index <= 150) return @"轻度污染";
        if (self.index <= 200) return @"中度污染";
        if (self.index <= 300) return @"重度污染";
        return @"严重污染";
    }
    if (self.index <= 50) return @"优";
    if (self.index <= 100) return @"中等";
    if (self.index <= 150) return @"对敏感人群不健康";
    if (self.index <= 200) return @"不健康";
    if (self.index <= 300) return @"很不健康";
    return @"危险";
}

- (BOOL)isStaleAt:(NSDate *)now {
    return [WeatherData isObservationStale:self.time now:now];
}

+ (NSURL *)cacheURL:(ZSRArea *)area {
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"qw1-air-%@.json", area.areaid]];
}

+ (ZSRAirQuality *)cachedForArea:(ZSRArea *)area {
    NSData *bytes = [NSData dataWithContentsOfURL:[self cacheURL:area]];
    return bytes.length ? [self parse:[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil]] : nil;
}

+ (NSMutableDictionary<NSString *, NSURLSessionDataTask *> *)pending {
    static NSMutableDictionary *requests;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ requests = [NSMutableDictionary dictionary]; });
    return requests;
}

+ (void)removeCacheForArea:(ZSRArea *)area {
    [self.pending[area.areaid] cancel];
    [self.pending removeObjectForKey:area.areaid];
    [NSFileManager.defaultManager removeItemAtURL:[self cacheURL:area] error:nil];
}

+ (NSDate *)now {
    return NSDate.date;
}

+ (ZSRQWeather *)provider { return ZSRQWeather.configured; }

+ (NSURLSession *)session {
    return ZSRHttpTool.session;
}

+ (NSURLSessionDataTask *)requestArea:(ZSRArea *)area completion:(void (^)(ZSRAirQuality *, NSString *))completion {
    NSURLRequest *request = [self.provider request:@"air" area:area];
    NSString *city = area.areaid;
    [self.pending[city] cancel];
    if (!request || ![ZSRQWeather reserve:1]) {
        [self.pending removeObjectForKey:city];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, request ? @"已达设备请求上限" : @"空气质量服务暂不可用"); });
        return nil;
    }
    __block __weak NSURLSessionDataTask *weakTask;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request
        completionHandler:^(NSData *bytes, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        ZSRAirQuality *air = nil;
        NSData *snapshot;
        if (!error && status == 200 && bytes.length && bytes.length < 100000) {
            id responseBody = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
            if ([responseBody isKindOfClass:NSDictionary.class]) {
                // The current air response has no observation time. Persist the time of receipt only.
                NSDictionary *entry = @{@"air":responseBody, @"receivedAt":@(self.now.timeIntervalSince1970)};
                air = [self parse:entry];
                if (air) snapshot = [NSJSONSerialization dataWithJSONObject:entry options:0 error:nil];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            // A completed response can still be queued when the city is deleted.
            NSURLSessionDataTask *active = self.pending[city];
            if (!active || active != weakTask) return;
            [self.pending removeObjectForKey:city];
            if (error.code == NSURLErrorCancelled || active.state == NSURLSessionTaskStateCanceling) return;
            if (!air) {
                completion(nil, status == 429 ? @"请求较多，请稍后重试" : @"空气质量暂不可用");
                return;
            }
            NSDate *now = self.now;
            ZSRAirQuality *previous = [self cachedForArea:area];
            if ([air isStaleAt:now] || (previous && ![previous isStaleAt:now] &&
                                        [previous.time compare:air.time] == NSOrderedDescending)) {
                completion(nil, @"空气数据未更新");
                return;
            }
            [snapshot writeToURL:[self cacheURL:area] atomically:YES];
            completion(air, nil);
        });
    }];
    weakTask = task;
    self.pending[city] = task;
    [task resume];
    return task;
}
@end
