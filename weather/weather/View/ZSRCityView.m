#import "ZSRCityView.h"

@implementation ZSRCityView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        NSArray *cities = @[@"定位",@"北京",@"上海",@"广州",@"深圳",@"珠海",@"佛山",@"南京",@"苏州",
                            @"杭州",@"济南",@"青岛",@"郑州",@"石家庄",@"福州",@"厦门",@"武汉",@"长沙",
                            @"成都",@"重庆",@"太原",@"沈阳",@"南宁",@"西安"];
        for (NSString *name in cities) {
            UIButtonConfiguration *style = [UIButtonConfiguration tintedButtonConfiguration];
            style.title = name;
            style.cornerStyle = UIButtonConfigurationCornerStyleMedium;
            style.baseForegroundColor = UIColor.labelColor;
            style.baseBackgroundColor = UIColor.systemBlueColor;
            if ([name isEqual:@"定位"]) {
                style.image = [UIImage systemImageNamed:@"location.fill"];
                style.imagePadding = 5;
                style.baseForegroundColor = UIColor.systemBlueColor;
            }
            UIButton *button = [UIButton buttonWithConfiguration:style primaryAction:nil];
            [button addTarget:self action:@selector(btnClick:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:button];
        }
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = (self.bounds.size.width - 20) / 3;
    [self.subviews enumerateObjectsUsingBlock:^(UIView *button, NSUInteger index, BOOL *stop) {
        button.frame = CGRectMake((width + 10) * (index % 3), 54 * (index / 3), width, 44);
    }];
}

- (void)btnClick:(UIButton *)button {
    [self.delegate cityView:self didClickButton:button];
}
@end
