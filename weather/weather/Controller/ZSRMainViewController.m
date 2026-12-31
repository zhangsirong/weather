#import "ZSRMainViewController.h"
#import "ZSRArea.h"
#import "ZSRAirQuality.h"
#import "ZSREditController.h"
#import "ZSRAddCityController.h"
#import "ZSRPageView.h"
#import "MyData.h"
#import "ZSRHttpTool.h"
#import "ZSRQWeather.h"
#import "WeatherData.h"
#import "weather-Swift.h"

static NSString *const savedCities = @"weather.areaIDs";
static NSString *const selectedCity = @"weather.selectedID";

@interface ZSRMainViewController () <UIScrollViewDelegate, ZSREditControllerDelegate>
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIPageControl *pageControl;
@property (nonatomic, strong) NSMutableArray<ZSRPageView *> *pageViews;
@property (nonatomic, strong) UIButton *editButton, *sources;
@property (nonatomic, strong) CAGradientLayer *shade;
@property (nonatomic, strong) NSTimer *refreshTimer, *daylightTimer;
@property (nonatomic) BOOL offeredSetup;
@end

@implementation ZSRMainViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setupSubViews];
    self.pageViews = [NSMutableArray array];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSArray *ids = [defaults stringArrayForKey:savedCities];
    if (![defaults objectForKey:savedCities] && [defaults boolForKey:@"isLogin"]) {
        NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        NSDictionary *cache = [NSDictionary dictionaryWithContentsOfURL:[dir URLByAppendingPathComponent:@"localDicts.plist"] error:nil];
        ids = [ZSRArea legacyIDs:cache];
    }
    NSString *active = [defaults stringForKey:selectedCity];
    NSUInteger index = 0;
    for (NSString *areaID in [NSOrderedSet orderedSetWithArray:ids ?: @[]]) {
        ZSRArea *area = [ZSRArea areaForID:areaID];
        if (!area) continue;
        if ([active isEqual:areaID]) index = self.pageViews.count;
        [self appendPage:area];
    }
    if (self.pageViews.count) [self activatePage:index];
    else [WidgetSync clearSelection];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pageUpdated:)
                                              name:ZSRPageViewDidUpdateNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(willResignActive:)
                                              name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(becameActive:)
                                              name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(clockChanged:)
                                              name:UIApplicationSignificantTimeChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.pageViews.count) [self addCityAnimated:NO];
    else if (!self.offeredSetup && !ZSRQWeather.configured && !self.presentedViewController) {
        self.offeredSetup = YES;
        [self setupProvider:nil];
    } else [self clockChanged:nil];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopTimers];
}

- (void)willResignActive:(NSNotification *)note {
    [self stopTimers];
}

- (void)stopTimers {
    [self.refreshTimer invalidate];
    [self.daylightTimer invalidate];
    self.refreshTimer = nil;
    self.daylightTimer = nil;
}

- (ZSRPageView *)visiblePage {
    if (self.navigationController.topViewController != self || !self.viewIfLoaded.window ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        self.pageControl.currentPage >= self.pageViews.count) return nil;
    return self.pageViews[self.pageControl.currentPage];
}

- (void)scheduleTimers {
    [self.refreshTimer invalidate];
    ZSRPageView *page = self.visiblePage;
    if (!page) return;
    __weak typeof(self) weakSelf = self;
    NSDate *now = NSDate.date;
    self.refreshTimer = [[NSTimer alloc] initWithFireDate:[page nextRefreshAfter:now] interval:0 repeats:NO block:^(NSTimer *timer) {
        [weakSelf clockChanged:nil];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.refreshTimer forMode:NSRunLoopCommonModes];

    // Update daylight and local recommendations without polling or resetting the graph.
    if (!self.daylightTimer) {
        NSDate *minute = [NSDate dateWithTimeIntervalSince1970:(floor(now.timeIntervalSince1970 / 60) + 1) * 60];
        self.daylightTimer = [[NSTimer alloc] initWithFireDate:minute interval:60 repeats:YES block:^(NSTimer *timer) {
            [weakSelf.visiblePage updateDaylightAt:NSDate.date];
        }];
        self.daylightTimer.tolerance = 3;
        [NSRunLoop.mainRunLoop addTimer:self.daylightTimer forMode:NSRunLoopCommonModes];
    }
}

- (void)pageUpdated:(NSNotification *)note {
    ZSRPageView *changed = note.object;
    if (self.pageControl.currentPage < self.pageViews.count &&
        self.pageViews[self.pageControl.currentPage] == changed && changed.lastSuccess) {
        [WidgetSync publishArea:changed.area cacheURL:[ZSRHttpTool cacheURL:changed.area]];
    }
    if (changed != self.visiblePage) return;
    // A completion can arrive just before the run loop delivers the other
    // service's timer. Let that deadline fire before recalculating both.
    if (self.refreshTimer.valid && self.refreshTimer.fireDate.timeIntervalSinceNow <= 0) return;
    [self scheduleTimers];
}

- (void)clockChanged:(NSNotification *)note {
    if (note) [self stopTimers];
    [self.visiblePage refreshIfNeeded];
    [self scheduleTimers];
}

- (void)becameActive:(NSNotification *)note {
    [self.visiblePage refreshOnActivation];
    [self scheduleTimers];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)setupSubViews {
    self.view.backgroundColor = [UIColor colorWithRed:0.1 green:0.3 blue:0.47 alpha:1];
    UIImageView *background = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"bg1.jpg"]];
    background.frame = self.view.bounds;
    background.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    background.contentMode = UIViewContentModeScaleAspectFill;
    [self.view addSubview:background];
    self.shade = [CAGradientLayer layer];
    self.shade.colors = @[(id)[UIColor colorWithRed:0.04 green:0.26 blue:0.49 alpha:0.68].CGColor,
                          (id)[UIColor colorWithRed:0.025 green:0.12 blue:0.26 alpha:0.89].CGColor];
    [self.view.layer addSublayer:self.shade];

    self.scrollView = [UIScrollView new];
    self.scrollView.showsHorizontalScrollIndicator = NO;
    self.scrollView.pagingEnabled = YES;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.scrollView.delegate = self;
    [self.view addSubview:self.scrollView];
    self.pageControl = [UIPageControl new];
    self.pageControl.hidesForSinglePage = YES;
    [self.pageControl addTarget:self action:@selector(pageChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.pageControl];

    self.editButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.editButton.tintColor = UIColor.whiteColor;
    [self.editButton setImage:[UIImage systemImageNamed:@"list.bullet"] forState:UIControlStateNormal];
    self.editButton.accessibilityLabel = @"城市管理";
    [self.editButton addTarget:self action:@selector(buttonClick) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.editButton];
    self.sources = [UIButton buttonWithType:UIButtonTypeSystem];
    self.sources.tintColor = UIColor.whiteColor;
    self.sources.titleLabel.font = [UIFont systemFontOfSize:12];
    [self.sources setTitle:@"数据 · 和风天气" forState:UIControlStateNormal];
    [self.sources addTarget:self action:@selector(showSources) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.sources];
}

- (void)setupProvider:(NSString *)error {
    ZSRQWeather *existing = ZSRQWeather.configured;
    NSString *host = existing.host ?: [NSBundle.mainBundle objectForInfoDictionaryKey:@"QWeatherHost"];
#if DEBUG && TARGET_OS_SIMULATOR
    if ([NSProcessInfo.processInfo.environment[@"PIG_FIXTURE"] isEqual:@"setup"]) host = @"fixture.qweatherapi.com";
#endif
    NSString *intro = @"内测使用和风天气。请填写控制台的 API KEY，凭据仅保存在本机钥匙串，供小猪天气和小组件使用。\n\n查询发送所选城市的参考坐标。可稍后从「数据」设置。";
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"设置和风天气"
        message:error ?: intro preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"API Host";
        field.text = host;
        field.keyboardType = UIKeyboardTypeURL;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"API KEY";
        field.secureTextEntry = YES;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak UIAlertController *weakSheet = sheet;
    [sheet addAction:[UIAlertAction actionWithTitle:@"保存并更新" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray<UITextField *> *fields = weakSheet.textFields;
        ZSRQWeather *client = [ZSRQWeather providerWithHost:fields.firstObject.text key:fields.lastObject.text];
        fields.lastObject.text = @"";
        if (!client || !client.save) {
            [self setupProvider:client ? @"无法写入本机钥匙串，请解锁后重试。" : @"请检查和风 API Host 和 API KEY 格式。"];
            return;
        }
        for (ZSRPageView *page in self.pageViews) [page cancel];
        [self.pageViews[self.pageControl.currentPage] refresh];
    }]];
    if (existing) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"移除本机凭据" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            if (![ZSRQWeather forget]) { [self setupProvider:@"移除失败，请稍后重试。"]; return; }
            for (ZSRPageView *page in self.pageViews) [page cancel];
            [self.visiblePage refresh];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"稍后" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:^{
        if (host.length) [sheet.textFields.lastObject becomeFirstResponder];
    }];
}

- (void)showSources {
    NSMutableOrderedSet *items = [NSMutableOrderedSet orderedSetWithArray:self.visiblePage.mydata.attributions ?: @[]];
    [items addObjectsFromArray:self.visiblePage.airAttributions ?: @[]];
    NSString *notice = @"和风天气提供天气和空气质量，时间为北京时间。日预报显示白天天气，降水概率、风速取昼夜两段较大值。生活建议由本机估算。城市坐标主要来自 GeoNames。\n\n定位仅用于本机推荐，收藏保存在本机。App 与小组件向和风发送城市参考坐标、应用标识和凭据，服务方也可收到 IP 地址。凭据存于本机钥匙串，可随时移除。";
    if (items.count) notice = [notice stringByAppendingFormat:@"\n\n%@", [items.array componentsJoinedByString:@"\n"]];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"数据来源与隐私"
        message:notice preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"设置和风天气" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self setupProvider:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"如何添加小组件" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIAlertController *help = [UIAlertController alertControllerWithTitle:@"桌面和锁屏小组件"
            message:@"长按主屏幕空白处，选择添加小组件，搜索「小猪天气」。\n\n在 iOS 16 及以上，长按锁屏并选择「自定」，轻点日期或时钟下方的区域添加。\n\n小组件跟随 App 当前城市。iOS 安排后台刷新，向和风天气查询所选城市的预报，无需定位。时间均为北京时间。锁屏可能显示城市名，轻点组件可打开 App 更新天气。"
            preferredStyle:UIAlertControllerStyleAlert];
        [help addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:help animated:YES completion:nil];
    }]];
    NSArray *links = @[@[@"和风天气隐私政策", @"https://www.qweather.com/terms/privacy"],
                       @[@"技术支持", @"https://my.feishu.cn/docx/Idaud1wSEoZL0NxtrrtctUvunxd"],
                       @[@"和风天气 · 来源说明", @"https://developer.qweather.com/attribution.html"],
                       @[@"和风天气控制台", @"https://console.qweather.com/project"],
                       @[@"GeoNames", @"https://www.geonames.org/"], @[@"CC BY 4.0", @"https://creativecommons.org/licenses/by/4.0/"]];
    for (NSArray *link in links) {
        [alert addAction:[UIAlertAction actionWithTitle:link.firstObject style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:link.lastObject] options:@{} completionHandler:nil];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    self.shade.frame = self.view.bounds;
    CGRect footer, pages;
    CGRectDivide(safe, &footer, &pages, 46, CGRectMaxYEdge);
    self.editButton.frame = CGRectMake(CGRectGetMaxX(footer)-62, footer.origin.y, 56, 46);
    self.sources.frame = CGRectMake(footer.origin.x+6, footer.origin.y, 124, 46);
    CGFloat left = CGRectGetMaxX(self.sources.frame);
    CGFloat right = CGRectGetMinX(self.editButton.frame);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
    if (@available(iOS 27.1, *)) {
        for (UIViewReservedRegion *region in [self.view reservedRegionsOfKind:UIViewReservedRegionKind.divisionRegionKind]) {
            if (CGRectIntersectsRect(region.frame, footer) && region.frame.size.height > region.frame.size.width)
                left = MAX(left, CGRectGetMaxX(region.frame));
        }
    }
#endif
    CGFloat center = MIN(MAX(CGRectGetMidX(footer), left + 42), right - 42);
    CGFloat halfWidth = MAX(0, MIN(center - left, right - center));
    self.pageControl.frame = CGRectMake(center - halfWidth, footer.origin.y, 2 * halfWidth, 46);
    BOOL resized = !CGRectEqualToRect(self.scrollView.frame, pages);
    self.scrollView.frame = pages;
    [self.pageViews enumerateObjectsUsingBlock:^(ZSRPageView *page, NSUInteger idx, BOOL *stop) {
        page.frame = CGRectMake(idx*pages.size.width, 0, pages.size.width, pages.size.height);
    }];
    self.scrollView.contentSize = CGSizeMake(pages.size.width*self.pageViews.count, pages.size.height);
    if (resized) self.scrollView.contentOffset = CGPointMake(self.pageControl.currentPage*pages.size.width,0);
}

- (void)appendPage:(ZSRArea *)area {
    ZSRPageView *page = [[ZSRPageView alloc] initWithArea:area];
    __weak typeof(self) weakSelf = self;
    page.onDetail = ^(NSString *title, NSString *message) {
        typeof(self) self = weakSelf;
        if (!self || self.presentedViewController) return;
        UIAlertController *detail = [UIAlertController alertControllerWithTitle:title message:message
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [detail addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:detail animated:YES completion:nil];
    };
    [self.pageViews addObject:page];
    [self.scrollView addSubview:page];
    self.pageControl.numberOfPages = self.pageViews.count;
    [self.view setNeedsLayout];
}

- (NSArray<NSString *> *)cityIDs {
    return [self.pageViews valueForKeyPath:@"area.areaid"];
}

- (void)activatePage:(NSUInteger)index {
    if (index >= self.pageViews.count) return;
    self.pageControl.currentPage = index;
    for (ZSRPageView *page in self.pageViews) page.accessibilityElementsHidden = page != self.pageViews[index];
    [self.view layoutIfNeeded];
    self.scrollView.contentOffset = CGPointMake(index * self.scrollView.bounds.size.width,0);
    ZSRPageView *page = self.pageViews[index];
    [NSUserDefaults.standardUserDefaults setObject:self.cityIDs forKey:savedCities];
    [NSUserDefaults.standardUserDefaults setObject:page.area.areaid forKey:selectedCity];
    [WidgetSync publishArea:page.area cacheURL:[ZSRHttpTool cacheURL:page.area]];
    [page refreshIfNeeded];
    [self scheduleTimers];
}

- (void)pageChanged:(UIPageControl *)page {
    [self activatePage:page.currentPage];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView.bounds.size.width > 0) [self activatePage:lround(scrollView.contentOffset.x / scrollView.bounds.size.width)];
}

- (void)addCityAnimated:(BOOL)animated {
    ZSRAddCityController *add = [ZSRAddCityController new];
    add.savedIDs = self.cityIDs;
    __weak typeof(self) weakSelf = self;
    add.onSelect = ^(ZSRArea *area) {
        typeof(self) self = weakSelf;
        NSUInteger index = [self.cityIDs indexOfObject:area.areaid];
        if (index == NSNotFound) {
            index = self.pageViews.count;
            [self appendPage:area];
        }
        [self activatePage:index];
        [self.navigationController popToViewController:self animated:YES];
    };
    [self.navigationController setNavigationBarHidden:NO animated:animated];
    [self.navigationController pushViewController:add animated:animated];
}

- (void)buttonClick {
    ZSREditController *editor = [ZSREditController new];
    editor.delegate = self;
    editor.dataSource = self.pageViews;
    [self.navigationController setNavigationBarHidden:NO animated:YES];
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)editControllerView:(ZSREditController *)controller didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self activatePage:indexPath.row];
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)editControllerView:(ZSREditController *)controller deleteRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.pageViews.count < 2) return;
    ZSRPageView *removed = self.pageViews[indexPath.row];
    [removed cancel];
    [ZSRHttpTool removeCacheForArea:removed.area];
    [ZSRAirQuality removeCacheForArea:removed.area];
    [removed removeFromSuperview];
    NSInteger current = self.pageControl.currentPage;
    [self.pageViews removeObjectAtIndex:indexPath.row];
    self.pageControl.numberOfPages = self.pageViews.count;
    [self.view setNeedsLayout];
    [self activatePage:MIN(current - (indexPath.row < current), (NSInteger)self.pageViews.count - 1)];
}
@end
