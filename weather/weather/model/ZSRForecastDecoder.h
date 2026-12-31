#import <Foundation/Foundation.h>

/// Converts the three QWeather v1 documents to the app's single atomic forecast snapshot.
@interface ZSRForecastDecoder : NSObject
+ (NSDictionary *)snapshot:(NSDictionary *)parts;
+ (NSArray<NSString *> *)attributions:(NSDictionary *)response;
+ (NSDate *)date:(id)value;
@end
