#import <Foundation/Foundation.h>
@class ForecastPart;

@interface ZSRHourlyForecast : NSObject
@property (nonatomic, strong) NSDate *time;
@property (nonatomic, copy) NSString *temperature;
@property (nonatomic, copy) NSString *conditions;
@property (nonatomic, strong) NSNumber *rainProbability;
@property (nonatomic, strong) NSNumber *precipitation; // mm during the preceding hour
@property (nonatomic, strong) NSNumber *uvIndex;       // hourly forecast
@property (nonatomic, strong) NSNumber *windSpeed;     // km/h at the end of the hour
@property (nonatomic, strong) NSNumber *feelsLike;
@property (nonatomic) BOOL hasPrecipitation;
@property (nonatomic) BOOL night;
@end

@interface MyData : NSObject
@property (nonatomic, copy) NSArray<NSString *> *attributions;
@property (nonatomic, copy) NSString *city;
@property (nonatomic, copy) NSString *wendu;
@property (nonatomic, copy) NSString *conditions;
@property (nonatomic, copy) NSString *feelsLike;
@property (nonatomic, strong) NSNumber *currentFeelsLike;
@property (nonatomic, strong) NSNumber *currentWindSpeed;
@property (nonatomic) BOOL hasPrecipitation;
@property (nonatomic, copy) NSString *humidity;
@property (nonatomic, copy) NSString *wind;
@property (nonatomic, strong) NSDate *time;
@property (nonatomic) BOOL night;
@property (nonatomic, copy) NSArray<ForecastPart *> *forecast;
@property (nonatomic, copy) NSArray<ZSRHourlyForecast *> *hours;
@end
