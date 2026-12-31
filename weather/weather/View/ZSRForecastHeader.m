#import "ZSRForecastHeader.h"
#import "ZSRCurrentWeatherView.h"
#import "ZSRHourlyView.h"
#import "ZSRTadayManage.h"
#import "WeatherData.h"
#import "MyData.h"
#import "ForecastPart.h"
#import "ZSRAirQuality.h"
#import "ZSRLifeIndex.h"

// Daylight is shown as elapsed time between the two events, not solar altitude.
@interface ZSRDaylightArc : UIView
@property (nonatomic) CGFloat fraction;
@end

@implementation ZSRDaylightArc
- (void)drawRect:(CGRect)rect {
    CGFloat width = self.bounds.size.width, base = self.bounds.size.height - 4;
    UIColor *gold = [UIColor colorWithRed:1 green:0.8 blue:0.34 alpha:1];
    UIBezierPath *arc = [UIBezierPath bezierPath];
    [arc moveToPoint:CGPointMake(0, base)];
    [arc addQuadCurveToPoint:CGPointMake(width, base) controlPoint:CGPointMake(width / 2, 14 - base)];
    arc.lineWidth = 2;
    [[UIColor colorWithWhite:1 alpha:0.35] setStroke];
    [arc stroke];
    CGFloat x = self.fraction * width;
    if (self.fraction > 0) {
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, CGRectMake(0, 0, x, base + 2));
        [gold setStroke];
        [arc stroke];
        CGContextRestoreGState(ctx);
    }
    if (self.fraction >= 0 && self.fraction <= 1) {
        CGFloat y = base - 4 * (base - 7) * self.fraction * (1 - self.fraction);
        [[gold colorWithAlphaComponent:0.2] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-9, y-9, 18, 18)] fill];
        [gold setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-5, y-5, 10, 10)] fill];
    }
    [[UIColor colorWithWhite:1 alpha:0.35] setFill];
    UIRectFill(CGRectMake(0, base, width, 1));
}
@end

static UILabel *label(UIView *parent, NSString *text, CGFloat size, UIFontWeight weight) {
    UILabel *view = [UILabel new];
    view.text = text;
    view.font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    view.textColor = [UIColor colorWithWhite:1 alpha:size >= 15 ? 1 : 0.83];
    view.adjustsFontSizeToFitWidth = YES;
    view.minimumScaleFactor = 0.68;
    view.userInteractionEnabled = NO;
    [parent addSubview:view];
    return view;
}

static void style(UIView *card) {
    card.backgroundColor = [UIColor colorWithRed:0.035 green:0.115 blue:0.20 alpha:0.37];
    card.layer.cornerRadius = 18;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.17].CGColor;
    card.clipsToBounds = YES;
}

@interface ZSRForecastHeader ()
@property (nonatomic, strong) ZSRCurrentWeatherView *current;
@property (nonatomic, strong) UIButton *outingButton;
@property (nonatomic, strong) UILabel *outingText;
@property (nonatomic, strong) UIImageView *outingIcon, *outingDisclosure;
@property (nonatomic, strong) ZSRLifeIndex *outing;
@property (nonatomic, strong) ZSRHourlyView *hourly;
@property (nonatomic, strong) UIControl *airCard;
@property (nonatomic, strong) UILabel *airTitle, *airValue, *airCategory, *airPM, *airStatus, *airSource;
@property (nonatomic, strong) UIView *solarCard, *lifeCard;
@property (nonatomic, strong) UILabel *sunTitle, *rise, *set, *duration, *lifeTitle, *lifeHint;
@property (nonatomic, strong) ZSRDaylightArc *arc;
@property (nonatomic, copy) NSArray<UIButton *> *buttons;
@property (nonatomic, copy) NSArray<ZSRLifeIndex *> *indices;
@property (nonatomic, strong) ZSRAirQuality *air;
@property (nonatomic) BOOL canRetryAir;
@end

@implementation ZSRForecastHeader
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _current = [ZSRCurrentWeatherView new];
        _hourly = [ZSRHourlyView new];
        [self addSubview:_current];
        [self setupOuting];
        [self addSubview:_hourly];
        style(_hourly);
        [self setupAir];
        [self setupSolar];
        [self setupLife];
        // The air service may be the only one available on first launch.
        _current.hidden = _outingButton.hidden = _hourly.hidden = _solarCard.hidden = _lifeCard.hidden = YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(typeSizeChanged:)
            name:UIContentSizeCategoryDidChangeNotification object:nil];
    }
    return self;
}

- (void)setupOuting {
    _outingButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _outingButton.accessibilityIdentifier = @"outingAdvice";
    _outingButton.accessibilityHint = @"查看出行建议的时间范围和天气依据";
    _outingButton.backgroundColor = [UIColor colorWithRed:0.08 green:0.31 blue:0.43 alpha:0.56];
    _outingButton.layer.cornerRadius = 16;
    _outingButton.layer.cornerCurve = kCACornerCurveContinuous;
    [_outingButton addTarget:self action:@selector(openOuting) forControlEvents:UIControlEventTouchUpInside];
    _outingIcon = [UIImageView new];
    _outingIcon.tintColor = [UIColor colorWithRed:0.56 green:0.97 blue:0.91 alpha:1];
    _outingIcon.contentMode = UIViewContentModeScaleAspectFit;
    _outingDisclosure = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _outingDisclosure.tintColor = [UIColor colorWithWhite:1 alpha:0.68];
    _outingDisclosure.contentMode = UIViewContentModeScaleAspectFit;
    [_outingButton addSubview:_outingIcon];
    [_outingButton addSubview:_outingDisclosure];
    _outingText = label(_outingButton, nil, 15, UIFontWeightMedium);
    _outingText.numberOfLines = 0;
    _outingText.adjustsFontSizeToFitWidth = NO;
    _outingText.font = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:15 weight:UIFontWeightMedium]
                                                      maximumPointSize:22];
    _outingText.adjustsFontForContentSizeCategory = YES;
    [self addSubview:_outingButton];
}

- (void)openOuting {
    if (self.onDetail && self.outing)
        self.onDetail(@"出行建议", [self.outing.detail stringByAppendingString:@"\n\n根据天气预报在本机估算，时间均为北京时间。"]);
}

- (void)setupAir {
    _airCard = [UIControl new];
    style(_airCard);
    [self addSubview:_airCard];
    _airCard.isAccessibilityElement = YES;
    _airCard.accessibilityTraits = UIAccessibilityTraitButton;
    _airCard.accessibilityIdentifier = @"airQuality";
    [_airCard addTarget:self action:@selector(openAir) forControlEvents:UIControlEventTouchUpInside];
    _airTitle = label(_airCard, @"空气质量 · AQI", 15, UIFontWeightSemibold);
    _airValue = label(_airCard, nil, 30, UIFontWeightSemibold);
    _airCategory = label(_airCard, nil, 14, UIFontWeightMedium);
    _airCategory.numberOfLines = 2;
    _airPM = label(_airCard, nil, 13, UIFontWeightMedium);
    _airStatus = label(_airCard, nil, 12, UIFontWeightMedium);
    _airSource = label(_airCard, @"和风天气", 11, UIFontWeightRegular);
}

- (void)setupSolar {
    _solarCard = [UIView new];
    style(_solarCard);
    [self addSubview:_solarCard];
    _sunTitle = label(_solarCard, @"日出日落", 15, UIFontWeightSemibold);
    _arc = [ZSRDaylightArc new];
    _arc.backgroundColor = UIColor.clearColor;
    _arc.contentMode = UIViewContentModeRedraw;
    [_solarCard addSubview:_arc];
    _rise = label(_solarCard, nil, 16, UIFontWeightSemibold);
    _rise.accessibilityIdentifier = @"sunrise";
    _set = label(_solarCard, nil, 16, UIFontWeightSemibold);
    _set.accessibilityIdentifier = @"sunset";
    _set.textAlignment = NSTextAlignmentRight;
    _duration = label(_solarCard, nil, 12, UIFontWeightRegular);
    _duration.textAlignment = NSTextAlignmentCenter;
}

- (void)setupLife {
    _lifeCard = [UIView new];
    style(_lifeCard);
    [self addSubview:_lifeCard];
    _lifeTitle = label(_lifeCard, @"生活指数", 15, UIFontWeightSemibold);
    _lifeHint = label(_lifeCard, @"点按查看依据", 12, UIFontWeightRegular);
    _lifeHint.textAlignment = NSTextAlignmentRight;
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *item = [UIButton buttonWithType:UIButtonTypeSystem];
        item.tag = i;
        [item addTarget:self action:@selector(openIndex:) forControlEvents:UIControlEventTouchUpInside];
        [_lifeCard addSubview:item];
        [buttons addObject:item];
    }
    self.buttons = buttons;
}

- (void)showWeather:(MyData *)data now:(NSDate *)now {
    self.current.hidden = self.outingButton.hidden = self.hourly.hidden = self.solarCard.hidden = self.lifeCard.hidden = NO;
    self.current.model = [ZSRTadayManage tadayWeatherWithMyData:data];
    self.hourly.onDetail = self.onDetail;
    [self.hourly showHours:[WeatherData hoursForData:data now:now] now:now];
    [self updateLocalForecast:data now:now];
    [self setNeedsLayout];
}

- (void)updateLocalForecast:(MyData *)data now:(NSDate *)now {
    [self showDay:[WeatherData dayForData:data now:now] now:now];
    self.outing = [ZSRLifeIndex outingForData:data now:now];
    if (![self.outingText.text isEqualToString:self.outing.value]) {
        self.outingText.text = self.outing.value;
        self.outingButton.accessibilityLabel = [@"出行建议，" stringByAppendingString:self.outing.value];
        [self setNeedsLayout];
    }
    self.outingIcon.image = [UIImage systemImageNamed:self.outing.symbolName] ?: [UIImage systemImageNamed:@"location.fill"];
    self.indices = [ZSRLifeIndex indicesForData:data now:now];
    [self configureLifeButtons];
}

- (void)typeSizeChanged:(NSNotification *)note {
    if (self.indices.count) [self configureLifeButtons];
    [self setNeedsLayout];
}

- (void)configureLifeButtons {
    UIFont *caption = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:12] maximumPointSize:18];
    UIFont *value = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]
                                                   maximumPointSize:22];
    NSArray *colors = @[[UIColor colorWithRed:0.61 green:0.86 blue:1 alpha:1],
                        [UIColor colorWithRed:0.52 green:0.95 blue:0.88 alpha:1],
                        [UIColor colorWithRed:1 green:0.8 blue:0.32 alpha:1],
                        [UIColor colorWithRed:0.82 green:0.79 blue:1 alpha:1]];
    for (UIButton *button in self.buttons) {
        ZSRLifeIndex *index = self.indices[button.tag];
        UIButtonConfiguration *config = UIButtonConfiguration.plainButtonConfiguration;
        config.contentInsets = NSDirectionalEdgeInsetsMake(0, 1, 0, 1);
        config.image = [[UIImage systemImageNamed:index.symbolName] imageWithTintColor:colors[button.tag]
                                                                     renderingMode:UIImageRenderingModeAlwaysOriginal];
        config.imagePlacement = NSDirectionalRectEdgeTop;
        config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
        config.imagePadding = 6;
        config.titlePadding = 3;
        config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:index.title attributes:@{
            NSFontAttributeName:caption, NSForegroundColorAttributeName:[UIColor colorWithWhite:1 alpha:0.8]}];
        config.attributedSubtitle = [[NSAttributedString alloc] initWithString:index.value attributes:@{
            NSFontAttributeName:value, NSForegroundColorAttributeName:UIColor.whiteColor}];
        button.configuration = config;
        button.subtitleLabel.numberOfLines = 1;
        button.subtitleLabel.adjustsFontSizeToFitWidth = YES;
        button.accessibilityIdentifier = [@"life." stringByAppendingString:index.title];
        button.accessibilityLabel = [NSString stringWithFormat:@"%@，%@",index.title,index.value];
        button.accessibilityHint = @"查看当日和逐时判断依据";
    }
}

- (void)showDay:(ForecastPart *)day now:(NSDate *)now {
    self.rise.text = day.sunrise ? [WeatherData localTime:day.sunrise format:@"HH:mm"] : @"—";
    self.set.text = day.sunset ? [WeatherData localTime:day.sunset format:@"HH:mm"] : @"—";
    self.rise.accessibilityLabel = [@"日出 " stringByAppendingString:self.rise.text];
    self.set.accessibilityLabel = [@"日落 " stringByAppendingString:self.set.text];
    self.arc.hidden = !day.sunrise || !day.sunset;
    if (self.arc.hidden) {
        self.duration.text = @"暂无日照时长";
        return;
    }
    NSTimeInterval length = [day.sunset timeIntervalSinceDate:day.sunrise];
    // Both clocks are displayed to the minute. Keep the duration consistent.
    long minutes = (long)floor(day.sunset.timeIntervalSince1970 / 60) - (long)floor(day.sunrise.timeIntervalSince1970 / 60);
    self.duration.text = [NSString stringWithFormat:@"白昼 %ld 小时 %02ld 分",minutes/60,minutes%60];
    self.arc.fraction = [now timeIntervalSinceDate:day.sunrise] / length;
    [self.arc setNeedsDisplay];
}

static NSString *particle(NSNumber *pm) {
    return pm ? [NSString stringWithFormat:@"%.1f", pm.doubleValue] : @"—";
}

- (void)showAir:(ZSRAirQuality *)air loading:(BOOL)loading error:(NSString *)message cached:(BOOL)cached now:(NSDate *)now {
    self.air = air;
    BOOL expired = [air isStaleAt:now];
    self.canRetryAir = !loading && (message || !air || expired);
    self.airCard.enabled = !loading;
    self.airTitle.text = [NSString stringWithFormat:@"空气质量 · %@%@", air.standard ?: @"AQI",
                          self.canRetryAir || loading ? @"" : @"  ›"];
    self.airValue.text = air ? @(air.index).stringValue : @"—";
    UIColor *color = [UIColor colorWithRed:0.50 green:0.96 blue:0.77 alpha:1];
    if (air.index > 50) color = [UIColor colorWithRed:1 green:0.86 blue:0.49 alpha:1];
    if (air.index > 100) color = [UIColor colorWithRed:1 green:0.70 blue:0.49 alpha:1];
    if (air.index > 150) color = [UIColor colorWithRed:1 green:0.61 blue:0.66 alpha:1];
    self.airValue.textColor = air && !expired ? color : UIColor.whiteColor;
    self.airCategory.text = air ? air.category : (loading ? @"正在更新" : @"暂无");
    self.airPM.text = air ? [NSString stringWithFormat:@"PM2.5  %@ μg/m³",particle(air.pm25)] : message;
    NSString *stamp = air ? [WeatherData localTime:air.time format:expired ? @"M/d HH:mm" : @"HH:mm"] : @"";
    NSString *state = expired ? @"过期" : (cached ? @"缓存" : @"获取");
    NSString *status = air ? [NSString stringWithFormat:@"%@ %@",state,stamp] : @"";
    if (self.canRetryAir) status = air ? [status stringByAppendingString:@" · 重试"] : @"点按重试";
    if (loading) status = !air ? @"获取空气数据…" :
        (expired ? @"缓存已过期 · 更新中" : [NSString stringWithFormat:@"更新中 · %@", stamp]);
    self.airStatus.text = status;
    self.airCard.accessibilityLabel = [@[self.airTitle.text,self.airValue.text,self.airCategory.text,self.airPM.text ?: @"",
                                        self.airStatus.text,self.airSource.text] componentsJoinedByString:@"，"];
    self.airCard.accessibilityHint = loading ? nil : (self.canRetryAir ? @"重试空气质量请求" : @"查看颗粒物和数据来源");
}

- (void)openAir {
    if (self.canRetryAir) {
        if (self.onAirRetry) self.onAirRetry();
    } else if (self.air && self.onDetail) {
        NSString *info = [NSString stringWithFormat:@"PM2.5  %@ μg/m³\nPM10  %@ μg/m³\n%@\n\n和风天气 · %@，时间为本机获取时间。空气质量仅供参考。\n%@",
                          particle(self.air.pm25),particle(self.air.pm10),self.airStatus.text, self.air.standard,
                          [self.air.attributions componentsJoinedByString:@"\n"]];
        self.onDetail([NSString stringWithFormat:@"%@ %ld · %@",self.air.standard,(long)self.air.index,self.air.category], info);
    }
}

- (void)openIndex:(UIButton *)button {
    ZSRLifeIndex *index = self.indices[button.tag];
    if (self.onDetail) self.onDetail([NSString stringWithFormat:@"%@ · %@",index.title,index.value],
                                     [index.detail stringByAppendingString:@"\n\n根据天气数据在本机估算，仅供参考。"]);
}

// Fit the short, wide pane above the Duo hinge by moving hourly and air
// to a second column. Keep both columns in the same scroll view.
- (BOOL)largeText {
    return UIContentSizeCategoryCompareToCategory(self.traitCollection.preferredContentSizeCategory,
                                                  UIContentSizeCategoryExtraExtraLarge) != NSOrderedAscending;
}

- (CGFloat)outingHeightForWidth:(CGFloat)width {
    CGSize fit = [self.outingText sizeThatFits:CGSizeMake(MAX(1, width - 64), CGFLOAT_MAX)];
    return MAX(44, ceil(fit.height) + 14);
}

- (CGSize)sizeThatFits:(CGSize)size {
    if (self.current.hidden) return CGSizeMake(MIN(size.width, 340), 140);
    return CGSizeMake(size.width, [self layoutForecast:size apply:NO]);
}

- (void)layoutAirCard:(CGRect)frame {
    self.airCard.frame = frame;
    CGFloat width = frame.size.width - 24;
    self.airTitle.frame = CGRectMake(12, 9, width, 21);
    self.airValue.frame = CGRectMake(12, 31, MIN(58, width*0.4), 39);
    CGFloat categoryX = CGRectGetMaxX(self.airValue.frame) + 3;
    self.airCategory.frame = CGRectMake(categoryX, 31, frame.size.width-categoryX-10, 39);
    self.airPM.frame = CGRectMake(12, 72, width, 18);
    self.airStatus.frame = CGRectMake(12, 94, width, 17);
    self.airSource.frame = CGRectMake(12, 114, width, 16);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    if (w <= 0) return;
    if (self.current.hidden) {
        [self layoutAirCard:self.bounds];
        return;
    }
    [self layoutForecast:self.bounds.size apply:YES];
}

- (CGFloat)layoutForecast:(CGSize)size apply:(BOOL)apply {
    CGFloat w = size.width;
    BOOL paired = w >= 600 && size.height < 570;
    BOOL compact = paired || w <= 375;
    CGFloat margin = w < 355 ? 8 : 12, gap = compact ? 8 : 12;
    CGFloat inner = paired ? floor((w-2*margin-gap)/2) : w-2*margin;
    CGFloat half = floor((inner-gap)/2);
    CGFloat columnX = paired ? w-margin-inner : margin;
    CGFloat heroHeight = compact ? 180 : 190;
    CGFloat tipHeight = [self outingHeightForWidth:inner];
    CGFloat belowTip = heroHeight + tipHeight + gap;
    CGFloat hourlyY = paired ? 6 : belowTip;
    CGFloat hourlyHeight = compact ? 164 : 184;
    CGFloat y = hourlyY + hourlyHeight + gap;
    CGFloat panelHeight = compact ? 136 : 140;
    CGFloat lifeY = paired ? belowTip : y + panelHeight + gap;
    NSUInteger columns = self.largeText ? 2 : 4;
    CGFloat lifeHeight = self.largeText ? 228 : 118;
    CGFloat height = MAX(lifeY + lifeHeight, y + panelHeight) + gap;
    if (!apply) return height;

    self.current.frame = CGRectMake(paired ? margin : 0, 0, paired ? inner : w, heroHeight);
    self.outingButton.frame = CGRectMake(margin, heroHeight, inner, tipHeight);
    self.outingIcon.frame = CGRectMake(14, (tipHeight - 20) / 2, 20, 20);
    self.outingText.frame = CGRectMake(42, 0, inner - 64, tipHeight);
    self.outingDisclosure.frame = CGRectMake(inner - 21, (tipHeight - 14) / 2, 10, 14);
    self.hourly.frame = CGRectMake(columnX, hourlyY, inner, hourlyHeight);
    [self layoutAirCard:CGRectMake(columnX, y, half, panelHeight)];
    self.solarCard.frame = CGRectMake(w-margin-half, y, half, panelHeight);
    CGFloat width = half - 24;
    self.sunTitle.frame = CGRectMake(12, 9, width, 21);
    self.arc.frame = CGRectMake(15, 35, half-30, 43);
    self.rise.frame = CGRectMake(12, 79, width/2, 23);
    self.set.frame = CGRectMake(half/2, 79, width/2, 23);
    self.duration.frame = CGRectMake(10, 110, half-20, 20);
    self.lifeCard.frame = CGRectMake(margin, lifeY, inner, lifeHeight);
    self.lifeTitle.frame = CGRectMake(14, 9, inner/2, 20);
    self.lifeHint.frame = CGRectMake(inner/2, 9, inner/2-14, 20);
    CGFloat column = (inner - 8) / columns;
    CGFloat row = (lifeHeight - 38) / (self.buttons.count / columns);
    for (UIButton *button in self.buttons) {
        button.frame = CGRectMake(4 + column * (button.tag % columns), 31 + row * (button.tag / columns), column, row);
    }
    return height;
}
@end
