#import <UIKit/UIKit.h>
@class ZSRArea;

@interface ZSRAddCityController : UITableViewController
@property (nonatomic, copy) NSArray<NSString *> *savedIDs;
@property (nonatomic, copy) void (^onSelect)(ZSRArea *);
@end
