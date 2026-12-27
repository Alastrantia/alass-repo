// Safe access to the JSON that YouTube sends (see TAJSON.h).
#import "TAJSON.h"

id TAJSONValue(id json, NSString *path) {
    for (NSString *key in [path componentsSeparatedByString:@"."]) {
        if ([json isKindOfClass:[NSDictionary class]])
            json = json[key];
        else if ([json isKindOfClass:[NSArray class]]) {
            NSInteger index = key.integerValue;
            json = index < (NSInteger)[json count] ? json[index] : nil;
        } else
            return nil;
    }
    return json == [NSNull null] ? nil : json;
}

NSString *TAJSONString(id json, NSString *path) {
    id value = TAJSONValue(json, path);
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

NSArray *TAJSONList(id json, NSString *path) {
    id value = TAJSONValue(json, path);
    return [value isKindOfClass:[NSArray class]] ? value : @[];
}

static void Collect(id json, NSString *key, NSMutableArray *found) {
    if ([json isKindOfClass:[NSDictionary class]]) {
        for (NSString *name in json) {
            if ([name isEqualToString:key])
                [found addObject:json[name]];
            else
                Collect(json[name], key, found);
        }
    } else if ([json isKindOfClass:[NSArray class]])
        for (id item in json)
            Collect(item, key, found);
}
NSArray *TAJSONFindAll(id json, NSString *key) {
    NSMutableArray *found = [NSMutableArray array];
    Collect(json, key, found);
    return found;
}

id TAJSONFindFirst(id json, NSString *key) {
    if ([json isKindOfClass:[NSDictionary class]]) {
        id value = json[key];
        if (value) return value;
        for (NSString *name in json)
            if ((value = TAJSONFindFirst(json[name], key))) return value;
    } else if ([json isKindOfClass:[NSArray class]])
        for (id item in json) {
            id value = TAJSONFindFirst(item, key);
            if (value) return value;
        }
    return nil;
}

NSString *TAJSONText(id textObject) {
    NSMutableString *text = [NSMutableString string];
    for (id run in TAJSONList(textObject, @"runs"))
        [text appendString:TAJSONString(run, @"text") ?: @""];
    return text.length ? text : TAJSONString(textObject, @"simpleText");
}

NSString *TAJSONThumbnail(id json) {
    NSArray *thumbnails = TAJSONFindFirst(json, @"thumbnails");
    return [thumbnails isKindOfClass:[NSArray class]] && thumbnails.count
               ? TAJSONString(thumbnails.lastObject, @"url")
               : nil;
}
