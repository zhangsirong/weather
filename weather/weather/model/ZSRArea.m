//
//  area.m
//  weather
//
//  Created by hp on 6/24/16.
//  Copyright © 2016 hp. All rights reserved.
//

#import "ZSRArea.h"

@implementation ZSRArea
- (instancetype)initWithDict:(NSDictionary *)dict
{
    self = [super init];
    if (self) {
        [self setValuesForKeysWithDictionary:dict];
    }
    return self;
}

+ (instancetype)areaWithDict:(NSDictionary *)dict
{
    return [[self alloc] initWithDict:dict];
}

+ (NSArray<ZSRArea *> *)areaList {
    static NSArray *areas;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *bundle = NSBundle.mainBundle;
        NSArray *list = [NSArray arrayWithContentsOfURL:[bundle URLForResource:@"area" withExtension:@"plist"] error:nil];
        NSData *json = [NSData dataWithContentsOfURL:[bundle URLForResource:@"Coordinates" withExtension:@"json"]];
        NSDictionary *points = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:nil] : nil;
        NSMutableArray *result = [NSMutableArray array];
        for (NSDictionary *record in list) {
            ZSRArea *city = [self areaWithDict:record];
            NSArray *point = points[city.areaid];
            if (point.count != 2) continue;
            city.latitude = [point[0] doubleValue];
            city.longitude = [point[1] doubleValue];
            [result addObject:city];
        }
        areas = result.copy;
    });
    return areas;
}

+ (ZSRArea *)areaForID:(NSString *)areaID {
    for (ZSRArea *city in self.areaList) {
        if ([city.areaid isEqualToString:areaID]) return city;
    }
    return nil;
}

static NSString *normalizedName(NSString *text) {
    NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
    name = [name stringByReplacingOccurrencesOfString:@"'" withString:@""];
    return name;
}

+ (NSArray<ZSRArea *> *)search:(NSString *)text {
    NSString *term = normalizedName(text);
    if (!term.length) return @[];
    NSMutableArray *exact = [NSMutableArray array], *others = [NSMutableArray array];
    for (ZSRArea *area in self.areaList) {
        NSString *name = area.namecn;
        if ([name isEqual:term] || [area.nameen.lowercaseString isEqual:term] ||
            ([term hasPrefix:name] && term.length == name.length + 1 &&
             [@"市区县" containsString:[term substringFromIndex:name.length]])) {
            [exact addObject:area];
        } else if ([name containsString:term] || [area.nameen localizedCaseInsensitiveContainsString:term] ||
                   [[area.districtcn stringByAppendingString:name] containsString:term]) {
            [others addObject:area];
        }
    }
    [exact addObjectsFromArray:others];
    return exact;
}

+ (ZSRArea *)nearestToLatitude:(double)lat longitude:(double)lon {
    // Approximate local distance is sufficient for a suggestion, confirmed by the user.
    double scale = cos(lat * M_PI / 180.0);
    double distance = 100;
    ZSRArea *nearest = nil;
    for (ZSRArea *area in self.areaList) {
        double km = hypot(lat - area.latitude, (lon - area.longitude) * scale) * 111;
        if (km < distance) {
            nearest = area;
            distance = km;
        }
    }
    return nearest;
}

+ (NSArray<NSString *> *)legacyIDs:(NSDictionary *)cache {
    if (![cache isKindOfClass:NSDictionary.class]) return @[];
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    NSArray *keys = [cache.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a compare:b options:NSNumericSearch];
    }];
    for (NSString *key in keys) {
        NSDictionary *item = cache[key];
        if (![item isKindOfClass:NSDictionary.class] || ![item[@"data"] isKindOfClass:NSDictionary.class]) continue;
        NSString *old = item[@"data"][@"city"];
        if (![old isKindOfClass:NSString.class] || !old.length) continue;
        ZSRArea *match = nil;
        for (ZSRArea *area in self.areaList) {
            if (![old isEqual:area.namecn] && ![old isEqual:[area.namecn stringByAppendingString:@"市"]]) continue;
            if (match) { match = nil; break; }
            match = area;
        }
        if (match) [ids addObject:match.areaid];
    }
    return ids.array;
}

- (NSString *)description {
    if ([self.districtcn isEqual:self.provcn] || [self.namecn isEqual:self.districtcn]) return self.provcn;
    return [NSString stringWithFormat:@"%@ · %@",self.provcn,self.districtcn];
}

- (NSURL *)forecastURL {
    NSURLComponents *url = [NSURLComponents componentsWithString:@"https://api.open-meteo.com/v1/forecast"];
    url.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"latitude" value:[NSString stringWithFormat:@"%.3f", self.latitude]],
        [NSURLQueryItem queryItemWithName:@"longitude" value:[NSString stringWithFormat:@"%.3f", self.longitude]],
        [NSURLQueryItem queryItemWithName:@"current" value:@"temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,wind_direction_10m"],
        [NSURLQueryItem queryItemWithName:@"daily" value:@"weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,wind_direction_10m_dominant"],
        [NSURLQueryItem queryItemWithName:@"timezone" value:@"Asia/Shanghai"],
        [NSURLQueryItem queryItemWithName:@"timeformat" value:@"unixtime"],
        [NSURLQueryItem queryItemWithName:@"forecast_days" value:@"7"]
    ];
    return url.URL;
}
@end
