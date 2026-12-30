#import "ZSRPageView.h"
#import "ZSRTadayViewCell.h"
#import "ZSRWeatherCell.h"
#import "MyData.h"
#import "ZSRArea.h"
#import "ZSRTadayManage.h"
#import "ZSRHttpTool.h"

@interface ZSRPageView () <UITableViewDataSource,UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) MyData *mydata;
@property (nonatomic, strong) UIButton *status;
@property (nonatomic, strong) NSURLSessionDataTask *request;
@property (nonatomic, strong) NSDate *lastSuccess;
@end

@implementation ZSRPageView
- (instancetype)initWithArea:(ZSRArea *)area {
    if ((self = [super initWithFrame:CGRectZero])) {
        _area = area;
        _mydata = [ZSRHttpTool cachedWeatherForArea:area];
        _tableView = [UITableView new];
        _tableView.backgroundColor = UIColor.clearColor;
        _tableView.delegate = self;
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
    CGFloat h = self.status.hidden ? 0 : (self.mydata ? 54 : self.bounds.size.height);
    self.status.frame = CGRectMake(12, 0, self.bounds.size.width - 24, h);
    self.tableView.frame = CGRectMake(0, h, self.bounds.size.width, MAX(0,self.bounds.size.height - h));
}

- (void)showStatus:(NSString *)text retry:(BOOL)retry {
    self.status.userInteractionEnabled = retry;
    self.status.hidden = !text;
    if (text) {
        NSString *title = self.mydata ? text : [NSString stringWithFormat:@"%@\n\n%@", self.area.namecn,text];
        [self.status setTitle:title forState:UIControlStateNormal];
    }
    [self setNeedsLayout];
}

- (void)refreshIfNeeded {
    if (!self.lastSuccess || self.lastSuccess.timeIntervalSinceNow <= -600) [self refresh];
}

- (void)refresh {
    if (self.request) return;
    [self showStatus:self.mydata ? @"正在更新 · 当前为缓存" : @"正在获取天气…" retry:NO];
    __weak typeof(self) weakSelf = self;
    self.request = [ZSRHttpTool requestArea:self.area completion:^(MyData *data, NSString *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self.request = nil;
        [self.tableView.refreshControl endRefreshing];
        if (data) {
            self.mydata = data;
            self.lastSuccess = NSDate.date;
            [self showStatus:nil retry:NO];
            [self.tableView reloadData];
        } else {
            NSString *message = [NSString stringWithFormat:@"%@\n%@点按重试",error,self.mydata ? @"正在显示缓存 · " : @""];
            [self showStatus:message retry:YES];
        }
    }];
}

- (void)cancel {
    [self.request cancel];
    self.request = nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.mydata ? self.mydata.forecast.count + 1 : 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!indexPath.row) {
        ZSRTadayViewCell *cell = [ZSRTadayViewCell tadayCellWithTableView:tableView];
        cell.model = [ZSRTadayManage tadayWeatherWithMyData:self.mydata];
        return cell;
    }
    ZSRWeatherCell *cell = [ZSRWeatherCell weatherCellWithTableView:tableView];
    cell.forecastPartModel = self.mydata.forecast[indexPath.row - 1];
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.row ? 60 : 238;
}
@end
