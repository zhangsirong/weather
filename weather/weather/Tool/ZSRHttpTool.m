#import "ZSRHttpTool.h"
#import "WeatherData.h"
#import "ZSRArea.h"
#import "MyData.h"
#import "ForecastPart.h"

@implementation ZSRHttpTool

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        // On first use iOS can keep the link unavailable while asking for wireless access.
        config.waitsForConnectivity = YES;
        config.timeoutIntervalForResource = 20;
        config.URLCache = nil;
        config.HTTPShouldSetCookies = NO;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

+ (NSURL *)cacheURL:(ZSRArea *)area {
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"forecast-%@.json", area.areaid]];
}

+ (MyData *)cachedWeatherForArea:(ZSRArea *)area {
    NSData *bytes = [NSData dataWithContentsOfURL:[self cacheURL:area]];
    if (!bytes) return nil;
    return [WeatherData parse:[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] city:area.displayName];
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

+ (NSString *)messageForError:(NSError *)error status:(NSInteger)status {
    if ([error.domain isEqual:NSURLErrorDomain]) {
        switch (error.code) {
            case NSURLErrorNotConnectedToInternet:
            case NSURLErrorDataNotAllowed:
            case NSURLErrorNetworkConnectionLost: return @"网络不可用，请检查联网权限";
            case NSURLErrorTimedOut: return @"请求超时，请重试";
            default: return @"暂时无法连接天气服务";
        }
    }
    if (status == 429) return @"请求较多，请稍后刷新";
    if (status != 200) return @"天气服务暂时不可用";
    return @"天气数据不完整，请重试";
}

+ (NSURLSessionDataTask *)requestArea:(ZSRArea *)area completion:(void (^)(MyData *, NSString *))completion {
    NSURLRequest *request = [NSURLRequest requestWithURL:area.forecastURL
                                            cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                        timeoutInterval:15];
    NSString *city = area.areaid;
    [self.pending[city] cancel];
    __block __weak NSURLSessionDataTask *weakTask;
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request
        completionHandler:^(NSData *bytes, NSURLResponse *response, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        MyData *weather = nil;
        if (!error && status == 200 && bytes.length) {
            id json = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
            weather = [WeatherData parse:json city:area.displayName];
        }
        MyData *previous = weather ? [self cachedWeatherForArea:area] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            // Deletion can happen after the URL task finished but before this block runs.
            NSURLSessionDataTask *active = self.pending[city];
            if (!active || active != weakTask) return;
            [self.pending removeObjectForKey:city];
            if (error.code == NSURLErrorCancelled || active.state == NSURLSessionTaskStateCanceling) return;
            NSString *reason = weather ? [self rejectionForWeather:weather previous:previous now:self.now]
                                       : [self messageForError:error status:status];
            if (reason) {
                completion(nil, reason);
                return;
            }
            [bytes writeToURL:[self cacheURL:area] atomically:YES];
            completion(weather, nil);
        });
    }];
    weakTask = task;
    self.pending[city] = task;
    [task resume];
    return task;
}
@end
