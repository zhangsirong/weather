#import <Foundation/Foundation.h>
@class ZSRArea;

NS_ASSUME_NONNULL_BEGIN
/// One account on this device, shared by the app and its widget extension.
@interface ZSRQWeather : NSObject <NSURLSessionTaskDelegate>
@property (nonatomic, readonly, copy) NSString *host;
+ (nullable instancetype)configured;
+ (nullable instancetype)providerWithHost:(NSString *)host key:(NSString *)key;
- (BOOL)save;
+ (BOOL)forget;
+ (NSURLSession *)session;
- (nullable NSURLRequest *)request:(NSString *)product area:(ZSRArea *)area;
+ (BOOL)reserve:(NSUInteger)count;
+ (NSProgress *)download:(ZSRArea *)area previous:(nullable NSData *)previous
              completion:(void (^)(NSData * _Nullable data, NSInteger status, NSError * _Nullable error))completion
    NS_SWIFT_NAME(download(_:previous:completion:));
- (NSProgress *)load:(ZSRArea *)area previous:(nullable NSData *)previous now:(NSDate *)now session:(NSURLSession *)session
          completion:(void (^)(NSData * _Nullable data, NSInteger status, NSError * _Nullable error))completion;
@end
NS_ASSUME_NONNULL_END
