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
