#import "ZSRQWeather.h"
#import "ZSRArea.h"
#import "WeatherData.h"
#import "MyData.h"
#import <Security/Security.h>

@interface ZSRQWeather ()
@property (nonatomic, copy) NSString *key;
@end

@implementation ZSRQWeather

static NSString *group(void) {
    return [NSBundle.mainBundle objectForInfoDictionaryKey:@"WeatherGroup"];
}

#if DEBUG && TARGET_OS_SIMULATOR
static NSString *fixtureMode(void) {
    return NSProcessInfo.processInfo.environment[@"PIG_FIXTURE"];
}
#endif

static NSMutableDictionary *keychainQuery(void) {
    if (!group().length) return nil;
    NSString *account = @"internal";
#if DEBUG && TARGET_OS_SIMULATOR
    if ([fixtureMode() isEqual:@"setup"]) account = @"simulator-onboarding";
#endif
    return [@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrAccessGroup:group(),
              (__bridge id)kSecAttrService:@"PigWeather.QWeather.v1",
              (__bridge id)kSecAttrAccount:account} mutableCopy];
}

+ (instancetype)providerWithHost:(NSString *)host key:(NSString *)key {
    if (![host isKindOfClass:NSString.class] || ![key isKindOfClass:NSString.class]) return nil;
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    host = [host.lowercaseString stringByTrimmingCharactersInSet:spaces];
    if ([host hasPrefix:@"https://"]) host = [host substringFromIndex:8];
    if ([host hasSuffix:@"/"]) host = [host substringToIndex:host.length-1];
    key = [key stringByTrimmingCharactersInSet:spaces];
    if (!host.length || host.length > 150 || key.length > 128 ||
        [host rangeOfString:@"\\A[a-z0-9-]{1,63}(\\.[a-z0-9-]{1,63})?\\.qweatherapi\\.com\\z"
                    options:NSRegularExpressionSearch].location != 0 ||
        [key rangeOfString:@"\\A[A-Za-z0-9_-]{16,128}\\z" options:NSRegularExpressionSearch].location != 0) return nil;
    ZSRQWeather *client = [self new];
    client->_host = host;
    client.key = key;
    return client;
}

+ (instancetype)configured {
#if DEBUG && TARGET_OS_SIMULATOR
    if ([fixtureMode() isEqual:@"1"])
        return [self providerWithHost:@"fixture.qweatherapi.com" key:@"simulator-fixture-only"];
#endif
    NSMutableDictionary *query = keychainQuery();
    if (!query) return nil;
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess) return nil;
    NSData *data = CFBridgingRelease(result);
    id item = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [item isKindOfClass:NSDictionary.class] ? [self providerWithHost:item[@"host"] key:item[@"key"]] : nil;
}

- (BOOL)save {
    NSMutableDictionary *query = keychainQuery();
    if (!query) return NO;
    NSData *value = [NSJSONSerialization dataWithJSONObject:@{@"host":self.host,@"key":self.key} options:0 error:nil];
    NSDictionary *attributes = @{(__bridge id)kSecValueData:value,
        (__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly};
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)attributes);
    if (status == errSecItemNotFound) {
        [query addEntriesFromDictionary:attributes];
        status = SecItemAdd((__bridge CFDictionaryRef)query, NULL);
    }
    return status == errSecSuccess;
}

+ (BOOL)forget {
    NSDictionary *query = keychainQuery();
    if (!query) return NO;
    OSStatus result = SecItemDelete((__bridge CFDictionaryRef)query);
    return result == errSecSuccess || result == errSecItemNotFound;
}

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.waitsForConnectivity = YES;
        config.timeoutIntervalForResource = [NSBundle.mainBundle.bundlePath hasSuffix:@".appex"] ? 12 : 20;
        config.URLCache = nil;
        config.URLCredentialStorage = nil;
        config.HTTPShouldSetCookies = NO;
#if DEBUG && TARGET_OS_SIMULATOR
        Class fixture = NSClassFromString(@"ZSRFixtureProtocol");
        if (fixture && fixtureMode().length)
            config.protocolClasses = @[fixture];
#endif
        session = [NSURLSession sessionWithConfiguration:config delegate:[self new] delegateQueue:nil];
    });
    return session;
}

// Never forward an authenticated request, even on an HTTPS redirect.
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}

- (NSURLRequest *)request:(NSString *)product area:(ZSRArea *)area {
    if (!area || !isfinite(area.latitude) || !isfinite(area.longitude) ||
        fabs(area.latitude)>90 || fabs(area.longitude)>180) return nil;
    if (![@[@"current", @"hourly", @"daily", @"air"] containsObject:product]) return nil;
    NSString *path = [product isEqual:@"air"] ? @"airquality/v1/current" :
        [@"weather/v1/" stringByAppendingString:product];
    NSString *options = [product isEqual:@"hourly"] ? @"&hours=48" : [product isEqual:@"daily"] ? @"&days=7" : @"";
    NSString *address = [NSString stringWithFormat:@"https://%@/%@/%.2f/%.2f?lang=zh%@",
                         self.host, path, area.latitude, area.longitude, options];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:address]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    [request setValue:self.key forHTTPHeaderField:@"X-QW-Api-Key"];
    [request setValue:NSBundle.mainBundle.bundleIdentifier forHTTPHeaderField:@"X-iOS-Bundle-Id"];
    return request;
}

// Per-install guard shared across processes. The provider's account-wide balance is authoritative.
+ (BOOL)reserve:(NSUInteger)count {
    NSURL *root = group().length ? [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:group()] : nil;
    if (!root || !count || count > 3) return NO;
    NSURL *file = [root URLByAppendingPathComponent:@"qweather-usage.plist"];
    NSString *month = [WeatherData localTime:NSDate.date format:@"yyyy-MM"];
    __block BOOL allowed = NO;
    [[NSFileCoordinator new] coordinateWritingItemAtURL:file options:NSFileCoordinatorWritingForReplacing
        error:nil byAccessor:^(NSURL *url) {
        NSDictionary *old = [NSDictionary dictionaryWithContentsOfURL:url error:nil];
        NSUInteger used = [old[@"month"] isEqual:month] ? [old[@"used"] unsignedIntegerValue] : 0;
        if (used > 10000-count) return;
        allowed = [@{@"month":month,@"used":@(used+count)} writeToURL:url error:nil];
    }];
    return allowed;
}

+ (NSProgress *)download:(ZSRArea *)area previous:(NSData *)previous
              completion:(void (^)(NSData *, NSInteger, NSError *))completion {
    ZSRQWeather *client = self.configured;
    if (!client) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 401, nil); });
        return [NSProgress progressWithTotalUnitCount:1];
    }
    return [client load:area previous:previous now:NSDate.date session:self.session completion:completion];
}

- (NSProgress *)load:(ZSRArea *)area previous:(NSData *)previous now:(NSDate *)now session:(NSURLSession *)session
          completion:(void (^)(NSData *, NSInteger, NSError *))completion {
    NSProgress *work = [NSProgress progressWithTotalUnitCount:1];
    NSMutableDictionary *parts = [@{@"source":@"qweather.v1", @"cityID":area.areaid ?: @""} mutableCopy];
    NSMutableArray *needed = [@[@"current", @"daily", @"hourly"] mutableCopy];
    NSDictionary *old = previous.length ? [NSJSONSerialization JSONObjectWithData:previous options:0 error:nil] : nil;
    if ([old isKindOfClass:NSDictionary.class] && [old[@"source"] isEqual:@"qweather.v1"] &&
        [old[@"cityID"] isEqual:area.areaid]) {
        MyData *weather = [WeatherData parse:old city:area.displayName];
        if ([WeatherData isSameDay:weather.time asDate:now] && [weather.time compare:now] != NSOrderedDescending) {
            for (NSString *item in @[@"daily", @"hourly"]) {
                NSString *stamp = [item stringByAppendingString:@"At"];
                if (![old[stamp] isKindOfClass:NSNumber.class]) continue;
                NSTimeInterval age = now.timeIntervalSince1970 - [old[stamp] doubleValue];
                if (age < 0 || age >= ([item isEqual:@"daily"] ? 10800 : 3600)) continue;
                if ([item isEqual:@"hourly"] && [WeatherData hoursForData:weather now:now].count < 24) continue;
                parts[item] = old[item];
                parts[stamp] = old[stamp];
                [needed removeObject:item];
            }
        }
    }
    if (![self.class reserve:needed.count]) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, 429, nil); });
        return work;
    }
    dispatch_group_t pending = dispatch_group_create();
    NSMutableArray *tasks = [NSMutableArray array];
    __block NSError *failure;
    __block NSInteger code = 200;
    for (NSString *item in needed) {
        NSURLRequest *request = [self request:item area:area];
        if (!request) { code = 400; break; }
        dispatch_group_enter(pending);
        NSURLSessionDataTask *task = [session dataTaskWithRequest:request completionHandler:
            ^(NSData *bytes, NSURLResponse *response, NSError *error) {
                NSInteger status = [(NSHTTPURLResponse *)response statusCode];
                id value = status == 200 && bytes.length && bytes.length < 200000 ?
                    [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
                @synchronized (parts) {
                    if (error || ![value isKindOfClass:NSDictionary.class]) {
                        if (!failure) failure = error;
                        if (code == 200) code = status == 200 ? 422 : status;
                    } else {
                        parts[item] = value;
                        parts[[item stringByAppendingString:@"At"]] = @(now.timeIntervalSince1970);
                    }
                }
                dispatch_group_leave(pending);
            }];
        [tasks addObject:task];
    }
    work.cancellationHandler = ^{ for (NSURLSessionTask *task in tasks) [task cancel]; };
    for (NSURLSessionTask *task in tasks) [task resume];
    dispatch_group_notify(pending, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSData *json = code == 200 && !failure ? [NSJSONSerialization dataWithJSONObject:parts options:0 error:nil] : nil;
        work.cancellationHandler = nil;
        work.completedUnitCount = 1;
        completion(json, code, failure);
    });
    return work;
}
@end
