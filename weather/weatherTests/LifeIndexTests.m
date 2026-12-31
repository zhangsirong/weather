#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import "ZSRLifeIndex.h"
#import "MyData.h"
#import "ForecastPart.h"

@interface LifeIndexTests : XCTestCase
@property (nonatomic, strong) NSDate *now;
@property (nonatomic, strong) MyData *data;
@property (nonatomic, strong) ForecastPart *day;
@end

@implementation LifeIndexTests
- (void)setUp {
    [super setUp];
    self.now = [[NSISO8601DateFormatter new] dateFromString:@"2026-12-31T04:00:00Z"];
    self.day = [ForecastPart new];
    self.day.day = [self.now dateByAddingTimeInterval:-12 * 3600];
    self.day.sunrise = [self.now dateByAddingTimeInterval:-6 * 3600];
    self.day.sunset = [self.now dateByAddingTimeInterval:7 * 3600];
    self.day.rainProbability = @40;
    self.day.maxWind = @16;
    self.day.uvMax = @5.6;
    self.data = [MyData new];
    self.data.time = self.now;
    self.data.currentFeelsLike = @16;
    self.data.currentWindSpeed = @4;
    self.data.forecast = @[self.day];
}

- (void)addHourlyForecast {
    NSMutableArray *hours = [NSMutableArray array];
    NSTimeInterval start = floor(self.now.timeIntervalSince1970 / 3600) * 3600;
    for (int i = 1; i <= 8; i++) {
        ZSRHourlyForecast *hour = [ZSRHourlyForecast new];
        hour.time = [NSDate dateWithTimeIntervalSince1970:start + i * 3600];
        hour.rainProbability = @0;
        hour.precipitation = @0;
        hour.windSpeed = @0;
        hour.uvIndex = @0;
        hour.conditions = @"晴";
        [hours addObject:hour];
    }
    self.data.hours = hours;
}

- (ZSRLifeIndex *)outing {
    return [ZSRLifeIndex outingForData:self.data now:self.now];
}

- (NSArray *)values {
    return [[ZSRLifeIndex indicesForData:self.data now:self.now] valueForKey:@"value"];
}

- (void)testIndexOrderAndDetailsUseTodaysValues {
    ForecastPart *other = [ForecastPart new];
    other.day = [self.day.day dateByAddingTimeInterval:-86400];
    self.data.forecast = @[other, self.day];
    NSArray<ZSRLifeIndex *> *items = [ZSRLifeIndex indicesForData:self.data now:self.now];
    XCTAssertEqualObjects([items valueForKey:@"title"], (@[@"穿衣", @"带伞", @"紫外线", @"晾晒"]));
    XCTAssertEqualObjects(self.values, (@[@"薄外套", @"可备伞", @"全天高", @"留意收衣"]));
    XCTAssertTrue([items[0].detail containsString:@"16.0°C"]);
    XCTAssertTrue([items[1].detail containsString:@"40%"]);
    XCTAssertTrue([items[2].detail containsString:@"6"]);
    XCTAssertTrue([items[3].detail containsString:@"16 km/h"]);
    for (ZSRLifeIndex *item in items) {
        XCTAssertLessThanOrEqual(item.value.length, 5u);
        XCTAssertNotNil([UIImage systemImageNamed:item.symbolName]);
    }
}

- (void)testZeroIsValidAndMissingInputsDisableOnlyAffectedIndices {
    self.data.currentFeelsLike = @0;
    self.day.uvMax = @0;
    self.day.rainProbability = @0;
    self.day.maxWind = @0;
    [self addHourlyForecast];
    XCTAssertEqualObjects(self.values, (@[@"厚外套", @"降水概率低", @"低", @"适宜晾晒"]));
    self.data.hours = nil;
    self.day.maxWind = nil;
    self.day.uvMax = nil;
    XCTAssertEqualObjects(self.values, (@[@"厚外套", @"参考全天", @"暂无", @"暂无"]));
    self.day.rainProbability = nil;
    self.day.maxWind = @40;
    XCTAssertEqualObjects(self.values, (@[@"厚外套", @"暂无", @"暂无", @"暂无"]));
    self.data.currentFeelsLike = nil;
    XCTAssertEqualObjects(self.values, (@[@"暂无", @"暂无", @"暂无", @"暂无"]));
}

- (void)testColdWindRainAndUVBoundaries {
    NSArray *temperatures = @[@(-7), @5, @15, @22, @28];
    NSArray *peaks = @[@2.4, @2.5, @6, @8, @11];
    NSArray *clothing = @[@"厚外套", @"夹克", @"薄外套", @"短袖", @"轻薄短袖"];
    NSArray *levels = @[@"低", @"中等", @"高", @"很高", @"极高"];
    [self addHourlyForecast];
    for (NSUInteger i = 0; i < temperatures.count; ++i) {
        self.data.currentFeelsLike = temperatures[i];
        self.data.hours.firstObject.uvIndex = peaks[i];
        XCTAssertEqualObjects(self.values[0], clothing[i]);
        XCTAssertEqualObjects(self.values[2], levels[i]);
    }
    self.data.hours[0].rainProbability = @30;
    XCTAssertEqualObjects(self.values[1], @"可备伞");
    XCTAssertEqualObjects(self.values[3], @"留意收衣");
    self.data.hours[0].rainProbability = @60;
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
    self.data.hours[0].rainProbability = @10;
    self.data.hours[5].windSpeed = @20;
    XCTAssertEqualObjects(self.values[3], @"留意收衣");
    self.data.hours[5].windSpeed = @30;
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
}

- (void)testPrecipitationOverridesLowForecastProbabilityOnlyWhileFresh {
    self.day.rainProbability = @0;
    [self addHourlyForecast];
    self.data.hasPrecipitation = YES;
    self.data.conditions = @"阴";
    XCTAssertTrue([self.outing.value containsString:@"当前有降水"]);
    self.data.conditions = @"毛毛雨";
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
    self.data.time = [self.now dateByAddingTimeInterval:-7200];
    XCTAssertEqualObjects(self.values[1], @"暂无");
    XCTAssertEqualObjects(self.values[3], @"暂无");
    XCTAssertTrue([self.outing.value containsString:@"过期"]);
}

- (void)testStalenessUsesBeijingMidnightAndObservationAge {
    self.data.time = [self.now dateByAddingTimeInterval:-7199];
    XCTAssertEqualObjects(self.values[0], @"薄外套");
    self.data.time = [self.now dateByAddingTimeInterval:-7200];
    NSArray *missing = @[@"暂无", @"暂无", @"暂无", @"暂无"];
    XCTAssertEqualObjects(self.values, missing);
    self.data.time = [self.now dateByAddingTimeInterval:1];
    XCTAssertEqualObjects(self.values, missing);
    self.now = self.day.day;
    self.data.time = [self.now dateByAddingTimeInterval:-1];
    XCTAssertEqualObjects(self.values, missing);
    self.data = nil;
    XCTAssertEqualObjects(self.values, missing);
}

- (void)testThreeHourTripAndSixHourDryingHaveSeparateWindows {
    self.day.rainProbability = @80;
    self.day.maxWind = @45;
    [self addHourlyForecast];
    self.data.hours[6].rainProbability = @95;
    XCTAssertEqualObjects(self.values[1], @"降水概率低");
    XCTAssertEqualObjects(self.values[3], @"适宜晾晒");
    self.data.hours[3].rainProbability = @70;
    XCTAssertEqualObjects(self.values[1], @"降水概率低");
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
    self.now = [self.now dateByAddingTimeInterval:53 * 60];
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertTrue([self.outing.value containsString:@"15–16 时"]);
    XCTAssertTrue([self.outing.value containsString:@"70%"]);
    XCTAssertTrue([self.outing.detail containsString:@"整小时"]);
}

- (void)testUseHourlyRiskAcrossMidnightWithoutSummingProbabilities {
    self.now = [self.now dateByAddingTimeInterval:11.5 * 3600];
    self.data.time = self.now;
    [self addHourlyForecast];
    self.data.hours[0].rainProbability = @25;
    self.data.hours[1].rainProbability = @25;
    self.data.hours[3].rainProbability = @35;
    self.data.hours[4].rainProbability = @100;
    XCTAssertEqualObjects(self.outing.title, @"出行建议");
    XCTAssertNotNil([UIImage systemImageNamed:self.outing.symbolName]);
    XCTAssertTrue([self.outing.value containsString:@"明天2–3 时"]);
    XCTAssertTrue([self.outing.value containsString:@"35%"]);
    XCTAssertEqualObjects(self.values[1], @"可备伞");
    XCTAssertEqualObjects(self.values[3], @"等天亮");
}

- (void)testRainAmountAndSnowCodeOverrideLowProbability {
    [self addHourlyForecast];
    self.data.hours[1].precipitation = @0.3;
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertTrue([self.outing.detail containsString:@"0.3 毫米"]);
    self.data.hours[0].hasPrecipitation = YES;
    self.data.hours[0].conditions = @"小雪";
    XCTAssertEqualObjects(self.values[1], @"注意防雪");
    XCTAssertTrue([self.outing.value containsString:@"雪"]);
    self.data.hasPrecipitation = YES;
    self.data.conditions = @"大雨";
    XCTAssertTrue([self.outing.value containsString:@"当前大雨"]);
}

- (void)testDryingStopsAtSunsetAndRequiresEnoughDaylight {
    [self addHourlyForecast];
    self.day.sunset = [self.now dateByAddingTimeInterval:2 * 3600];
    self.data.hours[2].rainProbability = @100;
    XCTAssertEqualObjects(self.values[3], @"适宜晾晒");
    self.now = [self.now dateByAddingTimeInterval:1];
    XCTAssertEqualObjects(self.values[3], @"日照不足");
    self.now = self.data.time = self.day.sunset;
    XCTAssertEqualObjects(self.values[3], @"等天亮");
    self.now = self.data.time = [self.day.sunrise dateByAddingTimeInterval:-60];
    XCTAssertEqualObjects(self.values[3], @"等天亮");
    self.day.sunrise = nil;
    XCTAssertEqualObjects(self.values[3], @"暂无");
}

- (void)testWarmClothingWindAndHourlyUVUseOnlyRelevantTimes {
    [self addHourlyForecast];
    self.now = [self.now dateByAddingTimeInterval:900];
    self.data.hours[3].windSpeed = @38;
    self.data.hours[3].feelsLike = @(-2);
    XCTAssertTrue([self.outing.detail containsString:@"均为 0%"]);
    self.data.hours[3].uvIndex = @5.6;
    XCTAssertEqualObjects(self.values[2], @"高");
    XCTAssertTrue([self.outing.value containsString:@"防晒"]);
    self.data.hours[3].uvIndex = @8;
    XCTAssertEqualObjects(self.values[0], @"薄外套");
    XCTAssertEqualObjects(self.values[2], @"很高");
    XCTAssertTrue([self.outing.value containsString:@"防晒"]);
    self.data.hours[2].feelsLike = @10;
    XCTAssertEqualObjects(self.values[0], @"夹克");
    XCTAssertTrue([self.outing.value containsString:@"转凉"]);
    self.data.currentWindSpeed = @32;
    XCTAssertEqualObjects(self.values[0], @"防风外套");
    XCTAssertTrue([self.outing.value containsString:@"防风"]);
}

- (void)testMissingIntervalsNeverMeanDryAndLegacyDataExplainsFallback {
    [self addHourlyForecast];
    self.day.rainProbability = @0;
    self.data.hours[2].windSpeed = nil;
    XCTAssertEqualObjects(self.values[1], @"降水概率低");
    XCTAssertNotEqualObjects(self.values[3], @"适宜晾晒");
    self.data.hours[1].rainProbability = nil;
    XCTAssertTrue([self.outing.detail containsString:@"昼夜两段中较高"]);
    XCTAssertEqualObjects(self.values[1], @"参考全天");
    self.data.hours = [self.data.hours subarrayWithRange:NSMakeRange(1, 7)];
    self.data.hours[0].rainProbability = @0;
    XCTAssertEqualObjects(self.values[2], @"全天高");
    XCTAssertNotEqualObjects(self.values[1], @"降水概率低");
    self.day.rainProbability = nil;
    XCTAssertEqualObjects(self.values[1], @"暂无");
    XCTAssertTrue([self.outing.value containsString:@"不足"]);
    self.data.hours[0].rainProbability = @80;
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertTrue([self.outing.detail containsString:@"已知"]);
}
@end
