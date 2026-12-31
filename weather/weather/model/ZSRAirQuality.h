#import <Foundation/Foundation.h>
@class ZSRArea;

@interface ZSRAirQuality : NSObject
@property (nonatomic, readonly) NSDate *time;
@property (nonatomic, readonly) NSInteger index;
@property (nonatomic, readonly) NSString *standard;
@property (nonatomic, readonly) NSArray<NSString *> *attributions;
@property (nonatomic, readonly) NSString *category;
@property (nonatomic, readonly) NSNumber *pm25;
@property (nonatomic, readonly) NSNumber *pm10;

+ (instancetype)parse:(id)json;
- (BOOL)isStaleAt:(NSDate *)now;

// Main thread. A newer request or deletion supersedes pending work for the same city.
+ (NSURLSessionDataTask *)requestArea:(ZSRArea *)area completion:(void (^)(ZSRAirQuality *air, NSString *error))completion;
+ (ZSRAirQuality *)cachedForArea:(ZSRArea *)area;
+ (void)removeCacheForArea:(ZSRArea *)area;
@end
