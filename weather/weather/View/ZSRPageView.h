#import <UIKit/UIKit.h>
@class ZSRArea, MyData;

@interface ZSRPageView : UIView
@property (nonatomic, strong, readonly) ZSRArea *area;
@property (nonatomic, strong, readonly) MyData *mydata;
- (instancetype)initWithArea:(ZSRArea *)area;
- (void)refreshIfNeeded;
- (void)cancel;
@end
