#import "ZSRWeatherCell.h"
#import "ForecastPart.h"
#import "WeatherData.h"

// Clip one week-wide gradient so a given temperature always has the same color.
@interface ZSRTemperatureRange : UIView
@property (nonatomic, strong) UILabel *low, *high;
@property (nonatomic, strong) UIView *track;
@property (nonatomic, strong) CAGradientLayer *gradient;
@property (nonatomic, strong) CAShapeLayer *interval;
@property (nonatomic) CGFloat start, end;
@end

@implementation ZSRTemperatureRange
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitStaticText;
        _low = [UILabel new];
        _high = [UILabel new];
        _low.textColor = [UIColor colorWithRed:0.77 green:0.90 blue:1 alpha:1];
        _high.textColor = UIColor.whiteColor;
        for (UILabel *label in @[_low, _high]) {
            label.textAlignment = NSTextAlignmentCenter;
            label.adjustsFontSizeToFitWidth = YES;
            [self addSubview:label];
        }
        _track = [UIView new];
        _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
        _track.layer.cornerRadius = 3;
        [self addSubview:_track];
        _gradient = [CAGradientLayer layer];
        _gradient.colors = @[(id)[UIColor colorWithRed:0.43 green:0.82 blue:1 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.53 green:0.91 blue:0.86 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:1 green:0.83 blue:0.43 alpha:1].CGColor];
        _gradient.startPoint = CGPointMake(0, 0.5);
        _gradient.endPoint = CGPointMake(1, 0.5);
        _interval = [CAShapeLayer layer];
        _gradient.mask = _interval;
        [_track.layer addSublayer:_gradient];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGFloat edge = MIN(floor(w * 0.30), ceil(self.low.font.pointSize * 2.65));
    self.low.frame = CGRectMake(0, 0, edge, h);
    self.high.frame = CGRectMake(w-edge, 0, edge, h);
    self.track.frame = CGRectMake(edge+2, floor(h/2)-3, MAX(6, w-2*edge-4), 6);
    CGFloat scale = self.track.bounds.size.width - 6;
    CGRect span = CGRectMake(self.start * scale, 0, (self.end-self.start)*scale+6, 6);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.gradient.frame = self.interval.frame = self.track.bounds;
    self.interval.path = [UIBezierPath bezierPathWithRoundedRect:span cornerRadius:3].CGPath;
    [CATransaction commit];
}
@end

@interface ZSRWeatherCell ()
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *timeLabel, *conditionsLabel, *windLabel;
@property (nonatomic, strong) ZSRTemperatureRange *range;
@end

@implementation ZSRWeatherCell
+ (instancetype)weatherCellWithTableView:(UITableView *)tableView {
    return [tableView dequeueReusableCellWithIdentifier:@"day"] ?: [[self alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"day"];
}

static CGFloat textSize(UITraitCollection *traits) {
    return MIN(26, [UIFontMetrics.defaultMetrics scaledValueForValue:15 compatibleWithTraitCollection:traits]);
}

static BOOL stacked(CGFloat width, CGFloat size) {
    return width < 370 || size > 16;
}

// A date, icon and the longer condition names cannot share a row at this size.
static BOOL needsOwnLine(CGFloat width, CGFloat size) {
    return width < 18 * size;
}

+ (CGFloat)rowHeightForWidth:(CGFloat)width traits:(UITraitCollection *)traits {
    CGFloat size = textSize(traits);
    if (needsOwnLine(width, size)) return ceil(size * 6.5) + 16;
    return stacked(width, size) ? MAX(84, ceil(size*4.5)+16) : 64;
}

- (UILabel *)newLabel {
    UILabel *label = [UILabel new];
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.12];
        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [self.contentView addSubview:_iconView];
        _timeLabel = [self newLabel];
        _conditionsLabel = [self newLabel];
        _windLabel = [self newLabel];
        _windLabel.alpha = 0.84;
        _range = [ZSRTemperatureRange new];
        [self.contentView addSubview:_range];
        self.isAccessibilityElement = NO;
        self.accessibilityElements = @[_timeLabel, _conditionsLabel, _range, _windLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    if (w < 100) return;
    CGFloat size = textSize(self.traitCollection);
    BOOL below = stacked(w, size);
    CGFloat pad = w < 375 ? 10 : 14;
    CGFloat rangeHeight = below ? ceil(size*1.6) : h;
    CGFloat mid = below ? (h - rangeHeight) / 2 : h / 2;
    CGFloat dateWidth = ceil(size * 4.6);
    CGFloat icon = ceil(size*1.85);
    self.timeLabel.font = [UIFont monospacedDigitSystemFontOfSize:size weight:UIFontWeightMedium];
    self.conditionsLabel.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    self.windLabel.font = [UIFont systemFontOfSize:size*0.86];
    self.range.low.font = self.range.high.font = [UIFont monospacedDigitSystemFontOfSize:size+1 weight:UIFontWeightSemibold];
    if (needsOwnLine(w, size)) {
        CGFloat lineY = 5 + 2 * size;
        self.timeLabel.frame = CGRectMake(pad, 5, dateWidth, size*2);
        self.iconView.frame = CGRectMake(pad+dateWidth+6, 5+size-icon/2, icon, icon);
        self.conditionsLabel.frame = CGRectMake(pad, lineY, w-2*pad, size*1.36);
        self.windLabel.frame = CGRectMake(pad, lineY+size*1.36, w-2*pad, size*1.26);
        self.range.frame = CGRectMake(pad, h-rangeHeight-4, w-pad*2, rangeHeight);
        return;
    }
    self.timeLabel.frame = CGRectMake(pad, mid-size, dateWidth, size*2);
    self.iconView.frame = CGRectMake(pad+dateWidth+2, mid-icon/2, icon, icon);
    CGFloat left = CGRectGetMaxX(self.iconView.frame) + 8;
    CGFloat right = below ? w-pad : MIN(w-pad-128, left+MAX(124, floor(w*0.31)));
    self.conditionsLabel.frame = CGRectMake(left, mid-size*1.36, MAX(0,right-left), size*1.36);
    self.windLabel.frame = CGRectMake(left, mid, MAX(0,right-left), size*1.26);
    self.range.frame = below ? CGRectMake(pad, h-rangeHeight-4, w-pad*2, rangeHeight) :
                               CGRectMake(right, 0, w-pad-right, h);
}

- (void)showDay:(ForecastPart *)day inForecast:(NSArray<ForecastPart *> *)forecast {
    self.timeLabel.text = [WeatherData forecastLabelForDate:day.day now:NSDate.date];
    self.conditionsLabel.text = day.rain ? [NSString stringWithFormat:@"%@ · 降水 %@", day.type, day.rain] : day.type;
    self.conditionsLabel.accessibilityLabel = day.rain ? [NSString stringWithFormat:@"%@，降水概率%@",day.type,day.rain] : day.type;
    self.windLabel.text = [NSString stringWithFormat:@"%@ %@ km/h", day.fengxiang, day.fengli];
    self.windLabel.accessibilityLabel = day.maxWind ? [NSString stringWithFormat:@"%@，昼夜预报中较高风速每小时%@公里",day.fengxiang,day.fengli] : @"暂无风速";
    NSString *icon = [WeatherData iconForCondition:day.type];
    self.iconView.image = icon ? [UIImage imageNamed:icon] : nil;

    CGFloat low = day.low.doubleValue, high = day.high.doubleValue;
    CGFloat minimum = low, maximum = high;
    for (ForecastPart *item in forecast) {
        minimum = MIN(minimum, item.low.doubleValue);
        maximum = MAX(maximum, item.high.doubleValue);
    }
    CGFloat extent = maximum - minimum;
    self.range.start = extent > 0 ? (low-minimum)/extent : 0.5;
    self.range.end = extent > 0 ? (high-minimum)/extent : 0.5;
    self.range.low.text = [day.low stringByAppendingString:@"°"];
    self.range.high.text = [day.high stringByAppendingString:@"°"];
    self.range.accessibilityIdentifier = [NSString stringWithFormat:@"dayRange.%lu", (unsigned long)[forecast indexOfObjectIdenticalTo:day]];
    self.range.accessibilityLabel = [NSString stringWithFormat:@"最低温%@度，最高温%@度", day.low, day.high];
    [self.range setNeedsLayout];
    [self setNeedsLayout];
}
@end
