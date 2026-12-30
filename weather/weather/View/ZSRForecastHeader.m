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
        [self addSubview:_hourly];
        style(_hourly);
        [self setupAir];
        [self setupSolar];
        [self setupLife];
        // The air service may be the only one available on first launch.
        _current.hidden = _hourly.hidden = _solarCard.hidden = _lifeCard.hidden = YES;
    }
    return self;
}

- (void)setupAir {
    _airCard = [UIControl new];
    style(_airCard);
    [self addSubview:_airCard];
    _airCard.isAccessibilityElement = YES;
    _airCard.accessibilityTraits = UIAccessibilityTraitButton;
    _airCard.accessibilityIdentifier = @"airQuality";
    [_airCard addTarget:self action:@selector(openAir) forControlEvents:UIControlEventTouchUpInside];
    _airTitle = label(_airCard, @"空气质量 · 美标 AQI", 15, UIFontWeightSemibold);
    _airValue = label(_airCard, nil, 30, UIFontWeightSemibold);
    _airCategory = label(_airCard, nil, 14, UIFontWeightMedium);
    _airCategory.numberOfLines = 2;
    _airPM = label(_airCard, nil, 13, UIFontWeightMedium);
    _airStatus = label(_airCard, nil, 12, UIFontWeightMedium);
    _airSource = label(_airCard, @"CAMS · Open-Meteo", 11, UIFontWeightRegular);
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
    self.current.hidden = self.hourly.hidden = self.solarCard.hidden = self.lifeCard.hidden = NO;
    self.current.model = [ZSRTadayManage tadayWeatherWithMyData:data];
    self.hourly.onDetail = self.onDetail;
    [self.hourly showHours:[WeatherData hoursForData:data now:now] now:now];
    ForecastPart *day = [WeatherData dayForData:data now:now];
    [self showDay:day now:now];
    self.indices = [ZSRLifeIndex indicesForData:data now:now];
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
            NSFontAttributeName:[UIFont systemFontOfSize:12], NSForegroundColorAttributeName:[UIColor colorWithWhite:1 alpha:0.8]}];
        config.attributedSubtitle = [[NSAttributedString alloc] initWithString:index.value attributes:@{
            NSFontAttributeName:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold], NSForegroundColorAttributeName:UIColor.whiteColor}];
        button.configuration = config;
        button.subtitleLabel.numberOfLines = 1;
        button.subtitleLabel.adjustsFontSizeToFitWidth = YES;
        button.accessibilityIdentifier = [@"life." stringByAppendingString:index.title];
        button.accessibilityLabel = [NSString stringWithFormat:@"%@，%@",index.title,index.value];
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
    self.airTitle.text = self.canRetryAir || loading ? @"空气质量 · 美标 AQI" : @"空气质量 · 美标 AQI  ›";
    self.airValue.text = air ? @(air.index).stringValue : @"—";
    UIColor *color = [UIColor colorWithRed:0.50 green:0.96 blue:0.77 alpha:1];
    if (air.index > 50) color = [UIColor colorWithRed:1 green:0.86 blue:0.49 alpha:1];
    if (air.index > 100) color = [UIColor colorWithRed:1 green:0.70 blue:0.49 alpha:1];
    if (air.index > 150) color = [UIColor colorWithRed:1 green:0.61 blue:0.66 alpha:1];
    self.airValue.textColor = air && !expired ? color : UIColor.whiteColor;
    self.airCategory.text = air ? air.category : (loading ? @"正在更新" : @"暂无");
    self.airPM.text = air ? [NSString stringWithFormat:@"PM2.5  %@ μg/m³",particle(air.pm25)] : message;
    NSString *stamp = air ? [WeatherData localTime:air.time format:expired ? @"M/d HH:mm" : @"HH:mm"] : @"";
    NSString *state = expired ? @"过期" : (cached ? @"缓存" : @"模型估算");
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
        NSString *info = [NSString stringWithFormat:@"PM2.5  %@ μg/m³\nPM10  %@ μg/m³\n%@\n\nOpen-Meteo 提供 CAMS 模型估算，美标 AQI 与国内监测站公布的指数口径不同。",
                          particle(self.air.pm25),particle(self.air.pm10),self.airStatus.text];
        self.onDetail([NSString stringWithFormat:@"美标 AQI %ld · %@",(long)self.air.index,self.air.category], info);
    }
}

- (void)openIndex:(UIButton *)button {
    ZSRLifeIndex *index = self.indices[button.tag];
    if (self.onDetail) self.onDetail([NSString stringWithFormat:@"%@ · %@",index.title,index.value],
                                     [index.detail stringByAppendingString:@"\n\n根据天气数据在本机估算，仅供参考。"]);
}

- (CGSize)sizeThatFits:(CGSize)size {
    if (self.current.hidden) return CGSizeMake(MIN(size.width, 340), 140);
    // The upper half of a sideways Duo is wide but short. Fit both columns
    // above the hinge. The cover uses tighter spacing without reducing text.
    if (size.width >= 600 && size.height < 490) return CGSizeMake(size.width, 312);
    return CGSizeMake(size.width, size.height < 634 ? 588 : 634);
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
    BOOL paired = w >= 600 && self.bounds.size.height < 490;
    BOOL compact = self.bounds.size.height < 634;
    CGFloat margin = w < 355 ? 8 : 12, gap = 10;
    CGFloat inner = paired ? floor((w-2*margin-gap)/2) : w-2*margin;
    CGFloat half = floor((inner-gap)/2);
    CGFloat columnX = paired ? w-margin-inner : margin;
    CGFloat heroHeight = compact ? 180 : 200;
    self.current.frame = CGRectMake(paired ? margin : 0, 0, paired ? inner : w, heroHeight);
    self.hourly.frame = CGRectMake(columnX, paired ? 6 : heroHeight, inner, 144);
    CGFloat y = CGRectGetMaxY(self.hourly.frame) + (compact ? 8 : 12);
    CGFloat panelHeight = compact ? 136 : 140;
    [self layoutAirCard:CGRectMake(columnX, y, half, panelHeight)];
    self.solarCard.frame = CGRectMake(w-margin-half, y, half, panelHeight);
    CGFloat width = half - 24;
    self.sunTitle.frame = CGRectMake(12, 9, width, 21);
    self.arc.frame = CGRectMake(15, 35, half-30, 43);
    self.rise.frame = CGRectMake(12, 79, width/2, 23);
    self.set.frame = CGRectMake(half/2, 79, width/2, 23);
    self.duration.frame = CGRectMake(10, 110, half-20, 20);
    CGFloat lifeY = paired ? heroHeight : CGRectGetMaxY(self.airCard.frame) + (compact ? 8 : 12);
    self.lifeCard.frame = CGRectMake(margin, lifeY, inner, compact && !paired ? 106 : 116);
    self.lifeTitle.frame = CGRectMake(14, 9, inner/2, 20);
    self.lifeHint.frame = CGRectMake(inner/2, 9, inner/2-14, 20);
    CGFloat column = (inner - 8)/4;
    for (UIButton *button in self.buttons) button.frame = CGRectMake(4 + column * button.tag, 31, column, self.lifeCard.bounds.size.height-38);
}
@end
