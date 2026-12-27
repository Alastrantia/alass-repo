// Safe access to the JSON that YouTube sends. Its structure is deep and can change, so none of
// these functions throws on an unexpected shape.
#import <Foundation/Foundation.h>

// The value at a path such as "a.b.0.c", or nil.
id TAJSONValue(id json, NSString *path);
// The same, but only if the value has this type. A list that is not there is an empty list.
NSString *TAJSONString(id json, NSString *path);
NSArray *TAJSONList(id json, NSString *path);
// Each value of `key`, at any depth.
NSArray *TAJSONFindAll(id json, NSString *key);
// The first value of `key`, depth first.
id TAJSONFindFirst(id json, NSString *key);
// The text of a YouTube text object ("runs" or "simpleText"), or nil.
NSString *TAJSONText(id textObject);
// The URL of the last (largest) thumbnail below `json`, or nil.
NSString *TAJSONThumbnail(id json);
