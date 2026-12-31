#if DEBUG
#import <Foundation/Foundation.h>
#import "WeatherData.h"

@interface ZSRFixtureProtocol : NSURLProtocol
+ (NSDictionary *)forecastAt:(NSDate *)date;
@end

#endif
