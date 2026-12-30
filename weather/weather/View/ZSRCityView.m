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
            style.contentInsets = NSDirectionalEdgeInsetsMake(4, 4, 4, 4);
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

- (NSUInteger)columnsForWidth:(CGFloat)width {
    return width >= 720 ? 6 : (width >= 520 ? 4 : 3);
}

- (CGSize)sizeThatFits:(CGSize)size {
    NSUInteger columns = [self columnsForWidth:size.width];
    NSUInteger rows = (self.subviews.count + columns - 1) / columns;
    return CGSizeMake(size.width, 54 * rows - 10);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    NSUInteger columns = [self columnsForWidth:self.bounds.size.width];
    CGFloat gap = columns > 3 ? 20 : 10;
    CGFloat width = MAX(0, (self.bounds.size.width + gap) / columns - gap);
    [self.subviews enumerateObjectsUsingBlock:^(UIView *button, NSUInteger index, BOOL *stop) {
        button.frame = CGRectMake((width + gap) * (index % columns), 54 * (index / columns), width, 44);
    }];
}

- (void)btnClick:(UIButton *)button {
    [self.delegate cityView:self didClickButton:button];
}
@end
