#import <Foundation/Foundation.h>
@class ZSRArea, MyData;

@interface ZSRHttpTool : NSObject
+ (NSURLSession *)session;
// Main thread. A newer request or deletion supersedes pending work for this city.
+ (NSURLSessionDataTask *)requestArea:(ZSRArea *)area completion:(void (^)(MyData *, NSString *))completion;
+ (NSURL *)cacheURL:(ZSRArea *)area;
+ (MyData *)cachedWeatherForArea:(ZSRArea *)area;
+ (void)removeCacheForArea:(ZSRArea *)area;
+ (NSString *)messageForError:(NSError *)error status:(NSInteger)status;
@end
