#import "ZSREditController.h"
#import "ZSRPageView.h"
#import "ZSRArea.h"
#import "WeatherData.h"
#import "MyData.h"

@interface ZSREditController ()
@property (nonatomic, strong) NSTimer *summaryTimer;
@end

@implementation ZSREditController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"城市管理";
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0, 0, self.view.bounds.size.width, 64);
    [button setTitle:@"添加城市" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(addCity) forControlEvents:UIControlEventTouchUpInside];
    self.tableView.tableFooterView = button;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 66;
}

- (NSArray<NSNotificationName> *)summaryNotifications {
    return @[ZSRPageViewDidUpdateNotification, UIApplicationDidBecomeActiveNotification,
             UIApplicationSignificantTimeChangeNotification];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    for (NSNotificationName name in self.summaryNotifications) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(updateSummaries:) name:name object:nil];
    }
    [self updateSummaries:nil];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.summaryTimer invalidate];
    for (NSNotificationName name in self.summaryNotifications) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:name object:nil];
    }
}

// Keep the list current without fetching every saved city or interrupting swipe-to-delete.
- (void)updateSummaries:(NSNotification *)note {
    NSDate *now = NSDate.date;
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        NSIndexPath *path = [self.tableView indexPathForCell:cell];
        if (path && path.row < self.dataSource.count)
            [self configureCell:cell page:self.dataSource[path.row] now:now];
    }
    NSDate *next = [WeatherData nextMidnightAfter:now];
    for (ZSRPageView *page in self.dataSource) {
        if (![WeatherData shouldRefreshSince:page.lastSuccess now:now])
            next = [next earlierDate:[page.lastSuccess dateByAddingTimeInterval:ZSRWeatherRefreshInterval]];
        if (![WeatherData isObservationStale:page.mydata.time now:now])
            next = [next earlierDate:[page.mydata.time dateByAddingTimeInterval:ZSRObservationLifetime]];
    }
    [self.summaryTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.summaryTimer = [[NSTimer alloc] initWithFireDate:next interval:0 repeats:NO block:^(NSTimer *timer) {
        [weakSelf updateSummaries:nil];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.summaryTimer forMode:NSRunLoopCommonModes];
}

- (void)addCity {
    [self.delegate addCityAnimated:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.dataSource.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"editCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"editCell"];
    [self configureCell:cell page:self.dataSource[path.row] now:NSDate.date];
    return cell;
}

- (void)configureCell:(UITableViewCell *)cell page:(ZSRPageView *)page now:(NSDate *)now {
    cell.accessibilityIdentifier = page.area.areaid;
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = [page.area.namecn isEqual:page.area.description] ? page.area.namecn :
        [NSString stringWithFormat:@"%@  ·  %@", page.area.namecn,page.area.description];
    content.secondaryText = [WeatherData summaryForData:page.mydata lastSuccess:page.lastSuccess now:now];
    content.secondaryTextProperties.numberOfLines = 0;
    content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    cell.contentConfiguration = content;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [self.delegate editControllerView:self didSelectRowAtIndexPath:path];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)path {
    return self.dataSource.count > 1;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style == UITableViewCellEditingStyleDelete) {
        [self.delegate editControllerView:self deleteRowAtIndexPath:path];
        [self.tableView reloadData];
    }
}
@end
