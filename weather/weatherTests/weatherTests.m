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
    XCTAssertEqual(cities.count, 2565u);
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
