#import "ZSRCurrentWeatherView.h"
#import "ZSRTadayModel.h"
#import "WeatherData.h"

@interface ZSRCurrentWeatherView ()
@property (nonatomic, strong) UILabel *cityLabel, *temperLabel, *conditionsLabel, *detailsLabel, *updateLabel;
@property (nonatomic, strong) UIImageView *iconView;
@end

@implementation ZSRCurrentWeatherView

- (UILabel *)label:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.67;
    [self addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _cityLabel = [self label:31 weight:UIFontWeightSemibold];
        _updateLabel = [self label:13 weight:UIFontWeightRegular];
        _updateLabel.alpha = 0.85;
        _temperLabel = [self label:76 weight:UIFontWeightLight];
        _temperLabel.accessibilityIdentifier = @"currentTemperature";
        _conditionsLabel = [self label:18 weight:UIFontWeightMedium];
        _detailsLabel = [self label:15 weight:UIFontWeightMedium];
        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.tintColor = UIColor.whiteColor;
        [self addSubview:_iconView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    BOOL tall = h >= 390;
    CGFloat y = MAX(0, floor((h - (tall ? 370 : 238)) / 2));
    self.cityLabel.frame = CGRectMake(16, y + 8, w - 32, 41);
    self.updateLabel.frame = CGRectMake(16, y + 52, w - 32, 20);
    if (tall) {
        self.iconView.frame = CGRectMake(w/2 - 51, y + 94, 102, 102);
        self.conditionsLabel.frame = CGRectMake(12, y + 200, w - 24, 25);
        self.temperLabel.frame = CGRectMake(12, y + 222, w - 24, 104);
    } else {
        CGFloat group = MIN(w, 310);
        self.temperLabel.frame = CGRectMake((w - group)/2, y + 78, group * 0.56, 104);
        self.iconView.frame = CGRectMake(w/2 + group * 0.22 - 38, y + 80, 76, 76);
        self.conditionsLabel.frame = CGRectMake(w/2 + group * 0.22 - 59, y + 158, 118, 25);
    }
    self.detailsLabel.frame = CGRectMake(8, y + (tall ? 335 : 197), w - 16, 25);
}

- (void)setModel:(ZSRTadayModel *)model {
    _model = model;
    self.cityLabel.text = model.city;
    self.temperLabel.text = model.wendu;
    self.conditionsLabel.text = model.conditions;
    self.updateLabel.text = model.update;
    self.detailsLabel.text = model.details;
    NSString *icon = [WeatherData iconForCondition:model.conditions];
    UIImage *image = icon ? [UIImage imageNamed:icon] : [UIImage systemImageNamed:@"questionmark.circle"];
    if (model.night && [model.conditions isEqual:@"晴"]) image = [UIImage systemImageNamed:@"moon.stars.fill"];
    if (model.night && ([@[@"少云", @"多云"] containsObject:model.conditions])) image = [UIImage systemImageNamed:@"cloud.moon.fill"];
    self.iconView.image = image;
}
@end
