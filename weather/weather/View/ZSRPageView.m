#import "ZSRPageView.h"
#import "ZSRForecastHeader.h"
#import "ZSRWeatherCell.h"
#import "MyData.h"
#import "ZSRArea.h"
#import "ZSRAirQuality.h"
#import "ZSRHttpTool.h"
#import "WeatherData.h"

NSNotificationName const ZSRPageViewDidUpdateNotification = @"ZSRPageViewDidUpdate";

@interface ZSRPageView () <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) ZSRForecastHeader *header;
@property (nonatomic, strong) UIScrollView *pane;
@property (nonatomic, strong) UILabel *week;
@property (nonatomic, strong) UIView *listHeader;
@property (nonatomic, strong) ZSRAirQuality *air;
@property (nonatomic, strong) NSURLSessionDataTask *airRequest;
@property (nonatomic, strong) NSDate *airAttempt, *airSuccess;
@property (nonatomic, copy) NSString *airError;
@property (nonatomic) BOOL usedAirActivationRetry, airRolloverPending;
@property (nonatomic, strong) MyData *mydata;
@property (nonatomic, strong) UIButton *status;
@property (nonatomic, strong) NSProgress *request;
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
        _tableView.rowHeight = 64;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(typeSizeChanged:)
            name:UIContentSizeCategoryDidChangeNotification object:nil];
        _listHeader = [UIView new];
        _week = [UILabel new];
        _week.text = @"七日预报";
        _week.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _week.textColor = UIColor.whiteColor;
        [_listHeader addSubview:_week];
        _pane = [UIScrollView new];
        _pane.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _pane.alwaysBounceVertical = YES;
        _pane.hidden = YES;
        [self addSubview:_pane];
        _header = [ZSRForecastHeader new];
        __weak typeof(self) weakSelf = self;
        _header.onAirRetry = ^{ [weakSelf refreshAir]; };
        _header.onDetail = ^(NSString *title, NSString *message) {
            if (weakSelf.onDetail) weakSelf.onDetail(title, message);
        };
        _air = [ZSRAirQuality cachedForArea:area];
        if (_mydata) [_header showWeather:_mydata now:_labelDate];
        [self updateAirAt:_labelDate];
        _tableView.dataSource = self;
        _tableView.separatorColor = [UIColor colorWithWhite:1 alpha:0.2];
        _tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _tableView.showsVerticalScrollIndicator = NO;
        for (UIScrollView *scroll in @[_tableView, _pane]) {
            scroll.refreshControl = [UIRefreshControl new];
            scroll.refreshControl.tintColor = UIColor.whiteColor;
            [scroll.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
        }
        [self addSubview:_tableView];
        _status = [UIButton buttonWithType:UIButtonTypeSystem];
        _status.accessibilityIdentifier = @"weatherStatus";
        _status.tintColor = UIColor.whiteColor;
        _status.titleLabel.numberOfLines = 0;
        _status.titleLabel.textAlignment = NSTextAlignmentCenter;
        _status.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        [_status addTarget:self action:@selector(refreshWeather) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_status];
        NSString *cache = [WeatherData isObservationStale:_mydata.time now:_labelDate] ? @"缓存已过期" : @"已缓存";
        [self showStatus:_mydata ? cache : @"正在获取天气…" retry:NO];
    }
    return self;
}

- (void)typeSizeChanged:(NSNotification *)note {
    [self.header setNeedsLayout];
    [self setNeedsLayout];
    [self.tableView reloadData];
}

// Keep both services reachable even if weather has never succeeded. Reuse the
// same card and pull-to-refresh control when a retry restores the forecast.
- (void)layoutWithoutWeather:(CGRect)current air:(CGRect)air {
    self.tableView.hidden = YES;
    self.pane.hidden = NO;
    self.pane.frame = self.bounds;
    if (self.status.superview != self.pane) [self.pane addSubview:self.status];
    if (self.header.superview != self.pane) [self.pane addSubview:self.header];
    CGSize card = [self.header sizeThatFits:CGSizeMake(air.size.width - 24, air.size.height)];
    CGFloat height = self.bounds.size.height;
    if (CGRectIsEmpty(current)) {
        CGFloat groupHeight = 124 + card.height;
        CGRect group = CGRectMake(0, MAX(8, floor((height - groupHeight) / 2)), air.size.width, groupHeight);
        CGRectDivide(group, &current, &air, 124, CGRectMinYEdge);
        height = MAX(height, CGRectGetMaxY(group) + 8);
    }
    self.status.frame = CGRectInset(current, 12, MAX(0, floor((current.size.height - 112) / 2)));
    self.header.frame = (CGRect){CGPointMake(floor(CGRectGetMidX(air) - card.width / 2),
                                             floor(CGRectGetMidY(air) - card.height / 2)), card};
    self.pane.contentSize = CGSizeMake(self.bounds.size.width, height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect content = self.bounds;
    CGFloat h = self.mydata && !self.status.hidden ? 54 : 0;
    CGRect banner;
    CGRectDivide(content, &banner, &content, h, CGRectMinYEdge);
    if (CGRectIsEmpty(content)) return;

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

    // Keep the same hourly collection and scroll state while changing displays.
    BOOL separate = current.size.width >= 276 && current.size.height >= 190 && forecast.size.width >= 290;
    if (!self.mydata) {
        [self layoutWithoutWeather:separate ? current : CGRectZero air:separate ? forecast : content];
        return;
    }
    if (self.status.superview != self) [self addSubview:self.status];
    if (separate && !horizontalFold) banner.size.width = current.size.width;
    self.status.frame = CGRectInset(banner, 12, 0);
    BOOL wasSeparate = !self.pane.hidden && !self.tableView.hidden;
    self.tableView.hidden = NO;
    self.pane.hidden = !separate;
    if (!separate) forecast = content;
    CGFloat w = separate ? current.size.width : width;
    CGSize headerSize = [self.header sizeThatFits:CGSizeMake(w, separate ? current.size.height : self.bounds.size.height)];
    if (separate) {
        if (self.header.superview != self.pane) [self.pane addSubview:self.header];
        self.pane.frame = current;
        self.pane.contentSize = headerSize;
        CGFloat listHeight = MIN(forecast.size.height, 38 + 84 * self.mydata.forecast.count);
        forecast.origin.y += floor((forecast.size.height - listHeight) / 2);
        forecast.size.height = listHeight;
    } else if (self.header.superview != self.listHeader) {
        [self.listHeader addSubview:self.header];
    }
    CGFloat headerY = separate ? MAX(0, floor((current.size.height - headerSize.height) / 2)) : 0;
    self.header.frame = (CGRect){CGPointMake(0, headerY), headerSize};
    self.tableView.frame = forecast;
    CGFloat weekY = separate ? 0 : headerSize.height;
    // On short screens keep the week heading below the fold if it would be clipped.
    if (!separate && forecast.size.height < weekY + 38) weekY = MAX(weekY, forecast.size.height);
    self.week.frame = CGRectMake(16, weekY, forecast.size.width - 32, 38);
    CGSize listSize = CGSizeMake(forecast.size.width, weekY + 38);
    if (self.tableView.tableHeaderView != self.listHeader || !CGSizeEqualToSize(self.listHeader.bounds.size, listSize)) {
        self.listHeader.frame = (CGRect){CGPointZero, listSize};
        self.tableView.tableHeaderView = self.listHeader;
    }
    if (separate != wasSeparate) {
        self.tableView.contentOffset = CGPointZero;
        self.pane.contentOffset = CGPointZero;
    }
    CGFloat minimum = [ZSRWeatherCell rowHeightForWidth:forecast.size.width traits:self.traitCollection];
    CGFloat rowHeight = separate ? MAX(minimum, floor((forecast.size.height - 38) / MAX(1,self.mydata.forecast.count))) : minimum;
    if (self.tableView.rowHeight != rowHeight) {
        self.tableView.rowHeight = rowHeight;
        [self.tableView reloadData];
    }
    self.tableView.layer.cornerRadius = separate ? 18 : 0;
}

- (void)showStatus:(NSString *)text retry:(BOOL)retry {
    self.status.userInteractionEnabled = retry;
    self.status.accessibilityTraits = retry ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    self.status.accessibilityHint = retry ? @"重试天气请求" : nil;
    self.status.hidden = !text;
    if (text) {
        NSString *title = self.mydata ? text : [NSString stringWithFormat:@"%@\n\n%@", self.area.displayName,text];
        [self.status setTitle:title forState:UIControlStateNormal];
    }
    [self setNeedsLayout];
}

- (void)updateLabelsForDate:(NSDate *)now {
    if (![WeatherData isSameDay:self.labelDate asDate:now]) [self.tableView reloadData];
    if (self.mydata) [self.header showWeather:self.mydata now:now];
    if (self.mydata && !self.request && [WeatherData isObservationStale:self.mydata.time now:now] &&
        ![WeatherData isObservationStale:self.mydata.time now:self.labelDate]) {
        [self showStatus:@"缓存已过期 · 点按重试" retry:YES];
    }
    [self updateAirAt:now];
    self.labelDate = now;
}

- (void)updateDaylightAt:(NSDate *)now {
    if (!self.mydata) return;
    [self.header updateLocalForecast:self.mydata now:now];
    [self setNeedsLayout];
}

// Each service has its own completion time. A failed request schedules a new
// check from its attempt time, never an immediate zero-delay timer.
- (NSDate *)nextRefreshAfter:(NSDate *)now {
    NSTimeInterval hour = floor(now.timeIntervalSince1970 / 3600) + 1;
    NSDate *next = [NSDate dateWithTimeIntervalSince1970:hour * 3600];
    NSDate *weather = self.lastSuccess ?: self.lastAttempt;
    NSDate *air = self.airSuccess ?: self.airAttempt;
    NSDate *deadlines[] = {
        self.request ? nil : [weather dateByAddingTimeInterval:ZSRWeatherRefreshInterval],
        self.airRequest ? nil : [air dateByAddingTimeInterval:ZSRWeatherRefreshInterval],
        [self.mydata.time dateByAddingTimeInterval:ZSRObservationLifetime],
        [self.air.time dateByAddingTimeInterval:ZSRObservationLifetime]
    };
    for (NSUInteger i = 0; i < sizeof(deadlines) / sizeof(deadlines[0]); i++) {
        NSDate *deadline = deadlines[i];
        if ([deadline compare:now] == NSOrderedDescending) next = [next earlierDate:deadline];
    }
    return next;
}

- (void)updateAirAt:(NSDate *)now {
    [self.header showAir:self.air loading:self.airRequest != nil error:self.airError cached:!self.airSuccess now:now];
}

- (NSURLSessionDataTask *)requestAirWithCompletion:(void (^)(ZSRAirQuality *, NSString *))completion {
    return [ZSRAirQuality requestArea:self.area completion:completion];
}

- (NSProgress *)requestWeatherWithCompletion:(void (^)(MyData *, NSString *))completion {
    return [ZSRHttpTool requestArea:self.area completion:completion];
}

- (void)endRefreshingIfIdle {
    if (self.airRequest || self.request) return;
    [self.tableView.refreshControl endRefreshing];
    [self.pane.refreshControl endRefreshing];
}

- (void)refreshAir {
    if (self.airRequest) return;
    NSDate *started = NSDate.date;
    self.airAttempt = started;
    self.airError = nil;
    __weak typeof(self) weakSelf = self;
    self.airRequest = [self requestAirWithCompletion:^(ZSRAirQuality *air, NSString *error) {
        typeof(self) self = weakSelf;
        if (self.airAttempt != started) return;
        self.airRequest = nil;
        [self endRefreshingIfIdle];
        if (air) self.air = air;
        self.airSuccess = air ? NSDate.date : nil;
        self.airError = error;
        NSDate *now = NSDate.date;
        [self updateAirAt:now];
        [NSNotificationCenter.defaultCenter postNotificationName:ZSRPageViewDidUpdateNotification object:self];
        BOOL pending = self.airRolloverPending;
        self.airRolloverPending = NO;
        if (pending && (!air || [self isPreviousHour:air.time now:now]) &&
            UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
            !self.accessibilityElementsHidden) [self refreshAir];
    }];
    [self updateAirAt:self.airAttempt];
}

- (BOOL)isPreviousHour:(NSDate *)date now:(NSDate *)now {
    return date && floor(date.timeIntervalSince1970 / 3600) != floor(now.timeIntervalSince1970 / 3600);
}

- (void)checkAirAt:(NSDate *)now activated:(BOOL)activated {
    BOOL changedHour = [self isPreviousHour:self.airAttempt now:now];
    if (self.airRequest) {
        if (changedHour) self.airRolloverPending = YES;
        return;
    }
    if (!changedHour && ![WeatherData shouldRefreshSince:self.airSuccess now:now] && ![self.air isStaleAt:now]) return;
    // The wireless permission prompt can dismiss after just the air request failed.
    if (self.airAttempt && !changedHour && [now timeIntervalSinceDate:self.airAttempt] >= 0 &&
        [now timeIntervalSinceDate:self.airAttempt] < 30) {
        if (!activated || self.air || self.usedAirActivationRetry) return;
        self.usedAirActivationRetry = YES;
    }
    [self refreshAir];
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
    [self checkAirAt:now activated:activated];
    BOOL sameDay = [WeatherData isSameDay:self.lastAttempt asDate:now];
    if (self.request) {
        // Finish an in-flight pre-midnight request before making a new one.
        if (!sameDay) self.refreshAfterRollover = YES;
        return;
    }
    if (![WeatherData shouldRefreshSince:self.lastSuccess now:now] &&
        ![WeatherData isObservationStale:self.mydata.time now:now]) return;
    // Avoid retry storms on repeated page changes. Returning from the initial
    // wireless permission prompt may need one immediate retry without a cache.
    if (sameDay && [now timeIntervalSinceDate:self.lastAttempt] >= 0 &&
        [now timeIntervalSinceDate:self.lastAttempt] < 30) {
        if (!activated || self.mydata || self.usedActivationRetry) return;
        self.usedActivationRetry = YES;
    }
    [self refreshWeather];
}

- (NSArray<NSString *> *)airAttributions {
    return self.air.attributions;
}

- (void)refresh {
    [self refreshAir];
    [self refreshWeather];
}

- (void)refreshWeather {
    if (self.request) return;
    NSDate *started = NSDate.date;
    self.lastAttempt = started;
    NSString *progress = [WeatherData isObservationStale:self.mydata.time now:started] ?
        @"正在更新 · 缓存已过期" : @"正在更新 · 当前为缓存";
    [self showStatus:self.mydata ? progress : @"正在获取天气…" retry:NO];
    __weak typeof(self) weakSelf = self;
    self.request = [self requestWeatherWithCompletion:^(MyData *data, NSString *error) {
        typeof(self) self = weakSelf;
        if (!self.request || self.lastAttempt != started) return;
        self.request = nil;
        [self endRefreshingIfIdle];
        NSDate *now = NSDate.date;
        BOOL expired = [WeatherData isObservationStale:data.time now:now];
        if (data) {
            self.mydata = data;
            self.labelDate = now;
            [self.header showWeather:data now:now];
            self.lastSuccess = expired ? nil : now;
            [self showStatus:expired ? @"天气已过期 · 点按重试" : nil retry:expired];
            [self.tableView reloadData];
        } else {
            [self updateLabelsForDate:now];
            self.lastSuccess = nil;
            NSString *cache = [WeatherData isObservationStale:self.mydata.time now:now] ? @"缓存已过期" : @"正在显示缓存";
            NSString *message = self.mydata ? [NSString stringWithFormat:@"%@\n%@ · 点按重试", error, cache] :
                [NSString stringWithFormat:@"%@\n点按重试天气", error];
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
    self.airRolloverPending = NO;
    [self.airRequest cancel];
    self.airRequest = nil;
    self.airAttempt = nil;
    [self.request cancel];
    self.request = nil;
    self.lastAttempt = nil;
    self.refreshAfterRollover = NO;
    [self endRefreshingIfIdle];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.mydata.forecast.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ZSRWeatherCell *cell = [ZSRWeatherCell weatherCellWithTableView:tableView];
    [cell showDay:self.mydata.forecast[indexPath.row] inForecast:self.mydata.forecast];
    return cell;
}
@end
