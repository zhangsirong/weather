#import <Foundation/Foundation.h>
@class MyData, ForecastPart, ZSRHourlyForecast;

FOUNDATION_EXPORT NSTimeInterval const ZSRWeatherRefreshInterval;
FOUNDATION_EXPORT NSTimeInterval const ZSRObservationLifetime;

@interface WeatherData : NSObject
+ (MyData *)parse:(id)json city:(NSString *)name;
+ (BOOL)units:(NSDictionary *)units match:(NSDictionary<NSString *, NSString *> *)expected;
+ (NSArray<ZSRHourlyForecast *> *)hoursForData:(MyData *)data now:(NSDate *)now;
+ (ForecastPart *)dayForData:(MyData *)data now:(NSDate *)now;
+ (NSString *)iconForCondition:(NSString *)condition;
+ (NSString *)localTime:(NSDate *)date format:(NSString *)format;
+ (BOOL)isSameDay:(NSDate *)date asDate:(NSDate *)reference;
+ (NSDate *)nextMidnightAfter:(NSDate *)date;
+ (NSString *)forecastLabelForDate:(NSDate *)date now:(NSDate *)now;
+ (BOOL)shouldRefreshSince:(NSDate *)lastSuccess now:(NSDate *)now;
+ (BOOL)isObservationStale:(NSDate *)time now:(NSDate *)now;
+ (NSString *)summaryForData:(MyData *)data lastSuccess:(NSDate *)lastSuccess now:(NSDate *)now;
@end
