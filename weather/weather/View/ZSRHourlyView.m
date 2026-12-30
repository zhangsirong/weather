#import "ZSRHourlyView.h"
#import "WeatherData.h"
#import "MyData.h"

// Adjacent cells meet at the midpoint between observations. This keeps the
// temperature and its dot together during reuse, rotation and horizontal pans.
@interface ZSRTemperaturePoint : UIView
@property (nonatomic) CGFloat left, centerDepth, right;
@end

@implementation ZSRTemperaturePoint
- (void)drawRect:(CGRect)rect {
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGFloat span = MAX(0, h - 10);
    CGPoint dot = CGPointMake(w / 2, 5 + self.centerDepth * span);
    UIColor *gold = [UIColor colorWithRed:1 green:0.82 blue:0.43 alpha:1];
    if (self.left >= 0 || self.right >= 0) {
        CGPoint start = self.left < 0 ? dot : CGPointMake(0, 5 + self.left * span);
        CGPoint end = self.right < 0 ? dot : CGPointMake(w, 5 + self.right * span);
        UIBezierPath *line = [UIBezierPath bezierPath];
        [line moveToPoint:start];
        [line addLineToPoint:dot];
        [line addLineToPoint:end];
        UIBezierPath *area = [line copy];
        [area addLineToPoint:CGPointMake(end.x, h)];
        [area addLineToPoint:CGPointMake(start.x, h)];
        [area closePath];
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSaveGState(ctx);
        [area addClip];
        NSArray *colors = @[(id)[gold colorWithAlphaComponent:0.23].CGColor, (id)[gold colorWithAlphaComponent:0].CGColor];
        CGGradientRef fill = CGGradientCreateWithColors(NULL, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(ctx, fill, CGPointZero, CGPointMake(0, h), 0);
        CGGradientRelease(fill);
        CGContextRestoreGState(ctx);
        line.lineWidth = 2;
        line.lineJoinStyle = kCGLineJoinRound;
        [gold setStroke];
        [line stroke];
    }
    UIBezierPath *point = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(dot.x-3, dot.y-3, 6, 6)];
    point.lineWidth = 1.5;
    [UIColor.whiteColor setFill];
    [point fill];
    [gold setStroke];
    [point stroke];
}
@end

@interface ZSRHourCell : UICollectionViewCell
@property (nonatomic, strong) UILabel *time, *temperature, *rain;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) ZSRTemperaturePoint *plot;
@property (nonatomic, copy) void (^openDetail)(void);
@end

@implementation ZSRHourCell

- (UILabel *)labelWithSize:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    label.font = [UIFontMetrics.defaultMetrics scaledFontForFont:font maximumPointSize:MIN(18, size + 3)];
    label.adjustsFontForContentSizeCategory = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitStaticText;
        self.accessibilityHint = @"轻点两下，查看时段降水量、体感温度和风速";
        self.contentView.layer.cornerRadius = 12;
        _time = [self labelWithSize:13 weight:UIFontWeightMedium];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = UIColor.whiteColor;
        [self.contentView addSubview:_icon];
        _temperature = [self labelWithSize:17 weight:UIFontWeightSemibold];
        _plot = [ZSRTemperaturePoint new];
        _plot.opaque = NO;
        _plot.backgroundColor = UIColor.clearColor;
        _plot.contentMode = UIViewContentModeRedraw;
        _plot.userInteractionEnabled = NO;
        [self.contentView addSubview:_plot];
        _rain = [self labelWithSize:13 weight:UIFontWeightMedium];
        _rain.textColor = [UIColor colorWithRed:0.58 green:0.89 blue:1 alpha:1];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openHour)]];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.contentView.bounds), h = CGRectGetHeight(self.contentView.bounds);
    CGFloat iconSize = h >= 125 ? 25 : 20;
    self.time.frame = CGRectMake(1, 0, w-2, 21);
    self.icon.frame = CGRectMake(0, 22, w, iconSize);
    self.temperature.frame = CGRectMake(0, 23+iconSize, w, 22);
    self.rain.frame = CGRectMake(0, h-22, w, 21);
    self.plot.frame = CGRectMake(0, 45+iconSize, w, MAX(0, h-67-iconSize));
}

- (void)openHour {
    if (self.openDetail) self.openDetail();
}

- (BOOL)accessibilityActivate {
    [self openHour];
    return self.openDetail != nil;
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
@property (nonatomic) CGFloat midTemperature, temperatureSpan;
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
        layout.minimumLineSpacing = 0;
        layout.itemSize = CGSizeMake(68, 132);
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
    CGFloat h = MAX(0, self.bounds.size.height - 51);
    if (w <= 16 || h <= 0) return;
    UICollectionViewFlowLayout *layout = (UICollectionViewFlowLayout *)self.strip.collectionViewLayout;
    w -= 16;
    NSInteger count = MAX(1, lround(w / 69));
    CGFloat width = floor(w / count);
    CGFloat inset = (w - width * count) / 2;
    if (width > 0 && (!CGSizeEqualToSize(layout.itemSize, CGSizeMake(width, h)) || layout.sectionInset.left != inset)) {
        CGFloat index = MAX(0, self.strip.contentOffset.x / layout.itemSize.width);
        layout.itemSize = CGSizeMake(width, h);
        layout.sectionInset = UIEdgeInsetsMake(0, inset, 0, inset);
        self.strip.contentOffset = CGPointMake(MIN(index * width, MAX(0, self.hours.count * width + 2 * inset - w)), 0);
    }
    self.strip.frame = self.empty.frame = CGRectMake(8, 44, w, h);
}

- (void)showHours:(NSArray<ZSRHourlyForecast *> *)hours now:(NSDate *)now {
    BOOL reset = ![self.hours.firstObject.time isEqual:hours.firstObject.time];
    self.hours = hours;
    self.now = now;
    // A shared, nonzero scale keeps flat forecasts flat and avoids magnifying
    // single-degree changes. Use the same rounded values as the labels.
    CGFloat low = hours.firstObject.temperature.doubleValue, high = low;
    for (ZSRHourlyForecast *hour in hours) {
        low = MIN(low, hour.temperature.doubleValue);
        high = MAX(high, hour.temperature.doubleValue);
    }
    self.midTemperature = (low + high) / 2;
    self.temperatureSpan = MAX(4, high - low);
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
            @"横滑查看气温变化，点按任一时段可看详情。折线断开表示中间缺少预报。\n\n"
             "以 13–14 时为例，温度点代表 14 时气温，降水概率是这整小时内降水量超过 0.1 毫米的可能性。\n\n"
             "天气图标和降水概率来自不同指标，因此雨天图标旁也可能显示 0%。缺少概率时显示「—」。\n\n"
             "时间均为北京时间。「明」表示明天，23–24 时结束于次日零点。数据来自 Open-Meteo。");
    }
}

static NSString *measurement(NSNumber *number, NSString *unit) {
    return number ? [NSString stringWithFormat:@"%@%@", number.stringValue, unit] : @"暂无";
}

- (void)openDetailsForHour:(ZSRHourlyForecast *)hour {
    if (!self.onDetail) return;
    NSDate *start = [hour.time dateByAddingTimeInterval:-3600];
    NSString *day = [WeatherData isSameDay:start asDate:self.now] ? @"今天" : @"明天";
    long h = [WeatherData localTime:start format:@"H"].integerValue;
    NSString *title = [NSString stringWithFormat:@"逐时详情 · %@%ld–%ld时", day, h, h + 1];
    NSString *body = [NSString stringWithFormat:
        @"%@  ·  降水概率 %@\n降水量 %@  ·  平均紫外线指数 %@\n\n"
         "%@ 气温 %@°C\n体感 %@  ·  风速 %@\n\n时间均为北京时间",
        hour.conditions, measurement(hour.rainProbability, @"%"),
        measurement(hour.precipitation, @" mm"), measurement(hour.uvIndex, @""),
        [WeatherData localTime:hour.time format:@"M月d日 HH:mm"], hour.temperature,
        measurement(hour.feelsLike, @"°C"), measurement(hour.windSpeed, @" km/h")];
    self.onDetail(title, body);
}

- (CGFloat)depth:(ZSRHourlyForecast *)hour {
    return 0.5 + (self.midTemperature - hour.temperature.doubleValue) / self.temperatureSpan;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.hours.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    ZSRHourCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"hour" forIndexPath:indexPath];
    cell.accessibilityIdentifier = [NSString stringWithFormat:@"hour.%ld", (long)indexPath.item];
    NSUInteger i = indexPath.item;
    ZSRHourlyForecast *hour = self.hours[i];
    [cell showHour:hour now:self.now];
    __weak typeof(self) weakSelf = self;
    cell.openDetail = ^{ [weakSelf openDetailsForHour:hour]; };
    ZSRHourlyForecast *before = i > 0 ? self.hours[i-1] : nil;
    ZSRHourlyForecast *after = i+1 < self.hours.count ? self.hours[i+1] : nil;
    CGFloat center = [self depth:hour];
    cell.plot.centerDepth = center;
    cell.plot.left = before && [hour.time timeIntervalSinceDate:before.time] == 3600 ? ([self depth:before] + center) / 2 : -1;
    cell.plot.right = after && [after.time timeIntervalSinceDate:hour.time] == 3600 ? ([self depth:after] + center) / 2 : -1;
    [cell.plot setNeedsDisplay];
    return cell;
}
@end
