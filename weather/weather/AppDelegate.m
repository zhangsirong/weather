#import "AppDelegate.h"
#import "ZSRMainViewController.h"

@implementation AppDelegate
@end

@implementation WeatherSceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    ZSRMainViewController *main = [ZSRMainViewController new];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:main];
    self.window.rootViewController = navigation;
    [self.window makeKeyAndVisible];
}
@end
