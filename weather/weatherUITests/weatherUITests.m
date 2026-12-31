#import <XCTest/XCTest.h>
#import <CoreLocation/CoreLocation.h>

@interface weatherUITests : XCTestCase
@end

@implementation weatherUITests
- (BOOL)waitUntilGone:(XCUIElement *)element {
    NSPredicate *gone = [NSPredicate predicateWithFormat:@"exists == NO"];
    [self expectationForPredicate:gone evaluatedWithObject:element handler:nil];
    [self waitForExpectationsWithTimeout:4 handler:nil];
    return !element.exists;
}

- (void)saveScreen:(NSString *)name {
    XCTAttachment *shot = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    shot.name = name;
    shot.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:shot];
}

// Use the city header for paging. The hourly strip has its own horizontal gesture.
- (void)changeCity:(XCUIApplication *)app forward:(BOOL)forward {
    // The Duo cover reserves the right edge for the system status column.
    XCUIElement *city = app.staticTexts[@"weatherCity"];
    XCUICoordinate *left = [city coordinateWithNormalizedOffset:CGVectorMake(0.12, 0.65)];
    XCUICoordinate *right = [city coordinateWithNormalizedOffset:CGVectorMake(0.88, 0.65)];
    [(forward ? right : left) pressForDuration:0.06 thenDragToCoordinate:forward ? left : right];
}

#if TARGET_OS_SIMULATOR
- (void)testQWeatherSetupAndRemove {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"setup"};
    app.launchArguments = @[@"-weather.areaIDs",@"(101010100)",@"-weather.selectedID",@"101010100"];
    [app launch];
    XCUIElement *settings = app.alerts[@"设置和风天气"];
    if (![settings waitForExistenceWithTimeout:5]) {
        [app.buttons[@"数据 · 和风天气"] tap];
        [app.alerts.buttons[@"设置和风天气"] tap];
    }
    XCTAssertTrue([settings waitForExistenceWithTimeout:6]);
    XCUIElement *field = settings.secureTextFields.firstMatch;
    XCTAssertTrue([field waitForExistenceWithTimeout:5]);
    [field tap];
    [field typeText:@"simulatorfixtureonly"];
    [settings.buttons[@"保存并更新"] tap];
    XCTAssertTrue([self waitUntilGone:settings]);
    XCUIElement *air = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:
        @"identifier == 'airQuality' AND label CONTAINS '获取' AND label CONTAINS '国标'"]].firstMatch;
    XCTAssertTrue([air waitForExistenceWithTimeout:12]);
    [app terminate];
    [app launch];
    XCTAssertTrue([app.buttons[@"数据 · 和风天气"] waitForExistenceWithTimeout:8]);
    XCTAssertFalse(settings.exists);
    [app.buttons[@"数据 · 和风天气"] tap];
    [app.alerts.buttons[@"设置和风天气"] tap];
    XCTAssertTrue([settings.buttons[@"移除本机凭据"] waitForExistenceWithTimeout:6]);
    [settings.buttons[@"移除本机凭据"] tap];
    [app terminate];
    [app launch];
    XCTAssertTrue([settings waitForExistenceWithTimeout:8]);
    [settings.buttons[@"稍后"] tap];
}
#endif

- (void)testWidgetHelp {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    app.launchArguments = @[@"-weather.areaIDs", @"(101280601)", @"-weather.selectedID", @"101280601"];
    [app launch];
    XCUIElement *sources = app.buttons[@"数据 · 和风天气"];
    XCTAssertTrue([sources waitForExistenceWithTimeout:8]);
    [sources tap];
    [app.alerts.buttons[@"如何添加小组件"] tap];
    XCUIElement *help = app.alerts[@"桌面和锁屏小组件"];
    XCTAssertTrue([help waitForExistenceWithTimeout:5]);
    XCTAssertTrue([help.staticTexts matchingPredicate:[NSPredicate predicateWithFormat:
        @"label CONTAINS '无需定位' AND label CONTAINS '北京时间'"]].count > 0);
    [self saveScreen:@"WidgetHelp"];
    [help.buttons[@"关闭"] tap];
    XCTAssertTrue([self waitUntilGone:help]);
}

- (void)testHourlyAirDaylightAndLife {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    app.launchArguments = @[@"-weather.areaIDs", @"(101280601,101010100)", @"-weather.selectedID", @"101280601"];
    [app launch];
    XCTAssertTrue([app.staticTexts[@"深圳"] waitForExistenceWithTimeout:25]);
    XCUIElement *hours = app.collectionViews[@"hourlyForecast"];
    XCTAssertTrue([hours.staticTexts[@"hour.0"] waitForExistenceWithTimeout:25]);
    XCTAssertTrue([hours.staticTexts[@"hour.0"].label containsString:@"降水概率"]);
    XCUIElement *air = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:
        @"identifier == 'airQuality' AND label CONTAINS '获取'"]].firstMatch;
    XCTAssertTrue([air waitForExistenceWithTimeout:25]);
    XCTAssertTrue([air.label containsString:@"国标 AQI"]);
    XCTAssertTrue([air.label containsString:@"PM2.5"]);
    for (NSString *key in @[@"sunrise",@"sunset"]) {
        XCTAssertTrue([app.staticTexts[key].label containsString:@":"]);
    }
    [self saveScreen:@"Overview"];
    XCUIElement *advice = app.buttons[@"outingAdvice"];
    XCTAssertTrue(advice.isHittable);
    XCTAssertTrue([advice.label hasPrefix:@"出行建议，"]);
    XCTAssertFalse([advice.label containsString:@"暂无"]);
    [advice tap];
    XCTAssertTrue([app.alerts[@"出行建议"] waitForExistenceWithTimeout:5]);
    XCTAssertTrue([app.alerts.staticTexts matchingPredicate:[NSPredicate predicateWithFormat:
        @"label CONTAINS '本机估算'"]].count > 0);
    [self saveScreen:@"Outing"];
    [app.alerts.buttons[@"关闭"] tap];
    XCTAssertTrue([hours.staticTexts[@"hour.0"].label containsString:@"时至"]);
    [hours.staticTexts[@"hour.0"] tap];
    XCTAssertTrue([app.alerts.firstMatch waitForExistenceWithTimeout:5]);
    XCTAssertTrue([app.alerts.firstMatch.label containsString:@"逐时详情"]);
    for (NSString *key in @[@"体感",@"风速",@"降水量",@"降水概率"]) {
        NSPredicate *includesKey = [NSPredicate predicateWithFormat:@"label CONTAINS %@", key];
        XCTAssertTrue([app.alerts.staticTexts matchingPredicate:includesKey].count > 0);
    }
    [self saveScreen:@"HourlyDetails"];
    [app.alerts.buttons[@"关闭"] tap];
    [app.buttons[@"hourlyInfo"] tap];
    XCTAssertTrue([app.alerts[@"逐时预报说明"] waitForExistenceWithTimeout:4]);
    [self saveScreen:@"HourlyInfo"];
    [app.alerts.buttons[@"关闭"] tap];
    [air tap];
    XCTAssertTrue([app.alerts.firstMatch waitForExistenceWithTimeout:4]);
    XCTAssertTrue([app.alerts.staticTexts matchingPredicate:[NSPredicate predicateWithFormat:@"label CONTAINS 'PM10'"]].count > 0);
    [self saveScreen:@"AirDetails"];
    [app.alerts.buttons[@"关闭"] tap];
    for (NSString *item in @[@"穿衣",@"带伞",@"紫外线",@"晾晒"]) {
        XCUIElement *button = app.buttons[[@"life." stringByAppendingString:item]];
        XCTAssertTrue(button.exists);
        XCTAssertFalse([button.label containsString:@"暂无"]);
    }
    [app.buttons[@"life.紫外线"] tap];
    XCTAssertTrue([app.alerts.firstMatch waitForExistenceWithTimeout:5]);
    XCTAssertTrue([app.alerts.firstMatch.label containsString:@"紫外线"]);
    [self saveScreen:@"LifeDetails"];
    [app.alerts.buttons[@"关闭"] tap];
    if (!app.staticTexts[@"深圳"].isHittable)
        [app swipeDown];
    XCUIElement *last = hours.staticTexts[@"hour.23"];
    for (NSInteger attempt = 0; attempt < 9 && !(last.exists && last.isHittable); ++attempt)
        [hours swipeLeft];
    XCTAssertTrue(last.isHittable);
    XCTAssertTrue(app.staticTexts[@"深圳"].isHittable);
    [self saveScreen:@"HourlyEnd"];
    [self changeCity:app forward:YES];
    XCTAssertTrue([app.staticTexts[@"北京"] waitForExistenceWithTimeout:25]);
    XCTAssertTrue([hours.staticTexts[@"hour.0"] waitForExistenceWithTimeout:10]);
    XCTAssertTrue(hours.staticTexts[@"hour.0"].isHittable);
    [app swipeUp];
    XCTAssertTrue([app.staticTexts[@"今天"] waitForExistenceWithTimeout:4]);
    XCTAssertTrue(app.staticTexts[@"今天"].isHittable);
    XCTAssertTrue(app.staticTexts[@"dayRange.0"].isHittable);
    [self saveScreen:@"Week"];
}

#if TARGET_OS_SIMULATOR && __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
- (void)waitForApp:(XCUIApplication *)app expanded:(BOOL)expanded {
    NSPredicate *size = [NSPredicate predicateWithBlock:^BOOL(XCUIApplication *target, NSDictionary *bindings) {
        return (target.frame.size.width >= 600) == expanded;
    }];
    [self expectationForPredicate:size evaluatedWithObject:app handler:nil];
    [self waitForExpectationsWithTimeout:8 handler:nil];
    XCTAssertTrue([app waitForState:XCUIApplicationStateRunningForeground timeout:4]);
}

- (void)testWeatherOnDuoKeepsSelectedCityAcrossDisplays {
    XCUIDevice *device = XCUIDevice.sharedDevice;
    if (![device respondsToSelector:@selector(hinge)] || !device.hinge) {
        XCTSkip(@"Requires an iPhone Duo simulator");
        return;
    }
    self.continueAfterFailure = NO;
    device.orientation = UIDeviceOrientationPortrait;
    device.hinge.angle = 0;
    [self addTeardownBlock:^{
        device.orientation = UIDeviceOrientationPortrait;
        device.hinge.angle = 0;
    }];
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    app.launchArguments = @[@"-weather.areaIDs", @"(101280601,101010100)", @"-weather.selectedID", @"101010100"];
    [app launch];
    XCUIElement *temp = app.staticTexts[@"currentTemperature"];
    XCTAssertTrue([temp waitForExistenceWithTimeout:25]);
    XCUIElement *today = app.staticTexts[@"今天"];
    XCUIElement *city = app.staticTexts[@"北京"];
    XCTAssertTrue(city.isHittable);
    XCUIElement *strip = app.collectionViews[@"hourlyForecast"];
    XCTAssertTrue([strip waitForExistenceWithTimeout:20]);
    XCTAssertLessThan(CGRectGetMaxY(temp.frame), CGRectGetMinY(strip.frame));
    [self saveScreen:@"DuoCover"];
    [app swipeUp];
    XCTAssertTrue(today.isHittable);
    [self saveScreen:@"DuoCoverWeek"];
    device.hinge.angle = M_PI;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoOpen"];
    XCTAssertTrue(city.isHittable);
    XCTAssertGreaterThan(app.frame.size.width, 600);
    XCTAssertLessThan(CGRectGetMaxX(temp.frame), CGRectGetMinX(today.frame));
    device.hinge.angle = M_PI_2;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoHalf"];
    XCTAssertTrue(strip.staticTexts[@"hour.0"].isHittable);
    XCTAssertTrue(app.buttons[@"outingAdvice"].isHittable);
    XCTAssertTrue(app.buttons[@"airQuality"].exists);
    XCTAssertTrue(app.buttons[@"life.穿衣"].exists);
    XCTAssertLessThan(CGRectGetMaxX(temp.frame), CGRectGetMinX(today.frame));
    XCTAssertTrue(city.isHittable);
    XCTAssertTrue(today.isHittable);
    device.orientation = UIDeviceOrientationLandscapeLeft;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoSide"];
    XCTAssertLessThan(CGRectGetMaxY(temp.frame), CGRectGetMinY(today.frame));
    XCTAssertTrue(city.isHittable);
    XCTAssertTrue(today.isHittable);
    device.orientation = UIDeviceOrientationPortrait;
    device.hinge.angle = 0;
    [self waitForApp:app expanded:NO];
    XCTAssertTrue(city.isHittable);
    XCTAssertLessThan(app.frame.size.width, 600);
    XCTAssertTrue(strip.staticTexts[@"hour.0"].isHittable);
    XCTAssertLessThan(CGRectGetMaxY(temp.frame), CGRectGetMinY(strip.frame));
    [self changeCity:app forward:NO];
    XCTAssertTrue([app.staticTexts[@"深圳"] waitForExistenceWithTimeout:20]);
    XCTAssertTrue(app.staticTexts[@"深圳"].isHittable);
    [app.buttons[@"城市管理"] tap];
    [app.buttons[@"添加城市"] tap];
    device.hinge.angle = M_PI;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoCities"];
    XCTAssertEqualWithAccuracy(CGRectGetMinY(app.buttons[@"定位"].frame), CGRectGetMinY(app.buttons[@"广州"].frame), 2);
}
#endif

- (XCUIElement *)openSearch:(XCUIApplication *)app {
    XCUIElement *search = app.searchFields.firstMatch;
    if (![search waitForExistenceWithTimeout:2]) {
        // System navigation may collapse search to the trailing edge on Duo.
        XCUIElement *button = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:@"label IN {'搜索','Search'}"]].firstMatch;
        XCTAssertTrue([button waitForExistenceWithTimeout:4]);
        [button tap];
    }
    XCTAssertTrue([search waitForExistenceWithTimeout:4]);
    [search tap];
    return search;
}

- (void)testDistrictAndDuplicateNames {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    app.launchArguments = @[@"-weather.areaIDs", @"()"];
    [app launch];
    XCTAssertTrue([app.buttons[@"深圳"] waitForExistenceWithTimeout:8]);
    [[self openSearch:app] typeText:@"nanshan"];
    XCUIElement *district = app.cells[@"cn-6571327"];
    XCTAssertTrue([district waitForExistenceWithTimeout:4]);
    [self saveScreen:@"NanshanSearch"];
    [district tap];
    XCTAssertTrue([app.staticTexts[@"南山"] waitForExistenceWithTimeout:25]);
    XCTAssertTrue(app.staticTexts[@"七日预报"].exists);
    if (!app.staticTexts[@"今天"].exists || !app.staticTexts[@"今天"].isHittable) [app swipeUp];
    XCTAssertTrue(app.staticTexts[@"今天"].isHittable);
    [self saveScreen:@"Nanshan"];
    [app terminate];
    app.launchArguments = @[@"-weather.areaIDs", @"(101010300,101071201)", @"-weather.selectedID", @"101010300"];
    [app launch];
    XCTAssertTrue([app.staticTexts[@"朝阳 · 北京"] waitForExistenceWithTimeout:25]);
    [self saveScreen:@"ChaoyangBeijing"];
    [self changeCity:app forward:YES];
    XCTAssertTrue([app.staticTexts[@"朝阳 · 辽宁"] waitForExistenceWithTimeout:25]);
    [self saveScreen:@"ChaoyangLiaoning"];
    [app.buttons[@"城市管理"] tap];
    XCTAssertTrue([app.cells[@"101071201"] waitForExistenceWithTimeout:5]);
    XCTAssertTrue([app.staticTexts matchingPredicate:[NSPredicate predicateWithFormat:@"label CONTAINS '北京时间'"]].count >= 2);
    [self saveScreen:@"BothCities"];
}

#if TARGET_OS_SIMULATOR
// Reset permission only for the isolated test app in the simulator.
- (void)testOptionalLocationAllowsManualFallbackAndLocalSuggestion {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    XCUIApplication *system = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.apple.springboard"];
    app.launchArguments = @[@"-weather.areaIDs", @"()"];
    XCUIDevice *device = XCUIDevice.sharedDevice;
    XCUILocation *previous = device.location;
    [self addTeardownBlock:^{
        device.location = previous;
        [app resetAuthorizationStatusForResource:XCUIProtectedResourceLocation];
    }];
    device.location = [[XCUILocation alloc] initWithLocation:[[CLLocation alloc] initWithLatitude:22.564 longitude:113.953]];
    for (NSNumber *grant in @[@NO, @YES]) {
        [app resetAuthorizationStatusForResource:XCUIProtectedResourceLocation];
        [app launch];
        XCTAssertTrue([app.buttons[@"定位"] waitForExistenceWithTimeout:8]);
        [app.buttons[@"定位"] tap];
        XCUIElement *alert = system.alerts.firstMatch;
        XCTAssertTrue([alert waitForExistenceWithTimeout:8]);
        NSPredicate *choice = grant.boolValue ?
            [NSPredicate predicateWithFormat:@"label CONTAINS[c] 'While Using' OR label CONTAINS '使用App期间' OR label CONTAINS '使用 App 期间'"] :
            [NSPredicate predicateWithFormat:@"label IN %@", @[@"Don’t Allow", @"Don't Allow", @"不允许"]];
        XCUIElement *button = [alert.buttons matchingPredicate:choice].firstMatch;
        XCTAssertTrue([button waitForExistenceWithTimeout:4], @"%@", alert.debugDescription);
        [button tap];
        if (grant.boolValue) {
            XCTAssertTrue([app.buttons[@"查看天气"] waitForExistenceWithTimeout:18]);
            [self saveScreen:@"Nearby"];
            [app.buttons[@"查看天气"] tap];
            XCTAssertTrue([app.staticTexts[@"currentTemperature"] waitForExistenceWithTimeout:25]);
        } else {
            XCTAssertTrue([app.buttons[@"手动选择"] waitForExistenceWithTimeout:8]);
            XCTAssertFalse(app.buttons[@"查看天气"].exists);
            [self saveScreen:@"LocationDenied"];
            [app.buttons[@"手动选择"] tap];
            [app.buttons[@"深圳"] tap];
            XCTAssertTrue([app.staticTexts[@"深圳"] waitForExistenceWithTimeout:25]);
        }
        [app terminate];
    }
}
#endif

// A clean simulator uses the same request and parsing path with deterministic v1 responses.
- (void)testFirstCityAndRelaunch {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    app.launchEnvironment = @{@"PIG_FIXTURE":@"1"};
    app.launchArguments = @[@"-weather.areaIDs", @"()"];
    [app launch];
    app.launchArguments = @[];
    XCTAssertTrue([app.buttons[@"深圳"] waitForExistenceWithTimeout:6]);
    XCTAssertLessThanOrEqual(CGRectGetMaxX(app.buttons[@"上海"].frame), CGRectGetMaxX(app.frame));
    [self saveScreen:@"Cities"];
    [app.buttons[@"深圳"] tap];
    XCTAssertTrue([app.staticTexts[@"currentTemperature"] waitForExistenceWithTimeout:25]);
    XCTAssertTrue([app.staticTexts[@"currentTemperature"].label containsString:@"°"]);
    XCTAssertTrue(app.staticTexts[@"深圳"].exists);
    XCTAssertTrue(app.staticTexts[@"七日预报"].exists);
    if (!app.staticTexts[@"今天"].exists || !app.staticTexts[@"今天"].isHittable) [app swipeUp];
    XCTAssertTrue(app.staticTexts[@"今天"].isHittable);
    [self saveScreen:@"Shenzhen"];
    [app terminate];
    [app launch];
    XCTAssertTrue([app.staticTexts[@"深圳"] waitForExistenceWithTimeout:8]);
    XCTAssertTrue([app.staticTexts[@"currentTemperature"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"城市管理"] tap];
    [app.buttons[@"添加城市"] tap];
    XCUIElement *search = [self openSearch:app];
    [search typeText:@"beijing"];
    XCUIElement *beijing = app.cells[@"101010100"];
    XCTAssertTrue([beijing waitForExistenceWithTimeout:5]);
    [self saveScreen:@"Search"];
    [beijing tap];
    XCTAssertTrue([app.staticTexts[@"北京"] waitForExistenceWithTimeout:20]);
    XCTAssertTrue([app.staticTexts[@"currentTemperature"] waitForExistenceWithTimeout:20]);
    [self saveScreen:@"Beijing"];
    [self changeCity:app forward:NO];
    XCTAssertTrue(app.staticTexts[@"深圳"].isHittable);
    [self changeCity:app forward:YES];
    XCTAssertTrue(app.staticTexts[@"北京"].isHittable);
    [app.buttons[@"城市管理"] tap];
    [self saveScreen:@"Manage"];
    XCUIElement *row = app.cells[@"101010100"];
    [row swipeLeft];
    XCUIElement *remove = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:@"label IN {'删除','Delete'}"]].firstMatch;
    XCTAssertTrue([remove waitForExistenceWithTimeout:3]);
    [remove tap];
    XCTAssertTrue([self waitUntilGone:row]);
    XCTAssertTrue([app.cells[@"101280601"] waitForExistenceWithTimeout:5]);
    [app.cells[@"101280601"] tap];
    XCTAssertTrue([app.staticTexts[@"深圳"] waitForExistenceWithTimeout:6]);
}
@end
