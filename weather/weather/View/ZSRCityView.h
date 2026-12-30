#import <UIKit/UIKit.h>
@class ZSRCityView;
@protocol ZSRCityViewDelegate <NSObject>
- (void)cityView:(ZSRCityView *)cityView didClickButton:(UIButton *)button;
@end

@interface ZSRCityView : UIView
@property (nonatomic, weak) id<ZSRCityViewDelegate> delegate;
@end
