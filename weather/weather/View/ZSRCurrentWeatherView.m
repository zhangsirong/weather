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
        _cityLabel.accessibilityIdentifier = @"weatherCity";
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
    CGFloat group = MIN(w, 296);
    CGFloat y = (h - 180) / 2;
    self.cityLabel.frame = CGRectMake(16, y, w - 32, 37);
    self.updateLabel.frame = CGRectMake(16, y + 38, w - 32, 19);
    self.temperLabel.frame = CGRectMake((w - group)/2, y + 53, group * 0.57, 96);
    self.iconView.frame = CGRectMake(w/2 + group * 0.24 - 31, y + 59, 62, 62);
    self.conditionsLabel.frame = CGRectMake(w/2 + group * 0.24 - 60, y + 122, 120, 22);
    self.detailsLabel.frame = CGRectMake(8, y + 150, w - 16, 22);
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
