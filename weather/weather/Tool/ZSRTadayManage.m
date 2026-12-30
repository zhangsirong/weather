#import "ZSRTadayManage.h"
#import "ZSRTadayModel.h"
#import "WeatherData.h"
#import "MyData.h"

@implementation ZSRTadayManage
+ (id)tadayWeatherWithMyData:(MyData *)data {
    ZSRTadayModel *model = [ZSRTadayModel new];
    model.wendu = [data.wendu stringByAppendingString:@"°"];
    model.city = data.city;
    model.night = data.night;
    model.conditions = data.conditions;
    model.details = [NSString stringWithFormat:@"体感 %@°    湿度 %@%%    %@", data.feelsLike, data.humidity, data.wind];
    model.update = [NSString stringWithFormat:@"北京时间  %@", [WeatherData localTime:data.time format:@"M月d日 HH:mm"]];
    return model;
}
@end
