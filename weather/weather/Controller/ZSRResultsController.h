#import <UIKit/UIKit.h>
@class ZSRArea;
@interface ZSRResultsController : UITableViewController
@property (nonatomic, copy) NSArray<ZSRArea *> *filteredAreas;
@property (nonatomic, copy) NSArray<NSString *> *savedIDs;
@end
