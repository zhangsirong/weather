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
    app.launchArguments = @[@"-weather.areaIDs", @"(101280601,101010100)", @"-weather.selectedID", @"101010100"];
    [app launch];
    XCUIElement *temp = app.staticTexts[@"currentTemperature"];
    XCTAssertTrue([temp waitForExistenceWithTimeout:25]);
    XCUIElement *today = app.staticTexts[@"今天"];
    XCUIElement *city = app.staticTexts[@"北京"];
    XCTAssertTrue(city.isHittable);
    XCTAssertLessThan(CGRectGetMaxY(temp.frame), CGRectGetMinY(today.frame));
    [self saveScreen:@"DuoCover"];
    device.hinge.angle = M_PI;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoOpen"];
    XCTAssertTrue(city.isHittable);
    XCTAssertGreaterThan(app.frame.size.width, 600);
    XCTAssertLessThan(CGRectGetMaxX(temp.frame), CGRectGetMinX(today.frame));
    device.hinge.angle = M_PI_2;
    [self waitForApp:app expanded:YES];
    [self saveScreen:@"DuoHalf"];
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
    XCTAssertLessThan(CGRectGetMaxY(temp.frame), CGRectGetMinY(today.frame));
    [app swipeRight];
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
    app.launchArguments = @[@"-weather.areaIDs", @"()"];
    [app launch];
    XCTAssertTrue([app.buttons[@"深圳"] waitForExistenceWithTimeout:8]);
    [[self openSearch:app] typeText:@"nanshan"];
    XCUIElement *district = app.cells[@"cn-6571327"];
    XCTAssertTrue([district waitForExistenceWithTimeout:4]);
    [self saveScreen:@"NanshanSearch"];
    [district tap];
    XCTAssertTrue([app.staticTexts[@"南山"] waitForExistenceWithTimeout:25]);
    XCTAssertTrue(app.staticTexts[@"今天"].exists);
    [self saveScreen:@"Nanshan"];
    [app terminate];
    app.launchArguments = @[@"-weather.areaIDs", @"(101010300,101071201)", @"-weather.selectedID", @"101010300"];
    [app launch];
    XCTAssertTrue([app.staticTexts[@"朝阳 · 北京"] waitForExistenceWithTimeout:25]);
    [self saveScreen:@"ChaoyangBeijing"];
    [app swipeLeft];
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

// Run against a clean simulator. This exercises the same live service as production.
- (void)testFirstCityAndRelaunch {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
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
    XCTAssertTrue(app.staticTexts[@"今天"].exists);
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
    [app swipeRight];
    XCTAssertTrue(app.staticTexts[@"深圳"].isHittable);
    [app swipeLeft];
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
