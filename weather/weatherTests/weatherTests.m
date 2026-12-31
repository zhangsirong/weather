#import <XCTest/XCTest.h>
#import "ZSRArea.h"
#import "ZSRHttpTool.h"
#import "ZSRQWeather.h"
#import "ZSRForecastDecoder.h"
#import "ZSRFixtureProtocol.h"
#import "WeatherData.h"
#import "ForecastPart.h"
#import "MyData.h"
#import "ZSRPageView.h"
#import "ZSRWeatherCell.h"

// Exercise request, parsing, disk cache and retry without changing system networking.
static NSDictionary *responseBody;
static BOOL offline;
static NSMutableSet *seenProducts;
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
    NSString *part = self.request.URL.pathComponents[3];
    @synchronized (WeatherProtocol.class) { [seenProducts addObject:part]; }
    [self.client URLProtocol:self didLoadData:[NSJSONSerialization dataWithJSONObject:responseBody[part] ?: @{} options:0 error:nil]];
    [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end

@interface TestWeatherClient : ZSRHttpTool
@end
@implementation TestWeatherClient
+ (ZSRQWeather *)provider { return [ZSRQWeather providerWithHost:@"mock.re.qweatherapi.com" key:@"fixture-for-test-only"]; }
+ (NSData *)priorForArea:(ZSRArea *)area { return nil; }
+ (NSDate *)now {
    // Fixed just after the sample observation, independent of the device clock.
    return [NSDate dateWithTimeIntervalSince1970:1798599600 + 300];
}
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
    ZSRQWeather *client = TestWeatherClient.provider;
    XCTAssertNotEqualObjects([client request:@"current" area:[ZSRArea areaForID:@"101010300"]].URL,
                             [client request:@"current" area:[ZSRArea areaForID:@"101071201"]].URL);
    ZSRArea *city = [ZSRArea search:@" 深圳市 "].firstObject;
    XCTAssertEqualObjects(city.areaid, @"101280601");
    NSURL *url = [client request:@"current" area:city].URL;
    XCTAssertEqualObjects(url.scheme, @"https");
    XCTAssertTrue([url.path hasPrefix:@"/weather/v1/current/22."]);
    XCTAssertTrue([url.path containsString:@"/114."]);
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
        responseBody = step == 3 ? @{} : [ZSRFixtureProtocol forecastAt:TestWeatherClient.now];
        XCTestExpectation *done = [self expectationWithDescription:@"response"];
        [TestWeatherClient requestArea:area completion:^(MyData *data, NSString *message) {
            XCTAssertTrue(NSThread.isMainThread);
            if (step == 1) {
                XCTAssertNil(message);
                XCTAssertEqualObjects(data.wendu, @"21");
            } else {
                XCTAssertNil(data);
                XCTAssertGreaterThan(message.length, 0u);
            }
            [done fulfill];
        }];
        [self waitForExpectationsWithTimeout:3 handler:nil];
        MyData *cached = [ZSRHttpTool cachedWeatherForArea:area];
        if (step == 0) XCTAssertNil(cached);
        else XCTAssertEqualObjects(cached.wendu, @"21");
    }
    [ZSRHttpTool removeCacheForArea:area];
    XCTAssertNil([ZSRHttpTool cachedWeatherForArea:area]);
}
@end

@interface WeatherRolloverTests : XCTestCase
@end

@implementation WeatherRolloverTests
- (void)testVisiblePageDoesNotSkipRefreshAfterTheHour {
    NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
    NSDate *loaded = [iso dateFromString:@"2026-12-31T05:55:00Z"];
    NSDate *hour = [iso dateFromString:@"2026-12-31T06:00:00Z"];
    ZSRArea *area = [ZSRArea areaWithDict:@{@"areaid":NSUUID.UUID.UUIDString, @"namecn":@"测试"}];
    ZSRPageView *page = [[ZSRPageView alloc] initWithArea:area];
    [page setValue:loaded forKey:@"lastSuccess"];
    XCTAssertEqualObjects([page nextRefreshAfter:loaded], hour);
    XCTAssertEqualObjects([page nextRefreshAfter:hour], [loaded dateByAddingTimeInterval:600]);
    NSDate *airLoaded = [hour dateByAddingTimeInterval:-360];
    [page setValue:airLoaded forKey:@"airSuccess"];
    XCTAssertEqualObjects([page nextRefreshAfter:hour], [airLoaded dateByAddingTimeInterval:600]);
    [page setValue:nil forKey:@"airSuccess"];
    [page setValue:nil forKey:@"lastSuccess"];
    [page setValue:hour forKey:@"lastAttempt"];
    XCTAssertEqualObjects([page nextRefreshAfter:hour], [hour dateByAddingTimeInterval:600]);
    [page updateDaylightAt:hour];
    XCTAssertNil([page valueForKey:@"request"]);
    XCTAssertNil([page valueForKey:@"airRequest"]);
}

- (void)testStaleObservationIsMarkedEvenAfterRecentRefresh {
    NSDate *now = [[NSISO8601DateFormatter new] dateFromString:@"2026-12-31T05:55:00Z"];
    MyData *data = [MyData new];
    data.wendu = @"18";
    data.time = [now dateByAddingTimeInterval:-7200];
    XCTAssertTrue([[WeatherData summaryForData:data lastSuccess:now now:now] containsString:@"缓存已过期"]);
    XCTAssertFalse([WeatherData isObservationStale:[now dateByAddingTimeInterval:-7199] now:now]);
    XCTAssertTrue([WeatherData isObservationStale:[now dateByAddingTimeInterval:1] now:now]);
    XCTAssertTrue([WeatherData isObservationStale:nil now:now]);
}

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

@interface WeatherHourlyAndSunTests : XCTestCase
@end
@implementation WeatherHourlyAndSunTests

- (NSMutableDictionary *)forecast {
    // Beijing 2026-12-30 22:00 through 2027-01-01 21:00.
    NSMutableArray *times = [NSMutableArray array], *temps = [NSMutableArray array], *codes = [NSMutableArray array];
    for (NSInteger i = 0; i < 48; i++) {
        [times addObject:@(1798560000 + (22 + i) * 3600)];
        [temps addObject:@(i - 3.6)];
        [codes addObject:@71];
    }
    return [@{
        @"current":@{@"time":@1798639200, @"temperature_2m":@(-4), @"weather_code":@71, @"apparent_temperature":@(-6.5)},
        @"hourly":@{@"time":times, @"temperature_2m":temps, @"weather_code":codes, @"is_day":@[@0,@0],
                    @"precipitation_probability":@[@0, @54, NSNull.null]},
        @"daily":@{@"time":@[@1798560000,@1798646400], @"weather_code":@[@71,@0],
                   @"temperature_2m_min":@[@(-5),@(-3)], @"temperature_2m_max":@[@0,@2],
                   @"sunrise":@[@1798585367,@1798671787], @"sunset":@[@1798624148,@1798710584],
                   @"uv_index_max":@[@5.25,@0], @"precipitation_probability_max":@[@85,@0],
                   @"wind_speed_10m_max":@[@15.8,@0]}
    } mutableCopy];
}

- (void)testQWeatherUsesMetricV1PathsAndHeaderCredentials {
    ZSRArea *area = [ZSRArea areaForID:@"101280601"];
    for (NSString *item in @[@"current",@"daily",@"hourly",@"air"]) {
        NSURLRequest *req = [TestWeatherClient.provider request:item area:area];
        XCTAssertTrue([req.URL.host isEqual:@"mock.re.qweatherapi.com"]);
        XCTAssertFalse([req.URL.absoluteString containsString:@"fixture"]);
        XCTAssertNotNil([req valueForHTTPHeaderField:@"X-QW-Api-Key"]);
        XCTAssertEqualObjects([req valueForHTTPHeaderField:@"X-iOS-Bundle-Id"], NSBundle.mainBundle.bundleIdentifier);
        XCTAssertTrue([req.URL.query containsString:@"lang=zh"]);
        if ([item isEqual:@"daily"]) XCTAssertTrue([req.URL.query containsString:@"days=7"]);
        if ([item isEqual:@"hourly"]) XCTAssertTrue([req.URL.query containsString:@"hours=48"]);
    }
    for (NSString *host in @[@"bad.example.org", @"example.qweatherapi.com.evil.org", @"a@x.qweatherapi.com",
                             @"http://x.qweatherapi.com",@"x.qweatherapi.com?key=foo",@"",@"a.b.c.qweatherapi.com"]) {
        XCTAssertNil([ZSRQWeather providerWithHost:host key:@"fixture-for-test-only"]);
    }
    XCTAssertNil([ZSRQWeather providerWithHost:@"x.qweatherapi.com" key:@"abc\nX: foo"]);
}

- (void)testQWeatherTimeUnitsAndAttribution {
    NSDate *date = [ZSRForecastDecoder date:@"2026-12-31T02:30Z"];
    XCTAssertEqualObjects(date,[ZSRForecastDecoder date:@"2026-12-31T10:30:00+08:00"]);
    NSDictionary *fixture = [ZSRFixtureProtocol forecastAt:date];
    MyData *data = [WeatherData parse:fixture city:@"深圳"];
    XCTAssertEqualObjects(data.wendu,@"21");
    XCTAssertEqualObjects(data.currentWindSpeed,@9);
    XCTAssertEqualObjects(data.humidity,@"83");
    XCTAssertEqualObjects(data.conditions,@"多云");
    XCTAssertFalse(data.night);
    XCTAssertEqualObjects(data.hours.firstObject.rainProbability,@18);
    XCTAssertEqualObjects(data.forecast.firstObject.rainProbability,@28);
    XCTAssertEqualObjects([WeatherData localTime:data.forecast.firstObject.sunrise format:@"HH:mm"],@"06:00");
    XCTAssertEqualObjects([WeatherData localTime:data.forecast.firstObject.sunset format:@"HH:mm"],@"18:00");
    XCTAssertEqual(data.attributions.count,1u);
    XCTAssertEqual(data.forecast.count,7u);
    XCTAssertEqual([WeatherData hoursForData:data now:date].count,24u);
    for (NSString *key in @[@"current",@"daily",@"hourly"]) {
        NSMutableDictionary *bad = fixture.mutableCopy;
        bad[key] = NSNull.null;
        XCTAssertNil([WeatherData parse:bad city:@"深圳"]);
    }
    XCTAssertTrue([WeatherData parse:[ZSRFixtureProtocol forecastAt:[ZSRForecastDecoder date:@"2026-12-31T21:30+08:00"]] city:@"深圳"].night);
}

- (void)testRefreshReusesOnlyCompletePartsFromSameCity {
    ZSRArea *city = [ZSRArea areaForID:@"101280601"];
    NSDate *now = TestWeatherClient.now;
    responseBody = [ZSRFixtureProtocol forecastAt:now];
    offline = NO;
    NSArray *expected = @[@[@"current"], @[@"current",@"hourly"], @[@"current",@"daily",@"hourly"],
                          @[@"current",@"daily",@"hourly"], @[@"current",@"daily",@"hourly"]];
    for (NSInteger i=0; i<5; i++) {
        seenProducts = [NSMutableSet set];
        NSMutableDictionary *old = responseBody.mutableCopy;
        old[@"cityID"] = i==3 ? @"101010100" : city.areaid;
        old[@"hourlyAt"] = old[@"dailyAt"] = @(now.timeIntervalSince1970 - (i == 1 ? 3600 : i == 2 ? 10800 : 300));
        if (i == 4) old[@"daily"] = NSNull.null;
        NSData *prior = [NSJSONSerialization dataWithJSONObject:old options:0 error:nil];
        XCTestExpectation *done = [self expectationWithDescription:@"conditional reload"];
        [TestWeatherClient.provider load:city previous:prior now:now session:TestWeatherClient.session
            completion:^(NSData *data, NSInteger status, NSError *error) {
            XCTAssertEqual(status, 200);
            XCTAssertNotNil(data);
            XCTAssertEqualObjects(seenProducts, [NSSet setWithArray:expected[i]]);
            XCTAssertEqual([data rangeOfData:[@"fixture-for-test-only" dataUsingEncoding:NSUTF8StringEncoding]
                                    options:0 range:NSMakeRange(0,data.length)].location, NSNotFound);
            [done fulfill];
        }];
        [self waitForExpectationsWithTimeout:4 handler:nil];
    }
    seenProducts = nil;
}

- (void)testQWeatherDoesNotMislabelBadUnitsOrDistantHours {
    NSDate *date = [ZSRForecastDecoder date:@"2026-12-31T02:30Z"];
    NSMutableDictionary *fixture = [[ZSRFixtureProtocol forecastAt:date] mutableCopy];
    NSMutableDictionary *now = [fixture[@"current"] mutableCopy];
    fixture[@"current"] = now;
    now[@"temperature"] = @{@"value":@30,@"unit":@"°F"};
    XCTAssertNil([WeatherData parse:fixture city:@"深圳"]);
    now[@"temperature"] = @{@"value":@30,@"unit":@"°C"};
    now[@"humidity"] = @10;
    now[@"wind"] = @{@"speed":@{@"value":@5,@"unit":@"mph"}};
    MyData *data = [WeatherData parse:fixture city:@"深圳"];
    XCTAssertEqualObjects(data.humidity, @"—");
    XCTAssertNil(data.currentWindSpeed);
    fixture[@"currentAt"] = @(date.timeIntervalSince1970 - 86400);
    XCTAssertNil([WeatherData parse:fixture city:@"深圳"]);
    fixture[@"currentAt"] = @(date.timeIntervalSince1970);
    NSMutableArray *hours = [fixture[@"hourly"][@"hours"] mutableCopy];
    fixture[@"hourly"] = @{@"hours":hours};
    hours[1] = hours.firstObject;
    XCTAssertNil([WeatherData parse:fixture city:@"深圳"]);
}

- (void)testHourlyExtrasPreserveIndexUnitsAndZero {
    NSMutableDictionary *json = self.forecast;
    NSMutableDictionary *current = [json[@"current"] mutableCopy];
    current[@"wind_speed_10m"] = @20.5;
    json[@"current"] = current;
    NSMutableDictionary *hourly = [json[@"hourly"] mutableCopy];
    hourly[@"precipitation"] = @[@0,@0.4,NSNull.null,@(-2)];
    hourly[@"wind_speed_10m"] = @[@0,@14.7,@YES,@501];
    hourly[@"apparent_temperature"] = @[@0,@(-6.2),NSNull.null,@999];
    hourly[@"uv_index"] = @[@0,@3.1,@"2",@(-1)];
    json[@"hourly"] = hourly;
    json[@"hourly_units"] = @{@"wind_speed_10m":@"km/h", @"precipitation":@"mm",
                             @"apparent_temperature":@"°C", @"uv_index":@""};
    MyData *data = [WeatherData parse:json city:@"测试"];
    XCTAssertEqualObjects(data.currentWindSpeed, @20.5);
    XCTAssertEqualObjects(data.hours[0].precipitation, @0);
    XCTAssertEqualObjects(data.hours[0].uvIndex, @0);
    XCTAssertEqualObjects(data.hours[0].windSpeed, @0);
    XCTAssertTrue(data.hours[1].hasPrecipitation);
    XCTAssertEqualObjects(data.hours[1].windSpeed, @14.7);
    XCTAssertEqualObjects(data.hours[1].feelsLike, @(-6.2));
    XCTAssertEqualObjects(data.hours[1].precipitation, @0.4);
    XCTAssertEqualObjects(data.hours[1].uvIndex, @3.1);
    for (NSUInteger i=2; i<5; i++) {
        XCTAssertNil(data.hours[i].windSpeed);
        XCTAssertNil(data.hours[i].uvIndex);
        XCTAssertNil(data.hours[i].precipitation);
        XCTAssertNil(data.hours[i].feelsLike);
    }
    json[@"hourly_units"] = @{@"wind_speed_10m":@"mph", @"precipitation":@"inch",
                             @"apparent_temperature":@"°F", @"uv_index":@"W/m²"};
    MyData *mixed = [WeatherData parse:json city:@"测试"];
    XCTAssertEqual(mixed.hours.count, 48u);
    XCTAssertNil(mixed.hours[1].windSpeed);
    XCTAssertNil(mixed.hours[1].uvIndex);
    XCTAssertNil(mixed.hours[1].precipitation);
    XCTAssertNil(mixed.hours[1].feelsLike);
    XCTAssertEqualObjects(mixed.hours[1].rainProbability, @54);
    MyData *legacy = [WeatherData parse:self.forecast city:@"测试"];
    XCTAssertEqual(legacy.hours.count, 48u);
    XCTAssertNil(legacy.hours[0].windSpeed);
    XCTAssertNil(legacy.hours[0].precipitation);
}

- (void)testHourlyUsesEndOfPeriodAtAndBetweenWholeHours {
    MyData *data = [WeatherData parse:self.forecast city:@"测试"];
    // The 22:00 sample's 0% belongs to 21–22. At 22:00 and 22:53 use 23:00's 54%.
    for (NSDate *now in @[data.time, [data.time dateByAddingTimeInterval:53 * 60]]) {
        NSArray<ZSRHourlyForecast *> *hours = [WeatherData hoursForData:data now:now];
        XCTAssertEqual(hours.count, 24u);
        XCTAssertEqualObjects(hours.firstObject.time, [data.time dateByAddingTimeInterval:3600]);
        XCTAssertEqualObjects(hours.lastObject.time, [data.time dateByAddingTimeInterval:24 * 3600]);
        XCTAssertEqualObjects(hours.firstObject.temperature, @"-3");
        XCTAssertTrue(hours.firstObject.night);
        XCTAssertEqualObjects(hours.firstObject.conditions, @"小雪");
        XCTAssertEqualObjects(hours.firstObject.rainProbability, @54);
    }
}

- (void)testHourlyWindowRollsForwardAtBeijingMidnight {
    MyData *data = [WeatherData parse:self.forecast city:@"测试"];
    NSDate *midnight = [NSDate dateWithTimeIntervalSince1970:1798646400];
    NSArray<ZSRHourlyForecast *> *hours = [WeatherData hoursForData:data now:[midnight dateByAddingTimeInterval:-1]];
    XCTAssertEqual(hours.count, 24u);
    XCTAssertEqualObjects(hours.firstObject.time, midnight);
    XCTAssertNil(hours.firstObject.rainProbability);
    XCTAssertEqualObjects(hours.lastObject.time, [midnight dateByAddingTimeInterval:23 * 3600]);
    hours = [WeatherData hoursForData:data now:midnight];
    XCTAssertEqual(hours.count, 24u);
    XCTAssertEqualObjects(hours.firstObject.time, [midnight dateByAddingTimeInterval:3600]);
    XCTAssertEqualObjects(hours.lastObject.time, [midnight dateByAddingTimeInterval:24 * 3600]);
    NSDate *last = data.hours.lastObject.time;
    XCTAssertEqual([WeatherData hoursForData:data now:[last dateByAddingTimeInterval:-1]].count, 1u);
    XCTAssertEqual([WeatherData hoursForData:data now:last].count, 0u);
}

- (void)testSolarEventsUseTheSelectedDayAndPreserveNumericValues {
    MyData *data = [WeatherData parse:self.forecast city:@"测试"];
    ForecastPart *today = [WeatherData dayForData:data now:data.time];
    XCTAssertEqualObjects([WeatherData localTime:today.sunrise format:@"HH:mm"], @"07:02");
    XCTAssertEqualObjects([WeatherData localTime:today.sunset format:@"HH:mm"], @"17:49");
    XCTAssertEqualObjects(today.maxWind, @15.8);
    XCTAssertEqualObjects(today.uvMax, @5.25);
    XCTAssertEqualObjects(today.rainProbability, @85);
    XCTAssertEqualObjects(data.currentFeelsLike, @(-6.5));
    NSDate *midnight = [WeatherData nextMidnightAfter:data.time];
    ForecastPart *tomorrow = [WeatherData dayForData:data now:midnight];
    XCTAssertEqualObjects(tomorrow.sunrise, [NSDate dateWithTimeIntervalSince1970:1798671787]);
    XCTAssertEqualObjects(tomorrow.uvMax, @0);
    XCTAssertEqualObjects(tomorrow.rainProbability, @0);
    XCTAssertNil([WeatherData dayForData:data now:[WeatherData nextMidnightAfter:midnight]]);
}

- (void)testInvalidSlotsCannotShiftOtherHoursOrExtendTheWindow {
    NSMutableDictionary *json = self.forecast;
    NSMutableDictionary *hourly = [json[@"hourly"] mutableCopy];
    NSMutableArray *times = hourly[@"time"];
    times[1] = times[0];
    times[2] = NSNull.null;
    times[3] = @(1798646400 + 1);
    hourly[@"temperature_2m"][4] = @YES;
    hourly[@"weather_code"][5] = NSNull.null;
    hourly[@"precipitation_probability"] = @[@54, @54, @54, @54, @54, @54, @101, @0];
    json[@"hourly"] = hourly;
    MyData *data = [WeatherData parse:json city:@"测试"];
    NSArray<ZSRHourlyForecast *> *hours = [WeatherData hoursForData:data now:data.time];
    XCTAssertEqual(hours.count, 19u);
    XCTAssertNil(hours.firstObject.rainProbability);
    XCTAssertEqualObjects(hours.firstObject.time, [data.time dateByAddingTimeInterval:6 * 3600]);
    XCTAssertEqualObjects(hours.firstObject.temperature, @"2");
    XCTAssertEqualObjects(hours[1].rainProbability, @0);
    XCTAssertEqualObjects(hours.lastObject.time, [data.time dateByAddingTimeInterval:24 * 3600]);
}

- (void)testLegacyAndCorruptedExtrasDoNotDiscardDailyWeather {
    NSMutableDictionary *json = self.forecast;
    NSMutableDictionary *daily = [json[@"daily"] mutableCopy];
    [daily removeObjectsForKeys:@[@"sunrise",@"sunset",@"uv_index_max"]];
    json[@"daily"] = daily;
    [json removeObjectForKey:@"hourly"];
    MyData *legacy = [WeatherData parse:json city:@"测试"];
    XCTAssertEqual(legacy.forecast.count, 2u);
    XCTAssertEqual([WeatherData hoursForData:legacy now:legacy.time].count, 0u);
    XCTAssertNil(legacy.forecast.firstObject.sunrise);
    daily[@"sunrise"] = @[@1798624148,@1798585367]; // Inverted pair, then wrong date.
    daily[@"sunset"] = @[@1798585367, NSNull.null];
    daily[@"uv_index_max"] = @[@(-1), @YES];
    daily[@"wind_speed_10m_max"] = @[@(-1)];
    daily[@"precipitation_probability_max"] = @[@101];
    for (id bad in @[NSNull.null, @"invalid", @{@"time":@[@1]}, @{@"time":@42}]) {
        json[@"hourly"] = bad;
        MyData *data = [WeatherData parse:json city:@"测试"];
        XCTAssertEqual(data.forecast.count, 2u);
        XCTAssertEqual(data.hours.count, 0u);
        for (ForecastPart *day in data.forecast) {
            XCTAssertNil(day.sunrise);
            XCTAssertNil(day.sunset);
            XCTAssertNil(day.uvMax);
            XCTAssertNil(day.maxWind);
            XCTAssertNil(day.rainProbability);
            XCTAssertNil(day.rain);
        }
    }
}
@end

@interface WeatherProtectionTests : XCTestCase
@end

@implementation WeatherProtectionTests
- (ZSRArea *)temporaryArea {
    ZSRArea *area = [ZSRArea areaWithDict:@{@"namecn":@"测试", @"areaid":NSUUID.UUID.UUIDString}];
    [self addTeardownBlock:^{ [ZSRHttpTool removeCacheForArea:area]; }];
    return area;
}

- (NSMutableDictionary *)forecastAtAge:(NSInteger)seconds temperature:(NSNumber *)temperature days:(NSInteger)count {
    NSMutableArray *days = [NSMutableArray array], *codes = [NSMutableArray array];
    NSMutableArray *lows = [NSMutableArray array], *highs = [NSMutableArray array];
    for (NSInteger i = 0; i < count; i++) {
        [days addObject:@(1798560000 + i * 86400)];
        [codes addObject:@1];
        [lows addObject:@10];
        [highs addObject:@28];
    }
    return [@{@"current":@{@"time":@(TestWeatherClient.now.timeIntervalSince1970 - seconds),
                            @"temperature_2m":temperature, @"weather_code":@1},
              @"daily":@{@"time":days, @"temperature_2m_max":highs, @"temperature_2m_min":lows,
                          @"weather_code":codes, @"sunrise":@[NSNull.null], @"sunset":@[NSNull.null]},
              @"hourly":@{@"time":@[@1798603200], @"temperature_2m":@[@24], @"weather_code":@[@1]}} mutableCopy];
}

- (void)fetch:(NSDictionary *)payload area:(ZSRArea *)area expected:(NSString *)temperature {
    offline = NO;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:[payload[@"current"][@"time"] doubleValue]];
    NSMutableDictionary *reply = [[ZSRFixtureProtocol forecastAt:date] mutableCopy];
    NSMutableDictionary *current = [reply[@"current"] mutableCopy];
    current[@"temperature"] = @{@"value":payload[@"current"][@"temperature_2m"],@"unit":@"°C"};
    reply[@"current"] = current;
    if ([payload[@"daily"][@"time"] count] < 7) reply[@"daily"] = @{@"days":@[]};
    if (!payload[@"hourly"]) [reply removeObjectForKey:@"hourly"];
    responseBody = reply;
    XCTestExpectation *done = [self expectationWithDescription:@"Weather response"];
    [TestWeatherClient requestArea:area completion:^(MyData *data, NSString *message) {
        XCTAssertEqualObjects(data.wendu, temperature);
        XCTAssertEqual(data == nil, message.length > 0);
        [done fulfill];
    }];
    [self waitForExpectationsWithTimeout:3 handler:nil];
}

- (void)testRejectsClockSkewRollbackAndTruncationWithoutLosingCache {
    ZSRArea *city = self.temporaryArea, *other = self.temporaryArea;
    [self fetch:[self forecastAtAge:7200 temperature:@12 days:7] area:city expected:nil];
    [self fetch:[self forecastAtAge:-60 temperature:@12 days:7] area:city expected:nil];
    XCTAssertNil([ZSRHttpTool cachedWeatherForArea:city]);
    [self fetch:[self forecastAtAge:900 temperature:@22 days:7] area:city expected:@"22"];
    [self fetch:[self forecastAtAge:1800 temperature:@12 days:7] area:other expected:@"12"];
    [self fetch:[self forecastAtAge:1800 temperature:@12 days:7] area:city expected:nil];
    [self fetch:[self forecastAtAge:0 temperature:@999 days:7] area:city expected:nil];
    [self fetch:[self forecastAtAge:0 temperature:@12 days:1] area:city expected:nil];
    NSMutableDictionary *partial = [self forecastAtAge:0 temperature:@12 days:7];
    [partial removeObjectForKey:@"hourly"];
    [self fetch:partial area:city expected:nil];
    MyData *good = [ZSRHttpTool cachedWeatherForArea:city];
    XCTAssertEqualObjects(good.wendu, @"22");
    XCTAssertEqual(good.forecast.count, 7u);
    XCTAssertEqual(good.hours.count, 48u);
    [self fetch:[self forecastAtAge:900 temperature:@23 days:7] area:city expected:@"23"];
    XCTAssertEqualObjects([ZSRHttpTool cachedWeatherForArea:city].wendu, @"23");
    XCTAssertEqualObjects([ZSRHttpTool cachedWeatherForArea:other].wendu, @"12");
}

- (void)testRejectsWrongUnitsImpossibleValuesAndInvalidDaySequence {
    NSMutableDictionary *reply = [self forecastAtAge:300 temperature:@20 days:7];
    reply[@"current_units"] = @{@"temperature_2m":@"°F"};
    XCTAssertNil([WeatherData parse:reply city:@"测试"]);
    reply[@"current_units"] = @{@"temperature_2m":@"°C", @"time":@"unixtime"};
    reply[@"daily_units"] = @{@"temperature_2m_min":@"°F"};
    XCTAssertNil([WeatherData parse:reply city:@"测试"]);
    reply[@"daily_units"] = @{@"temperature_2m_min":@"°C"};
    reply[@"hourly_units"] = @{@"temperature_2m":@"°F"};
    MyData *weather = [WeatherData parse:reply city:@"测试"];
    XCTAssertEqual(weather.forecast.count, 7u);
    XCTAssertNil(weather.forecast.firstObject.sunrise);
    XCTAssertEqual(weather.hours.count, 0u);
    reply[@"daily"][@"temperature_2m_min"][0] = @(-999);
    XCTAssertNil([WeatherData parse:reply city:@"测试"]);
    reply[@"daily"][@"temperature_2m_min"][0] = @10;
    reply[@"daily"][@"time"][1] = @(1798560000 + 43200);
    XCTAssertNil([WeatherData parse:reply city:@"测试"]);
}

- (void)testDeletingCityInvalidatesPendingWeatherResponse {
    ZSRArea *area = self.temporaryArea;
    offline = NO;
    responseBody = [ZSRFixtureProtocol forecastAt:TestWeatherClient.now];
    XCTestExpectation *unexpected = [self expectationWithDescription:@"No late weather result"];
    unexpected.inverted = YES;
    [TestWeatherClient requestArea:area completion:^(MyData *data, NSString *message) { [unexpected fulfill]; }];
    [ZSRHttpTool removeCacheForArea:area];
    [self waitForExpectationsWithTimeout:0.3 handler:nil];
    XCTAssertNil([ZSRHttpTool cachedWeatherForArea:area]);
}
@end

@interface WeeklyRangeTests : XCTestCase
@end

@implementation WeeklyRangeTests
- (ForecastPart *)dayFrom:(NSInteger)low to:(NSInteger)high {
    ForecastPart *day = [ForecastPart new];
    day.day = NSDate.date;
    day.low = @(low).stringValue;
    day.high = @(high).stringValue;
    day.type = @"雷暴伴冰雹";
    day.rain = @"100%";
    day.fengxiang = @"东北风";
    day.maxWind = @27;
    day.fengli = @"27";
    return day;
}

- (void)testSharedScaleNegativeDegreesAndUniformWeekOnReuse {
    ZSRWeatherCell *cell = [[ZSRWeatherCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    ForecastPart *first = [self dayFrom:-20 to:-1];
    ForecastPart *second = [self dayFrom:-10 to:10];
    ForecastPart *third = [self dayFrom:4 to:20];
    [cell showDay:second inForecast:@[first, second, third]];
    UIView *range = cell.accessibilityElements[2];
    XCTAssertEqualObjects(range.accessibilityIdentifier, @"dayRange.1");
    XCTAssertEqualObjects(range.accessibilityLabel, @"最低温-10度，最高温10度");
    XCTAssertEqualWithAccuracy([[range valueForKey:@"start"] doubleValue], 0.25, 0.0001);
    XCTAssertEqualWithAccuracy([[range valueForKey:@"end"] doubleValue], 0.75, 0.0001);
    ForecastPart *flat = [self dayFrom:-8 to:-8];
    [cell showDay:flat inForecast:@[flat]];
    XCTAssertEqualObjects(range.accessibilityIdentifier, @"dayRange.0");
    XCTAssertEqualWithAccuracy([[range valueForKey:@"start"] doubleValue], 0.5, 0.0001);
    XCTAssertEqualWithAccuracy([[range valueForKey:@"end"] doubleValue], 0.5, 0.0001);
}

- (void)testNarrowAndLargeTextLayoutsHaveRoomForTheTemperatureStrip {
    UITraitCollection *regular = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge];
    UITraitCollection *large = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityExtraExtraLarge];
    XCTAssertGreaterThan([ZSRWeatherCell rowHeightForWidth:290 traits:regular], [ZSRWeatherCell rowHeightForWidth:430 traits:regular]);
    XCTAssertGreaterThan([ZSRWeatherCell rowHeightForWidth:430 traits:large], [ZSRWeatherCell rowHeightForWidth:430 traits:regular]);
    ForecastPart *day = [self dayFrom:-12 to:8];
    ZSRWeatherCell *cell = [[ZSRWeatherCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [cell showDay:day inForecast:@[day]];
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    [scene.keyWindow addSubview:cell];
    [self addTeardownBlock:^{ [cell removeFromSuperview]; }];
    for (UITraitCollection *traits in @[regular, large]) {
        cell.traitOverrides.preferredContentSizeCategory = traits.preferredContentSizeCategory;
        [cell updateTraitsIfNeeded];
        for (NSNumber *size in @[@290, @375, @430, @760]) {
            CGFloat width = size.doubleValue;
            cell.frame = CGRectMake(0, 0, width, [ZSRWeatherCell rowHeightForWidth:width traits:cell.traitCollection]);
            [cell layoutIfNeeded];
            UIView *range = cell.accessibilityElements[2];
            UILabel *conditions = cell.accessibilityElements[1];
            XCTAssertGreaterThan(range.bounds.size.width, 100);
            XCTAssertFalse(CGRectIntersectsRect(range.frame, conditions.frame));
            XCTAssertFalse(CGRectIntersectsRect(range.frame, [cell.accessibilityElements[3] frame]));
            if (traits == large && width <= 430) {
                XCTAssertGreaterThan(CGRectGetMinY(conditions.frame), CGRectGetMaxY([cell.accessibilityElements[0] frame]) - 1);
                XCTAssertEqualWithAccuracy(conditions.bounds.size.width, range.bounds.size.width, 0.5);
            }
        }
    }
}
@end
