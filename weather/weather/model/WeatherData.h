#import <Foundation/Foundation.h>
@class MyData;

@interface WeatherData : NSObject
+ (MyData *)parse:(id)json city:(NSString *)name;
+ (NSString *)iconForCondition:(NSString *)condition;
+ (NSString *)localTime:(NSDate *)date format:(NSString *)format;
@end
