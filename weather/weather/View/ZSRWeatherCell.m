#import "ZSRWeatherCell.h"
#import "ForecastPart.h"
#import "WeatherData.h"

@interface ZSRWeatherCell ()
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *timeLabel, *conditionsLabel, *windLabel, *rangeLabel;
@end

@implementation ZSRWeatherCell
+ (instancetype)weatherCellWithTableView:(UITableView *)tableView {
    return [tableView dequeueReusableCellWithIdentifier:@"day"] ?: [[self alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"day"];
}

- (UILabel *)labelWithSize:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.font = [UIFont monospacedDigitSystemFontOfSize:size weight:UIFontWeightMedium];
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.65;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.12];
        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_iconView];
        _timeLabel = [self labelWithSize:15];
        _conditionsLabel = [self labelWithSize:15];
        _windLabel = [self labelWithSize:12];
        _windLabel.alpha = 0.85;
        _rangeLabel = [self labelWithSize:17];
        _rangeLabel.textAlignment = NSTextAlignmentRight;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat mid = self.contentView.bounds.size.height / 2;
    self.timeLabel.frame = CGRectMake(16, mid - 12, 56, 24);
    self.iconView.frame = CGRectMake(75, mid - 15, 30, 30);
    self.conditionsLabel.frame = CGRectMake(116, mid - 21, w - 236, 22);
    self.windLabel.frame = CGRectMake(116, mid + 1, w - 236, 19);
    self.rangeLabel.frame = CGRectMake(w - 117, mid - 13, 101, 26);
}

- (void)setForecastPartModel:(ForecastPart *)day {
    _forecastPartModel = day;
    NSString *today = [WeatherData localTime:NSDate.date format:@"yyyyMMdd"];
    self.timeLabel.text = [[WeatherData localTime:day.day format:@"yyyyMMdd"] isEqual:today] ? @"今天" : [WeatherData localTime:day.day format:@"M/d E"];
    self.conditionsLabel.text = day.rain ? [NSString stringWithFormat:@"%@  ·  降水 %@", day.type, day.rain] : day.type;
    self.windLabel.text = [NSString stringWithFormat:@"%@ %@ km/h", day.fengxiang, day.fengli];
    self.rangeLabel.text = [NSString stringWithFormat:@"%@°  /  %@°", day.low, day.high];
    NSString *icon = [WeatherData iconForCondition:day.type];
    self.iconView.image = icon ? [UIImage imageNamed:icon] : nil;
}
@end
