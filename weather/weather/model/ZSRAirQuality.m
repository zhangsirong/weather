#import "ZSRAirQuality.h"
#import "ZSRArea.h"
#import "WeatherData.h"
#import "ZSRHttpTool.h"

@implementation ZSRAirQuality

static NSNumber *nonnegativeNumber(id value) {
    if (![value isKindOfClass:NSNumber.class] ||
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
    double n = [value doubleValue];
    return isfinite(n) && n >= 0 ? value : nil;
}

+ (instancetype)parse:(id)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *current = json[@"current"];
    if (![current isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *units = json[@"current_units"];
    if (![WeatherData units:units match:@{@"time":@"unixtime", @"us_aqi":@"USAQI"}]) return nil;
    NSNumber *timestamp = nonnegativeNumber(current[@"time"]);
    NSNumber *index = nonnegativeNumber(current[@"us_aqi"]);
    // Input is seconds since 1970, not milliseconds. The API specifies a 0–500 index.
    if (!timestamp || timestamp.doubleValue <= 0 || timestamp.doubleValue >= 253402300800.0 ||
        !index || index.doubleValue > 500) return nil;

    ZSRAirQuality *air = [self new];
    air->_time = [NSDate dateWithTimeIntervalSince1970:timestamp.doubleValue];
    air->_index = lround(index.doubleValue);
    if ([WeatherData units:units match:@{@"pm2_5":@"μg/m³"}]) air->_pm25 = nonnegativeNumber(current[@"pm2_5"]);
    if ([WeatherData units:units match:@{@"pm10":@"μg/m³"}]) air->_pm10 = nonnegativeNumber(current[@"pm10"]);
    return air;
}

// Open-Meteo supplies the combined US AQI. Do not derive it from the two PM fields.
// https://www.airnow.gov/aqi/aqi-basics/
- (NSString *)category {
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
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"air-%@.json", area.areaid]];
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

+ (NSURLSession *)session {
    return ZSRHttpTool.session;
}

+ (NSURLSessionDataTask *)requestArea:(ZSRArea *)area completion:(void (^)(ZSRAirQuality *, NSString *))completion {
    NSURLComponents *url = [NSURLComponents componentsWithString:@"https://air-quality-api.open-meteo.com/v1/air-quality"];
    url.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"latitude" value:[NSString stringWithFormat:@"%.3f", area.latitude]],
        [NSURLQueryItem queryItemWithName:@"longitude" value:[NSString stringWithFormat:@"%.3f", area.longitude]],
        [NSURLQueryItem queryItemWithName:@"current" value:@"us_aqi,pm2_5,pm10"],
        [NSURLQueryItem queryItemWithName:@"timezone" value:@"Asia/Shanghai"],
        [NSURLQueryItem queryItemWithName:@"timeformat" value:@"unixtime"]
    ];
    NSURLRequest *request = [NSURLRequest requestWithURL:url.URL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    NSString *city = area.areaid;
    [self.pending[city] cancel];
    __block __weak NSURLSessionDataTask *weakTask;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request
        completionHandler:^(NSData *bytes, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        ZSRAirQuality *air = nil;
        if (!error && status == 200 && bytes.length) {
            air = [self parse:[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil]];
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
            [bytes writeToURL:[self cacheURL:area] atomically:YES];
            completion(air, nil);
        });
    }];
    weakTask = task;
    self.pending[city] = task;
    [task resume];
    return task;
}
@end
