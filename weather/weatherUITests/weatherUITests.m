#import <XCTest/XCTest.h>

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

// Run against a clean simulator. This exercises the same live service as production.
- (void)testFirstCityAndRelaunch {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.zhang.myweather.Repair"];
    [app launch];
    if ([app.buttons[@"城市管理"] waitForExistenceWithTimeout:2]) {
        [app.buttons[@"城市管理"] tap];
        [app.buttons[@"添加城市"] tap];
    }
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
    XCUIElement *search = app.searchFields.firstMatch;
    if (![search waitForExistenceWithTimeout:2]) {
        // System navigation may collapse search to the trailing edge on Duo.
        XCUIElement *button = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:@"label IN {'搜索','Search'}"]].firstMatch;
        XCTAssertTrue([button waitForExistenceWithTimeout:4]);
        [button tap];
    }
    XCTAssertTrue([search waitForExistenceWithTimeout:4]);
    [search tap];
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
