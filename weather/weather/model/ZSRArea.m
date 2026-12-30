//
//  area.m
//  weather
//
//  Created by hp on 6/24/16.
//  Copyright © 2016 hp. All rights reserved.
//

#import "ZSRArea.h"

@interface ZSRArea ()
@property (nonatomic, copy) NSString *disambiguation;
@end

@implementation ZSRArea
- (NSString *)displayName {
    if (!self.disambiguation) return self.namecn;
    return [NSString stringWithFormat:@"%@ · %@", self.namecn, self.disambiguation];
}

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
        NSCountedSet *names = [[NSCountedSet alloc] initWithArray:[result valueForKey:@"namecn"]];
        for (ZSRArea *city in result) {
            if ([names countForObject:city.namecn] > 1) city.disambiguation = city.provcn;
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
    NSMutableCharacterSet *separators = NSCharacterSet.whitespaceAndNewlineCharacterSet.mutableCopy;
    [separators addCharactersInString:@"'’·"];
    return [[text.lowercaseString componentsSeparatedByCharactersInSet:separators] componentsJoinedByString:@""];
}

static BOOL matchesName(NSString *term, NSString *name, NSArray<NSString *> *suffixes) {
    if (![term hasPrefix:name]) return NO;
    return term.length == name.length || [suffixes containsObject:[term substringFromIndex:name.length]];
}

// Only advance across an administrative boundary after matching the entire parent.
// Searching 南山 must never match the middle of 山南 + 山南.
static NSString *afterParent(NSString *term, NSString *parent, NSString *suffix, NSString *child) {
    if (!parent.length || ![term hasPrefix:parent] || term.length == parent.length) return term;
    NSString *rest = [term substringFromIndex:parent.length];
    // The apparent suffix may itself begin the district, e.g. 青岛市南 or Beijing Shijingshan.
    if ([rest hasPrefix:child] || [child hasPrefix:rest]) return rest;
    if ([rest isEqual:suffix]) return term;
    if ([rest hasPrefix:suffix]) return [rest substringFromIndex:suffix.length];
    return rest;
}

+ (NSArray<ZSRArea *> *)search:(NSString *)text {
    NSString *term = normalizedName(text);
    if (!term.length) return @[];
    BOOL pinyin = [term rangeOfCharacterFromSet:NSCharacterSet.lowercaseLetterCharacterSet].location != NSNotFound;
    NSArray *suffixes = pinyin ? @[@"shi", @"qu", @"xian"] : @[@"市", @"区", @"县"];
    NSString *citySuffix = pinyin ? @"shi" : @"市";
    NSMutableArray *exact = [NSMutableArray array], *qualified = [NSMutableArray array];
    NSMutableArray *partial = [NSMutableArray array], *children = [NSMutableArray array];
    for (ZSRArea *area in self.areaList) {
        NSString *name = pinyin ? area.nameen : area.namecn;
        NSString *district = pinyin ? area.districten : area.districtcn;
        NSString *province = pinyin ? area.proven : area.provcn;
        if ([term isEqual:name]) {
            [exact addObject:area];
            continue;
        }
        NSString *query = [province isEqual:district] ? term :
            afterParent(term, province, pinyin ? @"sheng" : @"省", district);
        // A city cannot be its own parent (e.g. nansha + n must not match nanshan).
        if (![district isEqual:name] && !matchesName(query, name, suffixes)) {
            query = afterParent(query, district, citySuffix, name);
        }
        if (matchesName(query, name, suffixes)) {
            [qualified addObject:area];
        } else if ([name containsString:term] || (query.length < term.length && [name hasPrefix:query])) {
            [partial addObject:area];
        } else if ([district isEqual:term] || ([term hasPrefix:district] && [[term substringFromIndex:district.length] isEqual:citySuffix])) {
            [children addObject:area];
        }
    }
    [exact addObjectsFromArray:qualified];
    [exact addObjectsFromArray:partial];
    [exact addObjectsFromArray:children];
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
            // Old installs could only select entries in the original city table.
            if ([area.areaid hasPrefix:@"cn-"]) continue;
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
        [NSURLQueryItem queryItemWithName:@"hourly" value:@"temperature_2m,weather_code,is_day,precipitation_probability,precipitation,wind_speed_10m,apparent_temperature,uv_index"],
        [NSURLQueryItem queryItemWithName:@"daily" value:@"weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,wind_direction_10m_dominant,sunrise,sunset,uv_index_max"],
        [NSURLQueryItem queryItemWithName:@"timezone" value:@"Asia/Shanghai"],
        [NSURLQueryItem queryItemWithName:@"timeformat" value:@"unixtime"],
        [NSURLQueryItem queryItemWithName:@"forecast_days" value:@"7"],
        // Keep a second day in the cache so the 24-hour window can advance offline.
        [NSURLQueryItem queryItemWithName:@"forecast_hours" value:@"48"]
    ];
    return url.URL;
}
@end
