#import <UIKit/UIKit.h>
@class ZSREditController, ZSRPageView;
@protocol ZSREditControllerDelegate <NSObject>
- (void)editControllerView:(ZSREditController *)controller didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)editControllerView:(ZSREditController *)controller deleteRowAtIndexPath:(NSIndexPath *)indexPath;
- (void)addCityAnimated:(BOOL)animated;
@end

@interface ZSREditController : UITableViewController
@property (nonatomic, strong) NSArray<ZSRPageView *> *dataSource;
@property (nonatomic, weak) id<ZSREditControllerDelegate> delegate;
@end
