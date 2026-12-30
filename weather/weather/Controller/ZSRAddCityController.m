#import "ZSRAddCityController.h"
#import "ZSRResultsController.h"
#import "ZSRArea.h"
#import "ZSRCityView.h"
#import <CoreLocation/CoreLocation.h>

@interface ZSRAddCityController () <UISearchResultsUpdating, UISearchBarDelegate, ZSRCityViewDelegate, CLLocationManagerDelegate>
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) ZSRResultsController *resultsController;
@property (nonatomic, strong) ZSRCityView *cityView;
@property (nonatomic, strong) UILabel *notice, *heading;
@property (nonatomic, strong) CLLocationManager *locator;
@property (nonatomic) BOOL locating;
@end

@implementation ZSRAddCityController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"添加城市";
    self.navigationItem.hidesBackButton = !self.savedIDs.count;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = UIColor.systemBackgroundColor;
    self.definesPresentationContext = YES;
    self.resultsController = [ZSRResultsController new];
    self.resultsController.savedIDs = self.savedIDs;
    self.resultsController.tableView.delegate = self;
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:self.resultsController];
    self.searchController.searchResultsUpdater = self;
    self.searchController.searchBar.placeholder = @"输入城市中文或拼音";
    self.searchController.searchBar.delegate = self;
    self.navigationItem.searchController = self.searchController;
    if (@available(iOS 16.0, *)) self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 594)];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, 10, 220, 36)];
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    label.text = @"快速添加";
    self.heading = label;
    [header addSubview:label];
    self.cityView = [[ZSRCityView alloc] initWithFrame:CGRectZero];
    self.cityView.delegate = self;
    [header addSubview:self.cityView];
    UILabel *notice = [[UILabel alloc] initWithFrame:CGRectZero];
    self.notice = notice;
    notice.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    notice.textColor = UIColor.secondaryLabelColor;
    notice.numberOfLines = 0;
    notice.text = @"选城后向 Open-Meteo 查询该城市的天气和空气质量。定位仅在点按时用于本机匹配附近城市，无需开启定位也可手动选择。";
    [header addSubview:notice];
    self.tableView.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *header = self.tableView.tableHeaderView;
    if (!header) return;
    CGRect safe = [self.tableView convertRect:self.tableView.safeAreaLayoutGuide.layoutFrame toView:header];
    CGFloat inset = MAX(0, CGRectGetMinX(safe)) + 20;
    CGFloat width = MAX(0, MIN(CGRectGetWidth(header.bounds), CGRectGetMaxX(safe)) - inset - 20);
    self.heading.frame = CGRectMake(inset, 10, width, 36);
    CGSize grid = [self.cityView sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    self.cityView.frame = CGRectMake(inset, 56, width, grid.height);
    CGSize text = [self.notice sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    self.notice.frame = CGRectMake(inset, CGRectGetMaxY(self.cityView.frame) + 24, width, ceil(text.height));
    CGFloat height = CGRectGetMaxY(self.notice.frame) + 24;
    if (CGRectGetHeight(header.frame) != height) {
        header.frame = CGRectMake(0, 0, CGRectGetWidth(header.bounds), height);
        self.tableView.tableHeaderView = header;
    }
}

- (void)updateSearchResultsForSearchController:(UISearchController *)controller {
    self.resultsController.filteredAreas = [ZSRArea search:controller.searchBar.text];
    [self.resultsController.tableView reloadData];
    UILabel *empty = [UILabel new];
    empty.text = @"未找到城市，请尝试其他名称或拼音";
    empty.textColor = UIColor.secondaryLabelColor;
    empty.textAlignment = NSTextAlignmentCenter;
    self.resultsController.tableView.backgroundView = self.resultsController.filteredAreas.count ? nil : empty;
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)selectArea:(ZSRArea *)area {
    self.locating = NO;
    if (!area || !self.onSelect) return;
    void (^select)(ZSRArea *) = self.onSelect;
    self.onSelect = nil;
    if (self.searchController.active) {
        [self.searchController dismissViewControllerAnimated:NO completion:^{ select(area); }];
    } else {
        select(area);
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.resultsController.tableView) [self selectArea:self.resultsController.filteredAreas[indexPath.row]];
}

- (void)cityView:(ZSRCityView *)cityView didClickButton:(UIButton *)button {
    NSString *name = button.configuration.title;
    if (![name isEqual:@"定位"]) {
        NSArray *matches = [ZSRArea search:name];
        [self selectArea:matches.firstObject];
        return;
    }
    if (!self.locator) {
        self.locator = [CLLocationManager new];
        self.locator.delegate = self;
        self.locator.desiredAccuracy = kCLLocationAccuracyThreeKilometers;
    }
    if (self.locating) return;
    self.locating = YES;
    if (self.locator.authorizationStatus == kCLAuthorizationStatusNotDetermined) {
        [self.locator requestWhenInUseAuthorization];
    } else {
        [self requestNearbyCity];
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    if (self.locating && manager.authorizationStatus != kCLAuthorizationStatusNotDetermined) [self requestNearbyCity];
}

- (void)requestNearbyCity {
    if (self.locator.authorizationStatus == kCLAuthorizationStatusDenied ||
        self.locator.authorizationStatus == kCLAuthorizationStatusRestricted) {
        [self showNearbyCity:nil];
    } else {
        [self.locator requestLocation];
    }
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *location = locations.lastObject;
    [self showNearbyCity:[ZSRArea nearestToLatitude:location.coordinate.latitude longitude:location.coordinate.longitude]];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    [self showNearbyCity:nil];
}

- (void)showNearbyCity:(ZSRArea *)area {
    if (!self.locating) return;
    self.locating = NO;
    if (!self.view.window || self.presentedViewController) return;
    NSString *title = area ? [NSString stringWithFormat:@"附近城市 · %@",area.namecn] : @"暂时无法定位";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:area ? area.description : @"请手动选择城市，或检查定位权限。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"手动选择" style:UIAlertActionStyleCancel handler:nil]];
    if (area) {
        [alert addAction:[UIAlertAction actionWithTitle:@"查看天气" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self selectArea:area];
        }]];
    }
    [self presentViewController:alert animated:YES completion:nil];
}
@end
