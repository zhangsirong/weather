#if DEBUG
#import "ZSRFixtureProtocol.h"
static NSDictionary *fixtureValue(double value, NSString *unit) {
    return @{@"value":@(value),@"unit":unit};
}

@implementation ZSRFixtureProtocol

+ (NSDictionary *)forecastAt:(NSDate *)date {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    NSDate *midnight = [[WeatherData nextMidnightAfter:date] dateByAddingTimeInterval:-86400];
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:floor(date.timeIntervalSince1970/3600)*3600];
    NSDictionary *metadata = @{@"attributions":@[@"https://developer.qweather.com/attribution.html"]};
    NSDictionary *cloud = @{@"text":@"多云",@"code":@"101"};
    NSDictionary *breeze = @{@"speed":fixtureValue(2.5,@"m/s"),@"direction":@{@"degree":@135}};
    NSDictionary *dry = @{@"probability":@0.18,@"amount":fixtureValue(0,@"mm")};
    NSDictionary *daytime = @{@"condition":cloud,@"wind":breeze,@"precipitation":dry};
    NSMutableArray *days = [NSMutableArray array], *hours = [NSMutableArray array];
    for (int i=0; i<7; ++i) {
        NSDate *day = [midnight dateByAddingTimeInterval:i*86400];
        [days addObject:@{@"forecastStartTime":[iso stringFromDate:day],
            @"temperatureMin":fixtureValue(14+i%3,@"°C"), @"temperatureMax":fixtureValue(22+i%4,@"°C"),
            @"daytime":daytime, @"nighttime":@{@"wind":breeze,@"precipitation":@{@"probability":@0.28}},
            @"uvIndexMax":@5, @"astro":@{@"sunrise":[iso stringFromDate:[day dateByAddingTimeInterval:6*3600]],
            @"sunset":[iso stringFromDate:[day dateByAddingTimeInterval:18*3600]]}}];
    }
    for (int i=1; i<=48; ++i) {
        [hours addObject:@{@"forecastTime":[iso stringFromDate:[start dateByAddingTimeInterval:i*3600]],
            @"temperature":fixtureValue(19+i%5,@"°C"), @"feelsLike":fixtureValue(21+i%5,@"°C"),
            @"wind":breeze, @"uvIndex":@3, @"condition":cloud, @"precipitation":dry}];
    }
    return @{@"source":@"qweather.v1", @"current":@{@"validTime":[iso stringFromDate:date],
                @"temperature":fixtureValue(20.71,@"°C"), @"feelsLike":fixtureValue(22,@"°C"),
                @"wind":breeze,@"humidity":@0.83,@"condition":cloud,@"metadata":metadata},
            @"hourly":@{@"hours":hours,@"metadata":metadata},@"daily":@{@"days":days,@"metadata":metadata},
            @"air":@{@"indexes":@[@{@"code":@"cn-mee",@"aqi":@45}],@"metadata":metadata,
               @"pollutants":@[@{@"code":@"pm2p5",@"concentration":fixtureValue(17,@"μg/m³")},
                              @{@"code":@"pm10",@"concentration":fixtureValue(45,@"μg/m³")}]}
    };
}

+ (BOOL)canInitWithRequest:(NSURLRequest *)request { return [request.URL.host isEqual:@"fixture.qweatherapi.com"]; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    NSString *key = [self.request.URL.path hasPrefix:@"/airquality/"] ? @"air" : self.request.URL.pathComponents[3];
    NSDictionary *example = [ZSRFixtureProtocol forecastAt:NSDate.date];
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:200 HTTPVersion:nil headerFields:nil];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:[NSJSONSerialization dataWithJSONObject:example[key] options:0 error:nil]];
    [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end
#endif
