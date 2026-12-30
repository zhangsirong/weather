#import "ZSRTadayViewCell.h"
#import "ZSRTadayModel.h"
#import "WeatherData.h"

@interface ZSRTadayViewCell ()
@property (nonatomic, strong) UILabel *cityLabel, *temperLabel, *conditionsLabel, *detailsLabel, *updateLabel;
@property (nonatomic, strong) UIImageView *iconView;
@end

@implementation ZSRTadayViewCell

+ (instancetype)tadayCellWithTableView:(UITableView *)tableview {
    return [tableview dequeueReusableCellWithIdentifier:@"today"] ?: [[self alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"today"];
}

- (UILabel *)label:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.67;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = UIColor.clearColor;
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
        [self.contentView addSubview:_iconView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    self.cityLabel.frame = CGRectMake(16, 8, w - 32, 41);
    self.updateLabel.frame = CGRectMake(16, 52, w - 32, 20);
    self.temperLabel.frame = CGRectMake(w/2 - 145, 78, 167, 104);
    self.iconView.frame = CGRectMake(w/2 + 31, 80, 76, 76);
    self.conditionsLabel.frame = CGRectMake(w/2 + 10, 158, 118, 25);
    self.detailsLabel.frame = CGRectMake(10, 197, w - 20, 25);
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
