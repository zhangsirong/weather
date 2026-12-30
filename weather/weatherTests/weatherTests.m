#import <XCTest/XCTest.h>
#import "ZSRArea.h"
#import "ZSRHttpTool.h"
#import "WeatherData.h"
#import "ForecastPart.h"
#import "MyData.h"

// Exercise request, parsing, disk cache and retry without changing system networking.
static NSData *responseBody;
static BOOL offline;
@interface WeatherProtocol : NSURLProtocol
@end
@implementation WeatherProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request { return YES; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    if (offline) {
        [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain
            code:NSURLErrorNotConnectedToInternet userInfo:nil]];
        return;
    }
    NSHTTPURLResponse *http = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:200 HTTPVersion:nil headerFields:nil];
    [self.client URLProtocol:self didReceiveResponse:http cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:responseBody];
    [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end

@interface TestWeatherClient : ZSRHttpTool
@end
@implementation TestWeatherClient
+ (NSURLSession *)session {
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.protocolClasses = @[WeatherProtocol.class];
    return [NSURLSession sessionWithConfiguration:config];
}
@end

@interface weatherTests : XCTestCase
@end

@implementation weatherTests
- (void)testBundleUsesAppNameInsteadOfGenericTargetName {
    // A generic English bundle name conflicts with an existing app during store processing.
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    XCTAssertEqualObjects(info[@"CFBundleName"], info[@"CFBundleDisplayName"]);
    XCTAssertTrue([info[@"CFBundleName"] hasPrefix:@"小猪天气"]);
}

- (void)testCityCoordinatesAndSearch {
    NSArray *cities = [ZSRArea areaList];
    XCTAssertEqual(cities.count, 2683u);
    NSArray *areas = [ZSRArea search:@"chaoyang"];
    NSSet *ids = [NSSet setWithArray:[areas valueForKey:@"areaid"]];
    XCTAssertTrue([ids containsObject:@"101010300"]);
    XCTAssertTrue([ids containsObject:@"101071201"]);
    XCTAssertNotEqualObjects([[ZSRArea areaForID:@"101010300"] forecastURL],
                             [[ZSRArea areaForID:@"101071201"] forecastURL]);
    ZSRArea *city = [ZSRArea search:@" 深圳市 "].firstObject;
    XCTAssertEqualObjects(city.areaid, @"101280601");
    XCTAssertEqualObjects(city.forecastURL.scheme, @"https");
    XCTAssertTrue([city.forecastURL.query containsString:@"latitude=22."]);
    XCTAssertTrue([city.forecastURL.query containsString:@"longitude=114."]);
    XCTAssertEqualObjects([ZSRArea search:@"XI'AN"].firstObject.namecn, @"西安");
    XCTAssertEqualObjects([ZSRArea search:@"广州"].firstObject.namecn, @"广州");
    XCTAssertEqualObjects([ZSRArea nearestToLatitude:22.545 longitude:114.067].namecn, @"深圳");
    XCTAssertNil([ZSRArea nearestToLatitude:51.5 longitude:-0.1]);
}
- (void)testSearchRequiresWholeParentAndAcceptsDistrictSuffixes {
    for (NSString *term in @[@"南山", @"南山区", @"深圳南山", @"深圳市南山区", @"广东省深圳市南山区",
                             @"Nan Shan", @"NANSHANQU", @"shenzhen nanshan"]) {
        NSArray *result = [ZSRArea search:term];
        XCTAssertEqualObjects([result.firstObject areaid], @"cn-6571327", @"%@", term);
        XCTAssertFalse([[result valueForKey:@"namecn"] containsObject:@"山南"]);
        XCTAssertFalse([[result valueForKey:@"namecn"] containsObject:@"南沙"]);
    }
    for (NSString *term in @[@"海珠", @"海珠区", @"广州市海珠区", @"guangzhouhaizhu"]) {
        NSArray *result = [ZSRArea search:term];
        XCTAssertEqualObjects([result.firstObject areaid], @"cn-6571341");
        XCTAssertFalse([[result valueForKey:@"namecn"] containsObject:@"珠海"]);
    }
    XCTAssertEqualObjects([ZSRArea search:@"福田区"].firstObject.districtcn, @"深圳");
    XCTAssertEqualObjects([ZSRArea search:@"宝安"].firstObject.districtcn, @"深圳");
    XCTAssertEqualObjects([ZSRArea search:@"龙岗"].firstObject.districtcn, @"深圳");
    XCTAssertEqualObjects([ZSRArea search:@"北京市朝阳区"].firstObject.areaid, @"101010300");
    XCTAssertEqualObjects([ZSRArea search:@"辽宁朝阳"].firstObject.areaid, @"101071201");
    XCTAssertEqualObjects([ZSRArea search:@"广州市"].firstObject.namecn, @"广州");
    XCTAssertEqualObjects([ZSRArea search:@"广东深圳南"].firstObject.namecn, @"南山");
    XCTAssertFalse([[[ZSRArea search:@"西安"] valueForKey:@"namecn"] containsObject:@"安定"]);
    XCTAssertEqual([ZSRArea search:@"    "].count, 0u);
    XCTAssertEqualObjects([ZSRArea nearestToLatitude:22.564 longitude:113.953].namecn, @"南山");
}

- (void)testAdministrativeSuffixDoesNotConsumePartOfARealName {
    for (NSString *term in @[@"青岛市南区", @"青岛市市南区", @"qingdao shinan"]) {
        XCTAssertEqualObjects([ZSRArea search:term].firstObject.areaid, @"cn-6573969");
    }
    XCTAssertEqualObjects([ZSRArea search:@"青岛市北区"].firstObject.areaid, @"cn-6573970");
    XCTAssertEqualObjects([ZSRArea search:@"beijing shijingshan"].firstObject.areaid, @"101011000");
    XCTAssertEqualObjects([ZSRArea search:@"nanchangxian"].firstObject.namecn, @"南昌县");
    XCTAssertEqualObjects([ZSRArea search:@"黄山区"].firstObject.areaid, @"101221002");
}

- (void)testDistinctCityLabelsAndStableLegacyNames {
    XCTAssertEqualObjects([ZSRArea areaForID:@"101010300"].displayName, @"朝阳 · 北京");
    XCTAssertEqualObjects([ZSRArea areaForID:@"101071201"].displayName, @"朝阳 · 辽宁");
    XCTAssertEqualObjects([ZSRArea areaForID:@"101280601"].displayName, @"深圳");
    NSArray *labels = [ZSRArea.areaList valueForKey:@"displayName"];
    XCTAssertEqual([NSSet setWithArray:labels].count, labels.count);
    // 白云 was unambiguous in 1.0. Adding 广州白云 must not lose the user's 贵阳白云.
    NSDictionary *v1 = @{@"0":@{@"data":@{@"city":@"白云"}}, @"1":@{@"data":@{@"city":@"朝阳"}}};
    XCTAssertEqualObjects([ZSRArea legacyIDs:v1], (@[@"101260102"]));
}

- (NSDictionary *)sample {
    return @{@"current": @{@"temperature_2m":@(-3.2), @"time":@1798599600,
                            @"weather_code":@71, @"relative_humidity_2m":@64,
                            @"apparent_temperature":@(-6), @"wind_speed_10m":@9,
                            @"wind_direction_10m":@90, @"is_day":@1},
             @"daily":@{@"time":@[@1798560000,@1798646400], @"weather_code":@[@3,@0],
                        @"temperature_2m_max":@[@1,@4], @"temperature_2m_min":@[@(-10.4),@(-2)],
                        @"wind_speed_10m_max":@[@20,@12], @"wind_direction_10m_dominant":@[@180,@270],
                        @"precipitation_probability_max":@[@0,NSNull.null]}};
}
- (void)testCurrentIsIndependentOfDailyAndNullIsNotZero {
    MyData *data = [WeatherData parse:self.sample city:@"朝阳"];
    XCTAssertEqualObjects(data.wendu, @"-3");
    XCTAssertEqualObjects(data.conditions, @"小雪");
    XCTAssertEqual(data.forecast.count, 2u);
    ForecastPart *today = data.forecast.firstObject;
    XCTAssertEqualObjects(today.type, @"阴");
    XCTAssertEqualObjects(today.low, @"-10");
    XCTAssertEqualObjects(today.rain, @"0%");
    XCTAssertNil(data.forecast.lastObject.rain);
}
- (void)testRejectsBrokenPayloadWithoutPartialWeather {
    for (id bad in @[NSNull.null, @[], @{}, @{@"current":@"error"}, @{@"error":@YES}]) {
        XCTAssertNil([WeatherData parse:bad city:@"深圳"]);
    }
    for (id invalid in @[@[], @[@1], @[@1,NSNull.null], @[@1,@"2"], @[@1,@YES]]) {
        NSMutableDictionary *json = self.sample.mutableCopy;
        NSMutableDictionary *daily = [json[@"daily"] mutableCopy];
        daily[@"temperature_2m_max"] = invalid;
        json[@"daily"] = daily;
        XCTAssertNil([WeatherData parse:json city:@"深圳"]);
    }
}
- (void)testOfflineAndServiceErrorsAreDifferent {
    NSError *offline = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil];
    XCTAssertNotEqualObjects([ZSRHttpTool messageForError:offline status:0],
                             [ZSRHttpTool messageForError:nil status:503]);
    XCTAssertNotEqualObjects([ZSRHttpTool messageForError:nil status:429],
                             [ZSRHttpTool messageForError:nil status:200]);
}
- (void)testMigratingOldCacheUsesNumericOrderAndSkipsAmbiguity {
    NSDictionary *cache = @{@"10":@{@"data":@{@"city":@"上海"}}, @"2":@{@"data":@{@"city":@"深圳市"}},
                            @"0":@{@"data":@{@"city":@"朝阳"}}, @"3":NSNull.null, @"5":@{@"data":@{@"city":@"深圳"}}};
    XCTAssertEqualObjects([ZSRArea legacyIDs:cache], (@[@"101280601",@"101020100"]));
}
- (void)testFirstPermissionWaitIsBounded {
    NSURLSessionConfiguration *config = ZSRHttpTool.session.configuration;
    XCTAssertTrue(config.waitsForConnectivity);
    XCTAssertLessThanOrEqual(config.timeoutIntervalForResource, 25);
}

- (void)testOfflineRetryAndBadReplyPreserveCachedData {
    ZSRArea *area = [ZSRArea areaWithDict:@{@"namecn":@"测试", @"areaid":NSUUID.UUID.UUIDString}];
    [ZSRHttpTool removeCacheForArea:area];
    for (int step = 0; step < 4; step++) {
        offline = step == 0 || step == 2;
        responseBody = [NSJSONSerialization dataWithJSONObject:step == 3 ? @{} : self.sample options:0 error:nil];
        XCTestExpectation *done = [self expectationWithDescription:@"response"];
        [TestWeatherClient requestArea:area completion:^(MyData *data, NSString *message) {
            XCTAssertTrue(NSThread.isMainThread);
            if (step == 1) {
                XCTAssertNil(message);
                XCTAssertEqualObjects(data.wendu, @"-3");
            } else {
                XCTAssertNil(data);
                XCTAssertGreaterThan(message.length, 0u);
            }
            [done fulfill];
        }];
        [self waitForExpectationsWithTimeout:3 handler:nil];
        MyData *cached = [ZSRHttpTool cachedWeatherForArea:area];
        if (step == 0) XCTAssertNil(cached);
        else XCTAssertEqualObjects(cached.wendu, @"-3");
    }
    [ZSRHttpTool removeCacheForArea:area];
    XCTAssertNil([ZSRHttpTool cachedWeatherForArea:area]);
}
@end

@interface WeatherRolloverTests : XCTestCase
@end

@implementation WeatherRolloverTests
- (void)testBeijingMidnightChangesTodayBeforeAnOfflineRefreshFinishes {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    NSDate *before = [iso dateFromString:@"2026-12-31T15:59:59Z"];
    NSDate *midnight = [iso dateFromString:@"2026-12-31T16:00:00Z"];
    NSDate *next = [iso dateFromString:@"2027-01-01T16:00:00Z"];
    XCTAssertEqualObjects([WeatherData nextMidnightAfter:before], midnight);
    XCTAssertEqualObjects([WeatherData nextMidnightAfter:midnight], next);
    XCTAssertEqualObjects([WeatherData forecastLabelForDate:before now:before], @"今天");
    XCTAssertNotEqualObjects([WeatherData forecastLabelForDate:before now:midnight], @"今天");
    XCTAssertEqualObjects([WeatherData forecastLabelForDate:midnight now:midnight], @"今天");
    XCTAssertTrue([WeatherData shouldRefreshSince:before now:midnight]);
}

- (void)testWeatherRefreshIntervalAndClockCorrection {
    NSDate *day = [[NSISO8601DateFormatter new] dateFromString:@"2026-12-31T04:00:00Z"];
    XCTAssertTrue([WeatherData shouldRefreshSince:nil now:day]);
    XCTAssertFalse([WeatherData shouldRefreshSince:day now:[day dateByAddingTimeInterval:599]]);
    XCTAssertTrue([WeatherData shouldRefreshSince:day now:[day dateByAddingTimeInterval:600]]);
    XCTAssertTrue([WeatherData shouldRefreshSince:day now:[day dateByAddingTimeInterval:-1]]);
}

- (void)testCityListShowsObservationTimeAndMarksCacheWithoutFetching {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    MyData *data = [MyData new];
    data.wendu = @"-2";
    data.time = [iso dateFromString:@"2026-12-31T15:45:00Z"];
    NSDate *loaded = [iso dateFromString:@"2026-12-31T15:48:00Z"];
    NSDate *midnight = [iso dateFromString:@"2026-12-31T16:00:00Z"];
    NSString *fresh = [WeatherData summaryForData:data lastSuccess:loaded now:loaded];
    XCTAssertTrue([fresh containsString:@"-2°"]);
    XCTAssertTrue([fresh containsString:@"23:45"]);
    XCTAssertFalse([fresh containsString:@"缓存"]);
    XCTAssertTrue([[WeatherData summaryForData:data lastSuccess:nil now:loaded] containsString:@"缓存"]);
    XCTAssertTrue([[WeatherData summaryForData:data lastSuccess:loaded now:[loaded dateByAddingTimeInterval:600]]
                   containsString:@"缓存"]);
    NSString *expired = [WeatherData summaryForData:data lastSuccess:loaded now:midnight];
    XCTAssertTrue([expired containsString:@"12/31 23:45"]);
    XCTAssertTrue([expired containsString:@"过期"]);
    XCTAssertEqualObjects([WeatherData summaryForData:nil lastSuccess:nil now:loaded], @"暂无天气");
}
@end
