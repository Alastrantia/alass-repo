// The Claude models: their names and prices.
#import <Foundation/Foundation.h>

@interface PRLModel : NSObject

@property (nonatomic, readonly) NSString *identifier; // for the API: "claude-opus-5-6"
@property (nonatomic, readonly) NSString *name;       // for the user: "Opus 5.6"
@property (nonatomic, readonly) NSString *family;     // "opus"

// The newest model of each family. The app knows some models and learns about new ones from the
// API.
+ (NSArray *)all;
+ (PRLModel *)standard;
+ (PRLModel *)quick; // the cheapest one, for small tasks such as titles
+ (PRLModel *)modelWithIdentifier:(NSString *)identifier;

// Use the answer of GET /v1/models. YES if there is a new model.
+ (BOOL)learnFromList:(NSDictionary *)list;

// If a model declines a request, the API can let a different model answer.
- (BOOL)hasFallback;
- (NSString *)priceText;                     // "$4 in, $20 out for one million tokens"
- (double)costOfUsage:(NSDictionary *)usage; // in US dollars; `usage` is from the API

@end
