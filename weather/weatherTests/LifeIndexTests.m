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
    self.day.rainProbability = @40;
    self.day.maxWind = @16;
    self.day.uvMax = @5.6;
    self.data = [MyData new];
    self.data.time = self.now;
    self.data.currentFeelsLike = @16;
    self.data.forecast = @[self.day];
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
    XCTAssertEqualObjects(self.values, (@[@"薄外套", @"可备伞", @"高", @"留意收衣"]));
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
    XCTAssertEqualObjects(self.values, (@[@"厚外套", @"降水概率低", @"低", @"适宜晾晒"]));
    self.day.maxWind = nil;
    self.day.uvMax = nil;
    XCTAssertEqualObjects(self.values, (@[@"厚外套", @"降水概率低", @"暂无", @"暂无"]));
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
    for (NSUInteger i = 0; i < temperatures.count; ++i) {
        self.data.currentFeelsLike = temperatures[i];
        self.day.uvMax = peaks[i];
        XCTAssertEqualObjects(self.values[0], clothing[i]);
        XCTAssertEqualObjects(self.values[2], levels[i]);
    }
    self.day.rainProbability = @30;
    XCTAssertEqualObjects(self.values[1], @"可备伞");
    XCTAssertEqualObjects(self.values[3], @"留意收衣");
    self.day.rainProbability = @60;
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
    self.day.rainProbability = @10;
    self.day.maxWind = @20;
    XCTAssertEqualObjects(self.values[3], @"留意收衣");
    self.day.maxWind = @30;
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
}

- (void)testPrecipitationOverridesLowForecastProbabilityOnlyWhileFresh {
    self.day.rainProbability = @0;
    self.data.hasPrecipitation = YES;
    self.data.conditions = @"毛毛雨";
    XCTAssertEqualObjects(self.values[1], @"建议带伞");
    XCTAssertEqualObjects(self.values[3], @"室内晾晒");
    self.data.time = [self.now dateByAddingTimeInterval:-7200];
    XCTAssertEqualObjects(self.values[1], @"降水概率低");
    XCTAssertEqualObjects(self.values[3], @"适宜晾晒");
}

- (void)testStalenessUsesBeijingMidnightAndObservationAge {
    self.data.time = [self.now dateByAddingTimeInterval:-7199];
    XCTAssertEqualObjects(self.values[0], @"薄外套");
    self.data.time = [self.now dateByAddingTimeInterval:-7200];
    XCTAssertEqualObjects(self.values, (@[@"暂无", @"可备伞", @"高", @"留意收衣"]));
    NSArray *missing = @[@"暂无", @"暂无", @"暂无", @"暂无"];
    self.data.time = [self.now dateByAddingTimeInterval:1];
    XCTAssertEqualObjects(self.values, missing);
    self.now = self.day.day;
    self.data.time = [self.now dateByAddingTimeInterval:-1];
    XCTAssertEqualObjects(self.values, missing);
    self.data = nil;
    XCTAssertEqualObjects(self.values, missing);
}
@end
