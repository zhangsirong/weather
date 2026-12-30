#import <UIKit/UIKit.h>
@class ZSRHourlyForecast;

@interface ZSRHourlyView : UIView
@property (nonatomic, copy) void (^onDetail)(NSString *title, NSString *message);
- (void)showHours:(NSArray<ZSRHourlyForecast *> *)hours now:(NSDate *)now;
@end
