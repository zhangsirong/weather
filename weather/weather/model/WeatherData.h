#import <Foundation/Foundation.h>
@class MyData;

FOUNDATION_EXPORT NSTimeInterval const ZSRWeatherRefreshInterval;

@interface WeatherData : NSObject
+ (MyData *)parse:(id)json city:(NSString *)name;
+ (NSString *)iconForCondition:(NSString *)condition;
+ (NSString *)localTime:(NSDate *)date format:(NSString *)format;
+ (BOOL)isSameDay:(NSDate *)date asDate:(NSDate *)reference;
+ (NSDate *)nextMidnightAfter:(NSDate *)date;
+ (NSString *)forecastLabelForDate:(NSDate *)date now:(NSDate *)now;
+ (BOOL)shouldRefreshSince:(NSDate *)lastSuccess now:(NSDate *)now;
+ (NSString *)summaryForData:(MyData *)data lastSuccess:(NSDate *)lastSuccess now:(NSDate *)now;
@end
