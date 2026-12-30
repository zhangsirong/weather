#import "ZSRPageView.h"
#import "ZSRCurrentWeatherView.h"
#import "ZSRWeatherCell.h"
#import "MyData.h"
#import "ZSRArea.h"
#import "ZSRTadayManage.h"
#import "ZSRHttpTool.h"
#import "WeatherData.h"

NSNotificationName const ZSRPageViewDidUpdateNotification = @"ZSRPageViewDidUpdate";

@interface ZSRPageView () <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) ZSRCurrentWeatherView *current;
@property (nonatomic, strong) MyData *mydata;
@property (nonatomic, strong) UIButton *status;
@property (nonatomic, strong) NSURLSessionDataTask *request;
@property (nonatomic, strong) NSDate *lastSuccess;
@property (nonatomic, strong) NSDate *lastAttempt, *labelDate;
@property (nonatomic) BOOL refreshAfterRollover, usedActivationRetry;
@end

@implementation ZSRPageView
- (instancetype)initWithArea:(ZSRArea *)area {
    if ((self = [super initWithFrame:CGRectZero])) {
        _area = area;
        _labelDate = NSDate.date;
        _mydata = [ZSRHttpTool cachedWeatherForArea:area];
        _tableView = [UITableView new];
        _tableView.backgroundColor = UIColor.clearColor;
        _tableView.rowHeight = 60;
        _current = [ZSRCurrentWeatherView new];
        if (_mydata) _current.model = [ZSRTadayManage tadayWeatherWithMyData:_mydata];
        _tableView.dataSource = self;
        _tableView.separatorColor = [UIColor colorWithWhite:1 alpha:0.2];
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _tableView.showsVerticalScrollIndicator = NO;
        _tableView.refreshControl = [UIRefreshControl new];
        _tableView.refreshControl.tintColor = UIColor.whiteColor;
        [_tableView.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_tableView];
        _status = [UIButton buttonWithType:UIButtonTypeSystem];
        _status.tintColor = UIColor.whiteColor;
        _status.titleLabel.numberOfLines = 0;
        _status.titleLabel.textAlignment = NSTextAlignmentCenter;
        _status.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        [_status addTarget:self action:@selector(refresh) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_status];
        [self showStatus:_mydata ? @"已缓存" : @"正在获取天气…" retry:NO];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect content = self.bounds;
    CGFloat h = self.status.hidden ? 0 : (self.mydata ? 54 : CGRectGetHeight(content));
    CGRect banner;
    CGRectDivide(content, &banner, &content, h, CGRectMinYEdge);
    self.status.frame = CGRectInset(banner, 12, 0);
    if (!self.mydata || CGRectIsEmpty(content)) return;

    // Use the actual space UIKit leaves around the fold, including asymmetric safe areas.
    CGRect division = CGRectNull;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
    if (@available(iOS 27.1, *)) {
        UIViewReservedRegion *fold = [self reservedRegionsOfKind:UIViewReservedRegionKind.divisionRegionKind].firstObject;
        if (fold) division = CGRectIntersection(content, fold.frame);
    }
#endif
    CGFloat width = CGRectGetWidth(content);
    CGRect forecast = content, current = CGRectZero;
    BOOL horizontalFold = !CGRectIsNull(division) && division.size.width > division.size.height;
    if (horizontalFold) {
        current = content;
        current.size.height = CGRectGetMinY(division) - content.origin.y;
        forecast.origin.y = CGRectGetMaxY(division);
        forecast.size.height = CGRectGetMaxY(content) - forecast.origin.y;
    } else if (width >= 620) {
        CGFloat split = floor(width * (width >= 740 ? 0.48 : 0.44));
        current = content;
        current.size.width = CGRectIsNull(division) ? split - 8 : CGRectGetMinX(division);
        forecast.origin.x = CGRectIsNull(division) ? split + 8 : CGRectGetMaxX(division);
        forecast.size.width = width - forecast.origin.x;
    }

    // Move the same view between the scrolling header and an independent pane.
    BOOL separate = current.size.width >= 250 && current.size.height >= 226 && forecast.size.width >= 290;
    if (separate) {
        if (self.tableView.tableHeaderView) self.tableView.tableHeaderView = nil;
        if (self.current.superview != self) [self addSubview:self.current];
        self.current.frame = current;
        CGFloat listHeight = MIN(forecast.size.height, 84 * self.mydata.forecast.count);
        forecast.origin.y += floor((forecast.size.height - listHeight) / 2);
        forecast.size.height = listHeight;
    } else {
        forecast = content;
        self.current.frame = CGRectMake(0, 0, width, 238);
        if (!self.tableView.tableHeaderView) self.tableView.tableHeaderView = self.current;
    }
    self.tableView.frame = forecast;
    CGFloat rowHeight = separate ? MAX(56, floor(forecast.size.height / MAX(1,self.mydata.forecast.count))) : 60;
    if (self.tableView.rowHeight != rowHeight) {
        self.tableView.rowHeight = rowHeight;
        [self.tableView reloadData];
    }
    self.tableView.layer.cornerRadius = separate ? 18 : 0;
}

- (void)showStatus:(NSString *)text retry:(BOOL)retry {
    self.status.userInteractionEnabled = retry;
    self.status.hidden = !text;
    if (text) {
        NSString *title = self.mydata ? text : [NSString stringWithFormat:@"%@\n\n%@", self.area.displayName,text];
        [self.status setTitle:title forState:UIControlStateNormal];
    }
    [self setNeedsLayout];
}

- (void)updateLabelsForDate:(NSDate *)now {
    if ([WeatherData isSameDay:self.labelDate asDate:now]) return;
    self.labelDate = now;
    [self.tableView reloadData];
}

- (void)refreshIfNeeded {
    [self checkWeatherOnActivation:NO];
}

- (void)refreshOnActivation {
    [self checkWeatherOnActivation:YES];
}

- (void)checkWeatherOnActivation:(BOOL)activated {
    NSDate *now = NSDate.date;
    [self updateLabelsForDate:now];
    BOOL sameDay = [WeatherData isSameDay:self.lastAttempt asDate:now];
    if (self.request) {
        // Finish an in-flight pre-midnight request before making a new one.
        if (!sameDay) self.refreshAfterRollover = YES;
        return;
    }
    if (![WeatherData shouldRefreshSince:self.lastSuccess now:now]) return;
    // Avoid retry storms on repeated page changes. Returning from the initial
    // wireless permission prompt may need one immediate retry without a cache.
    if (sameDay && [now timeIntervalSinceDate:self.lastAttempt] >= 0 &&
        [now timeIntervalSinceDate:self.lastAttempt] < 30) {
        if (!activated || self.mydata || self.usedActivationRetry) return;
        self.usedActivationRetry = YES;
    }
    [self refresh];
}

- (void)refresh {
    if (self.request) return;
    NSDate *started = NSDate.date;
    [self updateLabelsForDate:started];
    self.lastAttempt = started;
    [self showStatus:self.mydata ? @"正在更新 · 当前为缓存" : @"正在获取天气…" retry:NO];
    __weak typeof(self) weakSelf = self;
    self.request = [ZSRHttpTool requestArea:self.area completion:^(MyData *data, NSString *error) {
        typeof(self) self = weakSelf;
        if (!self || self.lastAttempt != started) return;
        self.request = nil;
        [self.tableView.refreshControl endRefreshing];
        NSDate *now = NSDate.date;
        [self updateLabelsForDate:now];
        BOOL expired = ![WeatherData isSameDay:data.time asDate:now];
        if (data) {
            self.mydata = data;
            self.current.model = [ZSRTadayManage tadayWeatherWithMyData:data];
            self.lastSuccess = expired ? started : now;
            [self showStatus:expired ? @"天气已过期 · 点按重试" : nil retry:expired];
            [self.tableView reloadData];
        } else {
            self.lastSuccess = nil;
            NSString *cache = [WeatherData isSameDay:self.mydata.time asDate:now] ? @"正在显示缓存" : @"缓存已过期";
            NSString *message = self.mydata ? [NSString stringWithFormat:@"%@\n%@ · 点按重试", error, cache] :
                [NSString stringWithFormat:@"%@\n点按重试", error];
            [self showStatus:message retry:YES];
        }
        [NSNotificationCenter.defaultCenter postNotificationName:ZSRPageViewDidUpdateNotification object:self];
        BOOL pending = self.refreshAfterRollover;
        self.refreshAfterRollover = NO;
        if (pending && expired && UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
            [self refreshIfNeeded];
    }];
}

- (void)cancel {
    [self.request cancel];
    self.request = nil;
    self.lastAttempt = nil;
    self.refreshAfterRollover = NO;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.mydata.forecast.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ZSRWeatherCell *cell = [ZSRWeatherCell weatherCellWithTableView:tableView];
    cell.forecastPartModel = self.mydata.forecast[indexPath.row];
    return cell;
}
@end
