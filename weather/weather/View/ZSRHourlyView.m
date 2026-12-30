#import "ZSRHourlyView.h"
#import "WeatherData.h"
#import "MyData.h"

@interface ZSRHourCell : UICollectionViewCell
@property (nonatomic, strong) UILabel *time, *temperature, *rain;
@property (nonatomic, strong) UIImageView *icon;
@end

@implementation ZSRHourCell

- (UILabel *)labelAt:(CGFloat)y size:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, y, self.bounds.size.width, 21)];
    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    label.font = [UIFontMetrics.defaultMetrics scaledFontForFont:font maximumPointSize:MIN(18, size + 3)];
    label.adjustsFontForContentSizeCategory = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitStaticText;
        self.contentView.layer.cornerRadius = 12;
        _time = [self labelAt:0 size:13 weight:UIFontWeightMedium];
        _icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 23, frame.size.width, 25)];
        _icon.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = UIColor.whiteColor;
        [self.contentView addSubview:_icon];
        _temperature = [self labelAt:50 size:17 weight:UIFontWeightSemibold];
        _rain = [self labelAt:71 size:13 weight:UIFontWeightMedium];
        _rain.textColor = [UIColor colorWithRed:0.58 green:0.89 blue:1 alpha:1];
    }
    return self;
}

- (void)showHour:(ZSRHourlyForecast *)hour now:(NSDate *)now {
    NSDate *start = [hour.time dateByAddingTimeInterval:-3600];
    BOOL today = [WeatherData isSameDay:start asDate:now];
    long h = [WeatherData localTime:start format:@"H"].integerValue;
    // Attribute 23–24 to the day it starts on, then mark each next-day slot.
    self.time.text = [NSString stringWithFormat:@"%@%ld–%ld时", today ? @"" : @"明", h, h + 1];
    BOOL current = [now compare:start] != NSOrderedAscending && [now compare:hour.time] == NSOrderedAscending;
    self.contentView.backgroundColor = [UIColor colorWithWhite:1 alpha:current ? 0.12 : 0];
    NSString *asset = [WeatherData iconForCondition:hour.conditions];
    UIImage *image = asset ? [UIImage imageNamed:asset] : [UIImage systemImageNamed:@"questionmark.circle"];
    if (hour.night && [hour.conditions isEqual:@"晴"]) image = [UIImage systemImageNamed:@"moon.stars.fill"];
    if (hour.night && [@[@"少云",@"多云"] containsObject:hour.conditions]) image = [UIImage systemImageNamed:@"cloud.moon.fill"];
    self.icon.image = image;
    self.rain.text = hour.rainProbability ? [NSString stringWithFormat:@"%ld%%", lround(hour.rainProbability.doubleValue)] : @"—";
    self.temperature.text = [hour.temperature stringByAppendingString:@"°"];
    NSString *end = h == 23 ? @"明天0时" : [NSString stringWithFormat:@"%ld时", h + 1];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@%ld时至%@，%@，降水概率%@，%@气温%@度",
        today ? @"今天" : @"明天", h, end, hour.conditions, hour.rainProbability ? self.rain.text : @"暂无",
        end, hour.temperature];
}
@end

@interface ZSRHourlyView () <UICollectionViewDataSource>
@property (nonatomic, strong) UICollectionView *strip;
@property (nonatomic, strong) UILabel *title, *empty;
@property (nonatomic, strong) UIButton *info;
@property (nonatomic, copy) NSArray<ZSRHourlyForecast *> *hours;
@property (nonatomic, strong) NSDate *now;
@end

@implementation ZSRHourlyView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _title = [UILabel new];
        _title.textColor = UIColor.whiteColor;
        _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _title.text = @"24 小时预报";
        [self addSubview:_title];
        _info = [UIButton buttonWithType:UIButtonTypeSystem];
        _info.tintColor = [UIColor colorWithRed:0.65 green:0.9 blue:1 alpha:1];
        _info.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _info.titleLabel.adjustsFontSizeToFitWidth = YES;
        _info.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
        [_info setImage:[UIImage systemImageNamed:@"info.circle"] forState:UIControlStateNormal];
        [_info setTitle:@" 时段降水概率 · 结束时气温" forState:UIControlStateNormal];
        _info.accessibilityIdentifier = @"hourlyInfo";
        _info.accessibilityLabel = @"查看逐时降水概率和气温说明";
        [_info addTarget:self action:@selector(showExplanation) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_info];

        UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
        layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
        layout.minimumLineSpacing = 4;
        layout.itemSize = CGSizeMake(68, 94);
        layout.sectionInset = UIEdgeInsetsMake(0, 10, 0, 10);
        _strip = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
        _strip.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _strip.accessibilityIdentifier = @"hourlyForecast";
        _strip.showsHorizontalScrollIndicator = NO;
        _strip.directionalLockEnabled = YES;
        _strip.backgroundColor = UIColor.clearColor;
        _strip.dataSource = self;
        _strip.allowsSelection = NO;
        [_strip registerClass:ZSRHourCell.class forCellWithReuseIdentifier:@"hour"];
        [self addSubview:_strip];

        _empty = [UILabel new];
        _empty.font = [UIFont systemFontOfSize:14];
        _empty.textColor = [UIColor colorWithWhite:1 alpha:0.82];
        _empty.text = @"暂无逐时数据，下拉可刷新";
        _empty.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_empty];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat margin = w < 300 ? 10 : 14;
    self.title.frame = CGRectMake(margin, 0, ceil(self.title.intrinsicContentSize.width), 44);
    CGFloat x = CGRectGetMaxX(self.title.frame) + 6;
    self.info.frame = CGRectMake(x, 0, MAX(0, w - margin - x), 44);
    self.strip.frame = self.empty.frame = CGRectMake(0, 44, w, 94);
}

- (void)showHours:(NSArray<ZSRHourlyForecast *> *)hours now:(NSDate *)now {
    BOOL reset = ![self.hours.firstObject.time isEqual:hours.firstObject.time];
    self.hours = hours;
    self.now = now;
    self.strip.hidden = self.info.hidden = !hours.count;
    self.empty.hidden = hours.count > 0;
    self.title.text = hours.count && hours.count < 24 ? @"逐时 · 部分" : @"24 小时预报";
    [self setNeedsLayout];
    [self.strip reloadData];
    if (reset) self.strip.contentOffset = CGPointZero;
}

- (void)showExplanation {
    if (self.onDetail) {
        self.onDetail(@"逐时预报说明",
            @"以 13–14 时为例，气温是 14 时的预报值，降水概率是这整小时内降水量超过 0.1 毫米的可能性。\n\n"
             "天气图标和降水概率来自不同指标，因此雨天图标旁也可能显示 0%。缺少概率时显示「—」。\n\n"
             "时间均为北京时间。「明」表示明天，23–24 时结束于次日零点。数据来自 Open-Meteo。");
    }
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.hours.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    ZSRHourCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"hour" forIndexPath:indexPath];
    cell.accessibilityIdentifier = [NSString stringWithFormat:@"hour.%ld", (long)indexPath.item];
    [cell showHour:self.hours[indexPath.item] now:self.now];
    return cell;
}
@end
