#import <UIKit/UIKit.h>
@class ZSRHourlyForecast;

@interface ZSRHourlyView : UIView
- (void)showHours:(NSArray<ZSRHourlyForecast *> *)hours now:(NSDate *)now;
@end
