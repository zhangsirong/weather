#import <UIKit/UIKit.h>
@class ZSRArea, MyData;

FOUNDATION_EXPORT NSNotificationName const ZSRPageViewDidUpdateNotification;

@interface ZSRPageView : UIView
@property (nonatomic, strong, readonly) ZSRArea *area;
@property (nonatomic, strong, readonly) MyData *mydata;
@property (nonatomic, strong, readonly) NSDate *lastSuccess;
@property (nonatomic, copy) void (^onDetail)(NSString *title, NSString *message);
- (instancetype)initWithArea:(ZSRArea *)area;
- (void)refresh;
@property (nonatomic, readonly) NSArray<NSString *> *airAttributions;
- (void)refreshIfNeeded;
- (void)refreshOnActivation;
- (NSDate *)nextRefreshAfter:(NSDate *)now;
- (void)updateDaylightAt:(NSDate *)now;
- (void)cancel;
@end
