#import <UIKit/UIKit.h>
@class ZSRArea, MyData;

FOUNDATION_EXPORT NSNotificationName const ZSRPageViewDidUpdateNotification;

@interface ZSRPageView : UIView
@property (nonatomic, strong, readonly) ZSRArea *area;
@property (nonatomic, strong, readonly) MyData *mydata;
@property (nonatomic, strong, readonly) NSDate *lastSuccess;
- (instancetype)initWithArea:(ZSRArea *)area;
- (void)refreshIfNeeded;
- (void)refreshOnActivation;
- (void)cancel;
@end
