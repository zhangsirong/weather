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
    label.font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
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
        _time = [self labelAt:1 size:13 weight:UIFontWeightMedium];
        _icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 26, frame.size.width, 25)];
        _icon.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = UIColor.whiteColor;
        [self.contentView addSubview:_icon];
        _temperature = [self labelAt:56 size:17 weight:UIFontWeightSemibold];
        _rain = [self labelAt:77 size:12 weight:UIFontWeightMedium];
        _rain.textColor = [UIColor colorWithRed:0.58 green:0.89 blue:1 alpha:1];
    }
    return self;
}

- (void)showHour:(ZSRHourlyForecast *)hour now:(NSDate *)now {
    BOOL today = [WeatherData isSameDay:hour.time asDate:now];
    NSString *time = [WeatherData localTime:hour.time format:@"H时"];
    self.time.text = !today && [time isEqual:@"0时"] ? @"明日0时" : time;
    BOOL current = floor(hour.time.timeIntervalSince1970 / 3600) == floor(now.timeIntervalSince1970 / 3600);
    self.contentView.backgroundColor = [UIColor colorWithWhite:1 alpha:current ? 0.12 : 0];
    NSString *asset = [WeatherData iconForCondition:hour.conditions];
    UIImage *image = asset ? [UIImage imageNamed:asset] : [UIImage systemImageNamed:@"questionmark.circle"];
    if (hour.night && [hour.conditions isEqual:@"晴"]) image = [UIImage systemImageNamed:@"moon.stars.fill"];
    if (hour.night && [@[@"少云",@"多云"] containsObject:hour.conditions]) image = [UIImage systemImageNamed:@"cloud.moon.fill"];
    self.icon.image = image;
    self.rain.text = hour.rainProbability ? [NSString stringWithFormat:@"%ld%%", lround(hour.rainProbability.doubleValue)] : @"—";
    self.temperature.text = [hour.temperature stringByAppendingString:@"°"];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@%@，%@，%@度，降水概率%@",
        today ? @"今天" : @"明天", time, hour.conditions, hour.temperature, hour.rainProbability ? self.rain.text : @"暂无"];
}
@end

@interface ZSRHourlyView () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UICollectionView *strip;
@property (nonatomic, strong) UILabel *title, *caption, *empty;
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
        _caption = [UILabel new];
        _caption.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _caption.textColor = [UIColor colorWithRed:0.65 green:0.9 blue:1 alpha:1];
        _caption.textAlignment = NSTextAlignmentRight;
        _caption.text = @"降水概率  %";
        [self addSubview:_caption];

        UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
        layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
        layout.minimumLineSpacing = 4;
        layout.itemSize = CGSizeMake(56, 102);
        layout.sectionInset = UIEdgeInsetsMake(0, 10, 0, 10);
        _strip = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
        _strip.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _strip.accessibilityIdentifier = @"hourlyForecast";
        _strip.showsHorizontalScrollIndicator = NO;
        _strip.directionalLockEnabled = YES;
        _strip.backgroundColor = UIColor.clearColor;
        _strip.dataSource = self;
        _strip.delegate = self;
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
    self.title.frame = CGRectMake(14, 9, w/2, 20);
    self.caption.frame = CGRectMake(w/2, 9, w/2-14, 20);
    self.strip.frame = self.empty.frame = CGRectMake(0, 34, w, 102);
}

- (void)showHours:(NSArray<ZSRHourlyForecast *> *)hours now:(NSDate *)now {
    BOOL reset = ![self.hours.firstObject.time isEqual:hours.firstObject.time];
    self.hours = hours;
    self.now = now;
    self.strip.hidden = self.caption.hidden = !hours.count;
    self.empty.hidden = hours.count > 0;
    self.title.text = hours.count && hours.count < 24 ? @"逐时预报 · 部分" : @"24 小时预报";
    [self.strip reloadData];
    if (reset) self.strip.contentOffset = CGPointZero;
    [self updateCaption];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateCaption];
}

- (void)updateCaption {
    NSIndexPath *first = [self.strip.indexPathsForVisibleItems sortedArrayUsingSelector:@selector(compare:)].firstObject;
    if (!self.hours.count || first.item >= self.hours.count) return;
    BOOL today = [WeatherData isSameDay:self.hours[first.item].time asDate:self.now];
    NSString *text = today ? @"今天 · 降水概率 %" : @"明天 · 降水概率 %";
    if (![self.caption.text isEqual:text]) self.caption.text = text;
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
