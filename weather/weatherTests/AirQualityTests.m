#import <XCTest/XCTest.h>
#import "ZSRAirQuality.h"
#import "ZSRArea.h"
#import "MyData.h"
#import "WeatherData.h"
#import "ZSRForecastHeader.h"
#import "ZSRHourlyView.h"
#import "ZSRPageView.h"
#import "ZSRHttpTool.h"
#import "ZSRQWeather.h"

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
+ (ZSRQWeather *)provider { return [ZSRQWeather providerWithHost:@"fixture.qweatherapi.com" key:@"test-air-fixture-only"]; }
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
    return @{@"receivedAt":@(TestAir.now.timeIntervalSince1970 - age),
             @"air":@{@"indexes":@[@{@"code":@"us-epa",@"aqi":index}],
                      @"pollutants":@[@{@"code":@"pm2p5",@"concentration":@{@"value":@12.7,@"unit":@"μg/m³"}}]}};
}

- (void)testChineseIndexPreferredOverUSAndUniversal {
    for (NSNumber *value in @[@0,@50,@51,@101,@151,@201,@301,@500]) {
        ZSRAirQuality *air = [ZSRAirQuality parse:@{@"receivedAt":@1798606800,
            @"air":@{@"indexes":@[@{@"code":@"qaqi",@"aqi":@1},@{@"code":@"us-epa",@"aqi":@42},
                                 @{@"code":@"cn-mee",@"aqi":value}]}}];
        XCTAssertEqualObjects(air.standard, @"国标 AQI");
        XCTAssertEqual(air.index, value.integerValue);
        if (value.integerValue == 51) XCTAssertEqualObjects(air.category,@"良");
        if (value.integerValue == 151) XCTAssertEqualObjects(air.category,@"中度污染");
    }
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
    ZSRAirQuality *air = [ZSRAirQuality parse:@{@"receivedAt":@1798606800,
        @"air":@{@"indexes":@[@{@"code":@"us-epa",@"aqi":@50.6}],
                 @"pollutants":@[@{@"code":@"pm2p5",@"concentration":@{@"value":@(-1),@"unit":@"μg/m³"}},
                                @{@"code":@"pm10",@"concentration":@{@"value":@0,@"unit":@"μg/m3"}}]}}];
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

- (void)testUnitsMustMatchTheDisplayedAirIndexAndParticles {
    NSMutableDictionary *json = [[self payload:@42 age:0] mutableCopy];
    XCTAssertEqualObjects([ZSRAirQuality parse:json].pm25, @12.7);
    json[@"air"] = @{@"indexes":@[@{@"code":@"us-epa",@"aqi":@42}],
                     @"pollutants":@[@{@"code":@"pm2p5",@"concentration":@{@"value":@12.7,@"unit":@"mg/m³"}}]};
    XCTAssertNil([ZSRAirQuality parse:json].pm25);
    XCTAssertEqual([ZSRAirQuality parse:json].index, 42);
    json[@"air"] = @{@"indexes":@[@{@"code":@"qaqi",@"aqi":@3}]};
    XCTAssertNil([ZSRAirQuality parse:json]);
}

- (void)testStaleAirAfterTwoHoursClockChangeOrBeijingMidnight {
    ZSRAirQuality *air = [ZSRAirQuality parse:[self payload:@30 age:0]];
    XCTAssertFalse([air isStaleAt:[air.time dateByAddingTimeInterval:7199]]);
    XCTAssertTrue([air isStaleAt:[air.time dateByAddingTimeInterval:7200]]);
    XCTAssertTrue([air isStaleAt:[air.time dateByAddingTimeInterval:-1]]);
    NSDate *midnight = [[NSISO8601DateFormatter new] dateFromString:@"2026-12-30T16:00:00Z"];
    ZSRAirQuality *last = [ZSRAirQuality parse:@{@"receivedAt":@(midnight.timeIntervalSince1970 - 3600),@"air":@{@"indexes":@[@{@"code":@"cn-mee",@"aqi":@30}]}}];
    XCTAssertTrue([last isStaleAt:midnight]);
}

- (ZSRArea *)temporaryArea {
    ZSRArea *area = [ZSRArea areaWithDict:@{@"areaid":NSUUID.UUID.UUIDString, @"latitude":@22.545, @"longitude":@114.067}];
    [self addTeardownBlock:^{ [TestAir removeCacheForArea:area]; }];
    return area;
}

- (void)fetch:(ZSRArea *)area status:(NSInteger)status data:(NSDictionary *)data expected:(NSNumber *)index {
    airPayload = data[@"air"] ?: @{};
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
    XCTAssertEqualObjects(url.host, @"fixture.qweatherapi.com");
    XCTAssertTrue([url.path hasPrefix:@"/airquality/v1/current/22.5"]);
    XCTAssertTrue([url.path hasSuffix:@"/114.07"]);
    XCTAssertEqualObjects(url.query, @"lang=zh");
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
    XCTAssertEqualObjects([TestAir cachedForArea:area].time, TestAir.now);
    XCTAssertNil(([ZSRAirQuality parse:@{@"current":@{@"time":@1798606800,@"us_aqi":@20}}]));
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

- (void)testHourlyDetailsAtMidnightAndAfterGapInLegacyCache {
    ZSRHourlyView *view = [[ZSRHourlyView alloc] initWithFrame:CGRectMake(0, 0, 300, 164)];
    __block NSString *title, *detail;
    view.onDetail = ^(NSString *heading, NSString *body) { title = heading; detail = body; };
    NSDate *midnight = [NSDate dateWithTimeIntervalSince1970:1798560000];
    NSMutableArray *hours = [NSMutableArray array];
    for (NSNumber *offset in @[@0, @1, @3]) {
        ZSRHourlyForecast *item = [ZSRHourlyForecast new];
        item.time = [midnight dateByAddingTimeInterval:offset.integerValue * 3600];
        item.temperature = @"-5";
        item.conditions = @"晴";
        [hours addObject:item];
    }
    [view showHours:hours now:[midnight dateByAddingTimeInterval:-900]];
    [view layoutIfNeeded];
    UICollectionView *strip = (id)[self find:@"hourlyForecast" in:view];
    [strip layoutIfNeeded];
    XCTAssertEqual([strip numberOfItemsInSection:0], 3);
    XCTAssertTrue([[strip cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]] accessibilityActivate]);
    XCTAssertTrue([title containsString:@"今天23–24时"]);
    XCTAssertTrue([detail containsString:@"12月30日 00:00 气温 -5°C"]);
    XCTAssertTrue([detail containsString:@"降水量 暂无"]);
    XCTAssertTrue([detail containsString:@"风速 暂无"]);
    XCTAssertTrue([[strip cellForItemAtIndexPath:[NSIndexPath indexPathForItem:2 inSection:0]] accessibilityActivate]);
    XCTAssertTrue([title containsString:@"明天2–3时"]);
}

- (void)testAdviceAndLifeButtonsAdaptToWidthAndLargeText {
    NSDictionary *sample = @{@"current":@{@"temperature_2m":@11, @"time":@1798606800,
                                           @"weather_code":@63, @"apparent_temperature":@8.2},
                             @"daily":@{@"time":@[@1798560000],@"temperature_2m_max":@[@15],
                                        @"temperature_2m_min":@[@9],@"weather_code":@[@3]}};
    MyData *data = [WeatherData parse:sample city:@"测试"];
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    for (NSString *category in @[UIContentSizeCategoryLarge, UIContentSizeCategoryAccessibilityExtraLarge]) {
        ZSRForecastHeader *header = [ZSRForecastHeader new];
        [scene.keyWindow addSubview:header];
        header.traitOverrides.preferredContentSizeCategory = category;
        [header updateTraitsIfNeeded];
        XCTAssertEqualObjects(header.traitCollection.preferredContentSizeCategory, category);
        [header showWeather:data now:data.time];
        for (NSValue *size in @[[NSValue valueWithCGSize:CGSizeMake(276, 560)],
                               [NSValue valueWithCGSize:CGSizeMake(430, 820)],
                               [NSValue valueWithCGSize:CGSizeMake(768, 340)]]) {
            header.frame = (CGRect){CGPointZero, [header sizeThatFits:size.CGSizeValue]};
            [header layoutIfNeeded];
            UIView *out = [self find:@"outingAdvice" in:header];
            XCTAssertFalse(out.hidden);
            XCTAssertTrue([out.accessibilityLabel containsString:@"出行建议"]);
            XCTAssertGreaterThanOrEqual(out.bounds.size.height, 44);
            NSMutableArray<NSValue *> *frames = [NSMutableArray array];
            for (NSString *item in @[@"life.穿衣", @"life.带伞", @"life.紫外线", @"life.晾晒"]) {
                UIView *button = [self find:item in:header];
                CGRect frame = [button convertRect:button.bounds toView:header];
                XCTAssertTrue(CGRectContainsRect(header.bounds,frame));
                XCTAssertGreaterThanOrEqual(frame.size.height,44);
                XCTAssertFalse(CGRectIntersectsRect(frame,out.frame));
                for (NSValue *other in frames) XCTAssertFalse(CGRectIntersectsRect(frame,other.CGRectValue));
                [frames addObject:[NSValue valueWithCGRect:frame]];
            }
            BOOL wrapped = CGRectGetMinY(frames.lastObject.CGRectValue) > CGRectGetMinY(frames.firstObject.CGRectValue);
            XCTAssertEqual(wrapped, UIContentSizeCategoryIsAccessibilityCategory(category));
        }
        [header removeFromSuperview];
    }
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
    ZSRAirQuality *air = [ZSRAirQuality parse:@{@"receivedAt":@1798606800,@"air":@{@"indexes":@[@{@"code":@"cn-mee",@"aqi":@50}]}}];
    [header showAir:air loading:NO error:nil cached:NO now:data.time];
    XCTAssertTrue([card.accessibilityLabel containsString:@"获取 13:00"]);
    XCTAssertFalse([card.accessibilityLabel containsString:@"重试"]);
    XCTAssertEqualObjects(temperature.text, @"11°");
    [header showAir:air loading:NO error:@"网络不可用" cached:YES now:[data.time dateByAddingTimeInterval:7201]];
    XCTAssertTrue([card.accessibilityLabel containsString:@"过期"]);
    [card sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(retries, 2);
}
@end

// Test the real page transitions while controlling completion order. Neither
// suspended task is resumed, and the app's shared session is never replaced.
@interface OfflineWeatherPage : ZSRPageView
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) void (^replyAir)(ZSRAirQuality *, NSString *);
@property (nonatomic, copy) void (^replyWeather)(MyData *, NSString *);
@property (nonatomic) NSInteger airCount, weatherCount;
@end

@implementation OfflineWeatherPage
- (NSURLSessionDataTask *)requestAirWithCompletion:(void (^)(ZSRAirQuality *, NSString *))completion {
    self.airCount++;
    self.replyAir = completion;
    return [self.session dataTaskWithURL:[NSURL URLWithString:@"https://air.invalid/"]];
}
- (NSProgress *)requestWeatherWithCompletion:(void (^)(MyData *, NSString *))completion {
    self.weatherCount++;
    self.replyWeather = completion;
    return [NSProgress progressWithTotalUnitCount:1];
}
@end

@interface PartialServiceTests : XCTestCase
@property (nonatomic, strong) OfflineWeatherPage *page;
@end

@implementation PartialServiceTests
- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    ZSRArea *area = [ZSRArea areaWithDict:@{@"areaid":NSUUID.UUID.UUIDString, @"namecn":@"测试城市"}];
    self.page = [[OfflineWeatherPage alloc] initWithArea:area];
    self.page.session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    self.page.frame = CGRectMake(0, 0, 320, 510);
    [self.page refreshIfNeeded];
    [self.page layoutIfNeeded];
    XCTAssertNotNil(self.page.replyAir);
    XCTAssertNotNil(self.page.replyWeather);
}

- (void)tearDown {
    [self.page cancel];
    [self.page.session invalidateAndCancel];
    self.page = nil;
    [super tearDown];
}

- (MyData *)weatherAt:(NSDate *)time {
    NSNumber *midnight = @([WeatherData nextMidnightAfter:time].timeIntervalSince1970 - 86400);
    return [WeatherData parse:@{@"current":@{@"temperature_2m":@18, @"time":@(time.timeIntervalSince1970), @"weather_code":@3},
                                @"daily":@{@"time":@[midnight], @"temperature_2m_max":@[@20],
                                           @"temperature_2m_min":@[@10], @"weather_code":@[@3]}} city:@"测试城市"];
}

- (ZSRAirQuality *)air {
    return [ZSRAirQuality parse:@{@"receivedAt":@(NSDate.date.timeIntervalSince1970),@"air":@{@"indexes":@[@{@"code":@"cn-mee",@"aqi":@36}]}}];
}

- (UIView *)visible:(NSString *)identifier in:(UIView *)view {
    if (view.hidden) return nil;
    if ([view.accessibilityIdentifier isEqual:identifier]) return view;
    for (UIView *subview in view.subviews) {
        UIView *match = [self visible:identifier in:subview];
        if (match) return match;
    }
    return nil;
}

- (void)testAirSurvivesWeather503AndWeatherRetryDoesNotRequestAir {
    self.page.replyAir(self.air, nil);
    self.page.replyWeather(nil, [ZSRHttpTool messageForError:nil status:503]);
    [self.page layoutIfNeeded];
    UIControl *card = (UIControl *)[self visible:@"airQuality" in:self.page];
    UIButton *status = (UIButton *)[self visible:@"weatherStatus" in:self.page];
    XCTAssertTrue([status.currentTitle containsString:@"天气服务暂时不可用"]);
    XCTAssertTrue([card.accessibilityLabel containsString:@"，36，"]);
    XCTAssertNil([self visible:@"currentTemperature" in:self.page]);
    for (NSNumber *width in @[@320, @800]) {
        self.page.frame = CGRectMake(0, 0, width.doubleValue, 510);
        [self.page layoutIfNeeded];
        CGRect frame = [card convertRect:card.bounds toView:self.page];
        XCTAssertFalse(CGRectIsEmpty(frame));
        XCTAssertTrue(CGRectContainsRect(self.page.bounds, frame));
        XCTAssertFalse(CGRectIntersectsRect(frame, [status convertRect:status.bounds toView:self.page]));
    }
    [status sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(self.page.weatherCount, 2);
    XCTAssertEqual(self.page.airCount, 1);
    self.page.replyWeather([self weatherAt:NSDate.date], nil);
    [self.page layoutIfNeeded];
    XCTAssertNil([self visible:@"weatherStatus" in:self.page]);
    XCTAssertNotNil([self visible:@"currentTemperature" in:self.page]);
    XCTAssertEqual(card, [self visible:@"airQuality" in:self.page]);
}

- (void)testBothFailAndAirCanRecoverBeforeWeather {
    self.page.replyWeather(nil, @"网络不可用");
    self.page.replyAir(nil, @"空气质量暂不可用");
    [self.page layoutIfNeeded];
    UIControl *card = (UIControl *)[self visible:@"airQuality" in:self.page];
    XCTAssertTrue([card.accessibilityLabel containsString:@"点按重试"]);
    [card sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(self.page.airCount, 2);
    XCTAssertEqual(self.page.weatherCount, 1);
    self.page.replyAir(self.air, nil);
    XCTAssertTrue([card.accessibilityLabel containsString:@"获取"]);
    XCTAssertNotNil([self visible:@"weatherStatus" in:self.page]);
}

- (void)testFirstNetworkPromptDismissalRetriesBothWithoutDuplicateRequests {
    NSString *offline = [ZSRHttpTool messageForError:[NSError errorWithDomain:NSURLErrorDomain
        code:NSURLErrorDataNotAllowed userInfo:nil] status:0];
    self.page.replyWeather(nil, offline);
    self.page.replyAir(nil, @"空气质量暂不可用");
    [self.page refreshIfNeeded];
    XCTAssertEqual(self.page.weatherCount, 1);
    XCTAssertEqual(self.page.airCount, 1);
    [self.page refreshOnActivation];
    [self.page refreshOnActivation];
    XCTAssertEqual(self.page.weatherCount, 2);
    XCTAssertEqual(self.page.airCount, 2);
    self.page.replyAir(self.air, nil);
    self.page.replyWeather([self weatherAt:NSDate.date], nil);
    [self.page layoutIfNeeded];
    XCTAssertNil([self visible:@"weatherStatus" in:self.page]);
    XCTAssertTrue([[self visible:@"airQuality" in:self.page].accessibilityLabel containsString:@"获取"]);
}

- (void)testPullRefreshWaitsForBothAndPreservesAirAndExpiredWeather {
    // UIRefreshControl defers beginRefreshing when its scroll view is offscreen.
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    OfflineWeatherPage *page = self.page;
    [scene.keyWindow addSubview:page];
    [self addTeardownBlock:^{ [page removeFromSuperview]; }];
    XCTAssertNotNil(page.window);
    self.page.replyWeather(nil, @"网络不可用");
    self.page.replyAir(self.air, nil);
    [self.page layoutIfNeeded];
    UIScrollView *scroll = (UIScrollView *)[self visible:@"weatherStatus" in:self.page].superview;
    UIRefreshControl *refresh = scroll.refreshControl;
    [refresh beginRefreshing];
    XCTAssertTrue(refresh.refreshing);
    [refresh sendActionsForControlEvents:UIControlEventValueChanged];
    XCTAssertEqual(self.page.weatherCount, 2);
    XCTAssertEqual(self.page.airCount, 2);
    self.page.replyWeather([self weatherAt:[NSDate.date dateByAddingTimeInterval:-7300]], nil);
    XCTAssertTrue(refresh.refreshing);
    XCTAssertNil(self.page.lastSuccess);
    self.page.replyAir(nil, @"请求超时");
    XCTAssertFalse(refresh.refreshing);
    [self.page layoutIfNeeded];
    UIView *card = [self visible:@"airQuality" in:self.page];
    XCTAssertTrue([card.accessibilityLabel containsString:@"缓存"]);
    XCTAssertTrue([card.accessibilityLabel containsString:@"，36，"]);
    UIButton *status = (UIButton *)[self visible:@"weatherStatus" in:self.page];
    XCTAssertTrue([status.currentTitle containsString:@"过期"]);
    [status sendActionsForControlEvents:UIControlEventTouchUpInside];
    self.page.replyWeather(nil, @"请求超时");
    XCTAssertTrue([status.currentTitle containsString:@"缓存已过期"]);
    XCTAssertEqualObjects(self.page.mydata.wendu, @"18");
}

- (void)testCancelledPageIgnoresBothLateReplies {
    [self.page cancel];
    self.page.replyWeather([self weatherAt:NSDate.date], nil);
    self.page.replyAir(self.air, nil);
    XCTAssertNil(self.page.mydata);
    XCTAssertFalse([[self visible:@"airQuality" in:self.page].accessibilityLabel containsString:@"，36，"]);
}
@end
