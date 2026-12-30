#import <Foundation/Foundation.h>
@class MyData;

@interface ZSRLifeIndex : NSObject
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *value;
@property (nonatomic, copy, readonly) NSString *detail;
@property (nonatomic, copy, readonly) NSString *symbolName;

+ (NSArray<ZSRLifeIndex *> *)indicesForData:(MyData *)data now:(NSDate *)now;
+ (ZSRLifeIndex *)outingForData:(MyData *)data now:(NSDate *)now;
@end
