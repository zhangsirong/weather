//
//  ZSRWeatherCell.h
//  weather
//
//  Created by hp on 6/24/16.
//  Copyright © 2016 hp. All rights reserved.
//

#import <UIKit/UIKit.h>
@class ForecastPart;
@interface ZSRWeatherCell : UITableViewCell

+ (instancetype)weatherCellWithTableView:(UITableView *)tableview;
+ (CGFloat)rowHeightForWidth:(CGFloat)width traits:(UITraitCollection *)traits;
- (void)showDay:(ForecastPart *)day inForecast:(NSArray<ForecastPart *> *)forecast;

@end
