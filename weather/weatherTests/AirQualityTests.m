#import <XCTest/XCTest.h>
#import "ZSRAirQuality.h"
#import "ZSRArea.h"
#import "MyData.h"
#import "WeatherData.h"
#import "ZSRForecastHeader.h"

static NSDictionary *airPayload;
static NSInteger airStatus;

@interface AirProtocol : NSURLProtocol
@end

@implementation AirProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request { return YES; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    if (!airStatus) {
        [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain
            code:NSURLErrorNotConnectedToInternet userInfo:nil]];
        return;
    }
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL
        statusCode:airStatus HTTPVersion:nil headerFields:nil];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:[NSJSONSerialization dataWithJSONObject:airPayload options:0 error:nil]];
    [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end

@interface TestAir : ZSRAirQuality
@end

@implementation TestAir
+ (NSDate *)now {
    return [[NSISO8601DateFormatter new] dateFromString:@"2026-12-30T05:30:00Z"];
}
+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.protocolClasses = @[AirProtocol.class];
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}
@end

@interface AirQualityTests : XCTestCase
@end

@implementation AirQualityTests

- (NSDictionary *)payload:(id)index age:(NSInteger)age {
    return @{@"current":@{@"time":@(TestAir.now.timeIntervalSince1970 - age),
                            @"us_aqi":index, @"pm2_5":@12.7, @"pm10":NSNull.null}};
}

- (void)testUSAQICategoriesAndMissingPM {
    NSArray *boundaries = @[@0,@50,@51,@100,@101,@150,@151,@200,@201,@300,@301,@500];
    NSArray *bands = @[@"优",@"中等",@"对敏感人群不健康",@"不健康",@"很不健康",@"危险"];
    for (NSUInteger i = 0; i < boundaries.count; i++) {
        ZSRAirQuality *air = [ZSRAirQuality parse:[self payload:boundaries[i] age:1800]];
        XCTAssertEqualObjects(air.category, bands[i / 2]);
        XCTAssertEqualObjects(air.pm25, @12.7);
        XCTAssertNil(air.pm10);
    }
    ZSRAirQuality *air = [ZSRAirQuality parse:@{@"current":@{@"time":@1798606800, @"us_aqi":@50.6,
                                                              @"pm2_5":@(-1), @"pm10":@0}}];
    XCTAssertEqual(air.index, 51);
    XCTAssertNil(air.pm25);
    XCTAssertEqualObjects(air.pm10, @0);
}

- (void)testMalformedAirIsNeverCleanAir {
    for (id bad in @[NSNull.null, @NO, @(-1), @501, @"42", @[]]) {
        XCTAssertNil([ZSRAirQuality parse:[self payload:bad age:1800]]);
    }
    for (id bad in @[@{}, NSNull.null, @{@"current":NSNull.null}, @{@"current":@{@"us_aqi":@0}},
                      @{@"current":@{@"time":@1798606800000,@"us_aqi":@30}}]) {
        XCTAssertNil([ZSRAirQuality parse:bad]);
    }
}

- (void)testStaleAirAfterTwoHoursClockChangeOrBeijingMidnight {
    ZSRAirQuality *air = [ZSRAirQuality parse:[self payload:@30 age:0]];
    XCTAssertFalse([air isStaleAt:[air.time dateByAddingTimeInterval:7199]]);
    XCTAssertTrue([air isStaleAt:[air.time dateByAddingTimeInterval:7200]]);
    XCTAssertTrue([air isStaleAt:[air.time dateByAddingTimeInterval:-1]]);
    NSDate *midnight = [[NSISO8601DateFormatter new] dateFromString:@"2026-12-30T16:00:00Z"];
    ZSRAirQuality *last = [ZSRAirQuality parse:@{@"current":@{@"time":@(midnight.timeIntervalSince1970 - 3600),@"us_aqi":@30}}];
    XCTAssertTrue([last isStaleAt:midnight]);
}

- (ZSRArea *)temporaryArea {
    ZSRArea *area = [ZSRArea areaWithDict:@{@"areaid":NSUUID.UUID.UUIDString, @"latitude":@22.545, @"longitude":@114.067}];
    [self addTeardownBlock:^{ [TestAir removeCacheForArea:area]; }];
    return area;
}

- (void)fetch:(ZSRArea *)area status:(NSInteger)status data:(NSDictionary *)data expected:(NSNumber *)index {
    airPayload = data;
    airStatus = status;
    XCTestExpectation *done = [self expectationWithDescription:@"Air response"];
    NSURLSessionDataTask *task = [TestAir requestArea:area completion:^(ZSRAirQuality *air, NSString *error) {
        XCTAssertTrue(NSThread.isMainThread);
        if (index) {
            XCTAssertNotNil(air);
            XCTAssertEqual(air.index, index.integerValue);
            XCTAssertNil(error);
        } else {
            XCTAssertNil(air);
            XCTAssertGreaterThan(error.length, 0u);
        }
        [done fulfill];
    }];
    NSURL *url = task.originalRequest.URL;
    XCTAssertEqualObjects(url.scheme, @"https");
    XCTAssertEqualObjects(url.host, @"air-quality-api.open-meteo.com");
    XCTAssertEqualObjects(url.path, @"/v1/air-quality");
    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    for (NSURLQueryItem *item in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems)
        params[item.name] = item.value;
    XCTAssertEqualObjects(params, (@{@"latitude":@"22.545", @"longitude":@"114.067", @"current":@"us_aqi,pm2_5,pm10",
                                      @"timeformat":@"unixtime", @"timezone":@"Asia/Shanghai"}));
    [self waitForExpectationsWithTimeout:3 handler:nil];
}

- (void)testAirCacheSurvivesErrorsAndRejectsOlderResponses {
    ZSRArea *area = self.temporaryArea;
    ZSRArea *other = self.temporaryArea;
    [self fetch:area status:200 data:[self payload:@55 age:1800] expected:@55];
    XCTAssertNil([TestAir cachedForArea:other]);
    [self fetch:other status:200 data:[self payload:@70 age:1800] expected:@70];
    [self fetch:area status:0 data:@{} expected:nil];
    [self fetch:area status:429 data:[self payload:@20 age:1800] expected:nil];
    [self fetch:area status:200 data:[self payload:NSNull.null age:1800] expected:nil];
    [self fetch:area status:200 data:[self payload:@20 age:5400] expected:nil];
    [self fetch:area status:200 data:[self payload:@20 age:9000] expected:nil];
    [self fetch:area status:200 data:[self payload:@20 age:-1800] expected:nil];
    XCTAssertEqual([TestAir cachedForArea:area].index, 55);
    [self fetch:area status:200 data:[self payload:@60 age:1800] expected:@60];
    XCTAssertEqual([TestAir cachedForArea:area].index, 60);
    [TestAir removeCacheForArea:area];
    XCTAssertNil([TestAir cachedForArea:area]);
    XCTAssertEqual([TestAir cachedForArea:other].index, 70);
}

- (void)testRemovingCityInvalidatesPendingAirRequest {
    ZSRArea *area = self.temporaryArea;
    airPayload = [self payload:@80 age:1800];
    airStatus = 200;
    XCTestExpectation *unexpected = [self expectationWithDescription:@"No late air result"];
    unexpected.inverted = YES;
    [TestAir requestArea:area completion:^(ZSRAirQuality *air, NSString *error) { [unexpected fulfill]; }];
    [TestAir removeCacheForArea:area];
    [self waitForExpectationsWithTimeout:0.3 handler:nil];
    XCTAssertNil([TestAir cachedForArea:area]);
}
@end

@interface WeatherPanelTests : XCTestCase
@end

@implementation WeatherPanelTests
- (UIView *)find:(NSString *)identifier in:(UIView *)view {
    if ([view.accessibilityIdentifier isEqual:identifier]) return view;
    for (UIView *subview in view.subviews) {
        UIView *found = [self find:identifier in:subview];
        if (found) return found;
    }
    return nil;
}

- (void)testLegacyWeatherRemainsWhenAirIsOfflineAndCanRetryIndependently {
    NSDictionary *old = @{@"current":@{@"temperature_2m":@11, @"time":@1798606800, @"weather_code":@3},
                          @"daily":@{@"time":@[@1798560000],@"temperature_2m_max":@[@15],
                                     @"temperature_2m_min":@[@9],@"weather_code":@[@3]}};
    MyData *data = [WeatherData parse:old city:@"深圳"];
    ZSRForecastHeader *header = [[ZSRForecastHeader alloc] initWithFrame:CGRectMake(0,0,320,620)];
    [header showWeather:data now:data.time];
    [header showAir:nil loading:NO error:@"空气质量暂不可用" cached:NO now:data.time];
    [header layoutIfNeeded];
    UIControl *card = (UIControl *)[self find:@"airQuality" in:header];
    __block int retries = 0;
    header.onAirRetry = ^{ retries++; };
    XCTAssertTrue([card.accessibilityLabel containsString:@"点按重试"]);
    XCTAssertTrue([self find:@"hourlyForecast" in:header].hidden);
    XCTAssertEqualObjects([self find:@"sunrise" in:header].accessibilityLabel, @"日出 —");
    XCTAssertEqualObjects([self find:@"life.紫外线" in:header].accessibilityLabel, @"紫外线，暂无");
    [card sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(retries, 1);
    UILabel *temperature = (UILabel *)[self find:@"currentTemperature" in:header];
    XCTAssertEqualObjects(temperature.text, @"11°");
    ZSRAirQuality *air = [ZSRAirQuality parse:@{@"current":@{@"us_aqi":@50,@"time":@1798606800}}];
    [header showAir:air loading:NO error:nil cached:NO now:data.time];
    XCTAssertTrue([card.accessibilityLabel containsString:@"模型估算 13:00"]);
    XCTAssertFalse([card.accessibilityLabel containsString:@"重试"]);
    XCTAssertEqualObjects(temperature.text, @"11°");
    [header showAir:air loading:NO error:@"网络不可用" cached:YES now:[data.time dateByAddingTimeInterval:7201]];
    XCTAssertTrue([card.accessibilityLabel containsString:@"过期"]);
    [card sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(retries, 2);
}
@end
