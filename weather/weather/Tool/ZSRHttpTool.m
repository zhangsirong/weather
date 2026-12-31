#import "ZSRHttpTool.h"
#import "ZSRQWeather.h"
#import "WeatherData.h"
#import "ZSRArea.h"
#import "MyData.h"
#import "ForecastPart.h"

@implementation ZSRHttpTool

+ (NSURLSession *)session {
    return ZSRQWeather.session;
}

+ (ZSRQWeather *)provider { return ZSRQWeather.configured; }

+ (NSURL *)cacheURL:(ZSRArea *)area {
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"qw1-forecast-%@.json", area.areaid]];
}

+ (NSData *)priorForArea:(ZSRArea *)area {
    return [NSData dataWithContentsOfURL:[self cacheURL:area]];
}

+ (MyData *)cachedWeatherForArea:(ZSRArea *)area {
    NSData *bytes = [NSData dataWithContentsOfURL:[self cacheURL:area]];
    if (!bytes.length || bytes.length > 256 * 1024) return nil;
    id cache = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
    if (![cache isKindOfClass:NSDictionary.class] || ![cache[@"source"] isEqual:@"qweather.v1"] ||
        ![cache[@"cityID"] isEqual:area.areaid]) return nil;
    return [WeatherData parse:cache city:area.displayName];
}

+ (NSMutableDictionary<NSString *, NSProgress *> *)pending {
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
    if (status == 401 || status == 403) return @"请在「数据」检查和风凭据";
    if (status == 422) return @"天气数据不完整，请重试";
    if (status == 429) return @"请求较多，请稍后刷新";
    if (status != 200) return @"天气服务暂时不可用";
    return @"天气数据不完整，请重试";
}

+ (NSProgress *)requestArea:(ZSRArea *)area completion:(void (^)(MyData *, NSString *))completion {
    NSString *city = area.areaid;
    [self.pending[city] cancel];
    ZSRQWeather *provider = self.provider;
    NSData *prior = [self priorForArea:area];
    __block __weak NSProgress *weakTask;
    void (^receive)(NSData *, NSInteger, NSError *) = ^(NSData *bytes, NSInteger status, NSError *error) {
        MyData *weather = nil;
        if (!error && status == 200 && bytes.length) {
            id json = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
            weather = [WeatherData parse:json city:area.displayName];
        }
        MyData *previous = weather ? [self cachedWeatherForArea:area] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            // Deletion can happen after the URL task finished but before this block runs.
            NSProgress *active = self.pending[city];
            if (!active || active != weakTask) return;
            [self.pending removeObjectForKey:city];
            if (error.code == NSURLErrorCancelled || active.cancelled) return;
            NSString *reason = weather ? [WeatherData rejectionForWeather:weather previous:previous now:self.now]
                                       : [self messageForError:error status:status];
            if (reason) {
                completion(nil, reason);
                return;
            }
            [bytes writeToURL:[self cacheURL:area] atomically:YES];
            completion(weather, nil);
        });
    };
    NSProgress *task = [provider load:area previous:prior now:self.now session:self.session completion:receive];
    if (!task) {
        task = [NSProgress progressWithTotalUnitCount:1];
        receive(nil,401,nil);
    }
    weakTask = task;
    self.pending[city] = task;
    return task;
}
@end
