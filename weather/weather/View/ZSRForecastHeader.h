#import <UIKit/UIKit.h>
@class MyData, ZSRAirQuality, ForecastPart;

@interface ZSRForecastHeader : UIView
@property (nonatomic, copy) void (^onAirRetry)(void);
@property (nonatomic, copy) void (^onDetail)(NSString *title, NSString *message);
- (void)showWeather:(MyData *)data now:(NSDate *)now;
- (void)updateLocalForecast:(MyData *)data now:(NSDate *)now;
- (void)showAir:(ZSRAirQuality *)air loading:(BOOL)loading error:(NSString *)message cached:(BOOL)cached now:(NSDate *)now;
@end
