#import <Foundation/Foundation.h>
@class ForecastPart;

@interface MyData : NSObject
@property (nonatomic, copy) NSString *city;
@property (nonatomic, copy) NSString *wendu;
@property (nonatomic, copy) NSString *conditions;
@property (nonatomic, copy) NSString *feelsLike;
@property (nonatomic, copy) NSString *humidity;
@property (nonatomic, copy) NSString *wind;
@property (nonatomic, strong) NSDate *time;
@property (nonatomic) BOOL night;
@property (nonatomic, copy) NSArray<ForecastPart *> *forecast;
@end
