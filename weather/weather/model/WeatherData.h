#import <Foundation/Foundation.h>
@class MyData, ForecastPart, ZSRHourlyForecast;

FOUNDATION_EXPORT NSTimeInterval const ZSRWeatherRefreshInterval;
FOUNDATION_EXPORT NSTimeInterval const ZSRObservationLifetime;

@interface WeatherData : NSObject
+ (MyData *)parse:(id)json city:(NSString *)name;
+ (BOOL)units:(NSDictionary *)units match:(NSDictionary<NSString *, NSString *> *)expected;
+ (NSArray<ZSRHourlyForecast *> *)hoursForData:(MyData *)data now:(NSDate *)now NS_SWIFT_NAME(hours(_:now:));
+ (ForecastPart *)dayForData:(MyData *)data now:(NSDate *)now NS_SWIFT_NAME(day(_:now:));
+ (NSString *)symbolCondition:(NSString *)label NS_SWIFT_NAME(symbol(_:));
+ (NSString *)iconForCondition:(NSString *)condition;
+ (NSString *)localTime:(NSDate *)date format:(NSString *)format;
+ (BOOL)isSameDay:(NSDate *)date asDate:(NSDate *)reference;
+ (NSDate *)nextMidnightAfter:(NSDate *)date NS_SWIFT_NAME(midnight(after:));
+ (NSString *)forecastLabelForDate:(NSDate *)date now:(NSDate *)now;
+ (BOOL)shouldRefreshSince:(NSDate *)lastSuccess now:(NSDate *)now;
+ (BOOL)isObservationStale:(NSDate *)time now:(NSDate *)now NS_SWIFT_NAME(stale(_:now:));
+ (NSString *)summaryForData:(MyData *)data lastSuccess:(NSDate *)lastSuccess now:(NSDate *)now;
+ (NSString *)rejectionForWeather:(MyData *)weather previous:(MyData *)previous now:(NSDate *)now NS_SWIFT_NAME(rejection(_:previous:now:));
@end
