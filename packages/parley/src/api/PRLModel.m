#import "PRLModel.h"
#import "PRLCore.h"

// US dollars for one million tokens. The prices of 27 December 2026, from platform.claude.com.
typedef struct {
    __unsafe_unretained NSString *family, *identifier, *name;
    double input, cacheRead, output;
    // Haiku costs more if the prompt has more than 100,000 tokens.
    double longInput, longCacheRead, longOutput;
} Price;

static const Price prices[] = {
    {@"opus", @"claude-opus-5-6", @"Opus 5.6", 4, .20, 20, 4, .20, 20},
    {@"fable", @"claude-fable-5-2", @"Fable 5.2", 8, .20, 40, 8, .20, 40},
    {@"sonnet", @"claude-sonnet-5-6", @"Sonnet 5.6", 2, .10, 10, 2, .10, 10},
    {@"haiku", @"claude-haiku-5-5", @"Haiku 5.5", .10, .01, .50, .50, .05, 2.50},
};
static const int familyCount = sizeof prices / sizeof *prices;
static const double LongPrompt = 100000;     // tokens
static const double CacheWriteFactor = 1.25; // of the input price
static const double SearchPrice = .01;       // for one web search

static NSString *const NewModelsKey = @"models"; // {family: {id, name}} from the API

@implementation PRLModel {
    const Price *_price;
}

- (id)initWithIdentifier:(NSString *)identifier name:(NSString *)name price:(const Price *)price {
    if ((self = [super init])) {
        _identifier = identifier;
        _name = name;
        _family = price->family;
        _price = price;
    }
    return self;
}

static const Price *PriceOfModel(NSString *identifier) {
    for (int i = 0; i < familyCount; i++) {
        if ([identifier rangeOfString:prices[i].family].location != NSNotFound) return &prices[i];
    }
    return NULL;
}

+ (NSArray *)all {
    NSDictionary *newModels = PRLDictionary(PRLSavedValue(NewModelsKey));
    NSMutableArray *result = [NSMutableArray array];
    for (int i = 0; i < familyCount; i++) {
        NSDictionary *newer = newModels[prices[i].family];
        [result addObject:[[self alloc] initWithIdentifier:newer[@"id"] ?: prices[i].identifier
                                                      name:newer[@"name"] ?: prices[i].name
                                                     price:&prices[i]]];
    }
    return result;
}

+ (PRLModel *)standard {
    return self.all[0];
}

+ (PRLModel *)quick {
    return self.all.lastObject;
}

+ (PRLModel *)modelWithIdentifier:(NSString *)identifier {
    for (PRLModel *model in self.all) {
        if ([model.identifier isEqual:identifier]) return model;
    }
    // An old chat can have a model that is not in the list anymore.
    const Price *price = PriceOfModel(identifier ?: @"");
    if (!price) return self.standard;
    return [[self alloc] initWithIdentifier:identifier
                                       name:[self nameOfModel:identifier]
                                      price:price];
}

// "claude-opus-5-5" -> "Opus 5.5"
+ (NSString *)nameOfModel:(NSString *)identifier {
    NSMutableArray *numbers = [NSMutableArray array];
    for (NSString *word in [identifier componentsSeparatedByString:@"-"]) {
        if (word.length < 3 && word.intValue) [numbers addObject:word];
    }
    NSString *version = [numbers componentsJoinedByString:@"."];
    return [NSString
        stringWithFormat:@"%@ %@", PriceOfModel(identifier)->family.capitalizedString, version];
}

+ (BOOL)learnFromList:(NSDictionary *)list {
    NSMutableDictionary *newest = [NSMutableDictionary dictionary]; // family -> entry of the API
    for (id item in PRLArray(list[@"data"])) {
        NSDictionary *entry = PRLDictionary(item);
        NSString *identifier = PRLString(entry[@"id"]), *date = PRLString(entry[@"created_at"]);
        const Price *price = PriceOfModel(identifier);
        if (!price) continue;
        // Dates such as "2026-12-01T00:00:00Z" have the same order as texts and as times.
        NSString *other = PRLString(newest[price->family][@"created_at"]);
        if ([date compare:other] == NSOrderedDescending) newest[price->family] = entry;
    }
    NSMutableDictionary *models = [NSMutableDictionary dictionary];
    for (NSString *family in newest) {
        NSString *name = PRLString(newest[family][@"display_name"]);
        name = [name stringByReplacingOccurrencesOfString:@"Claude " withString:@""];
        if (name.length) models[family] = @{@"id" : newest[family][@"id"], @"name" : name};
    }
    NSArray *before = [self.all valueForKey:@"identifier"];
    if (models.count) PRLSaveValue(NewModelsKey, models);
    return ![before isEqual:[self.all valueForKey:@"identifier"]];
}

- (BOOL)hasFallback {
    return ![_family isEqual:@"haiku"];
}

static NSString *Dollars(double amount) {
    BOOL isWhole = amount == (int)amount;
    return [NSString stringWithFormat:isWhole ? @"$%.0f" : @"$%.2f", amount];
}

- (NSString *)priceText {
    return [NSString stringWithFormat:Tr(@"%@ in, %@ out for one million tokens"),
                                      Dollars(_price->input), Dollars(_price->output)];
}

- (double)costOfUsage:(NSDictionary *)usage {
    double fresh = PRLNumber(usage[@"input_tokens"]);
    double written = PRLNumber(usage[@"cache_creation_input_tokens"]);
    double cached = PRLNumber(usage[@"cache_read_input_tokens"]);
    double output = PRLNumber(usage[@"output_tokens"]);
    double searches = PRLNumber(PRLDictionary(usage[@"server_tool_use"])[@"web_search_requests"]);
    BOOL isLong = fresh + written + cached > LongPrompt;
    double inputPrice = isLong ? _price->longInput : _price->input;
    double cachePrice = isLong ? _price->longCacheRead : _price->cacheRead;
    double outputPrice = isLong ? _price->longOutput : _price->output;
    double tokens = (fresh + written * CacheWriteFactor) * inputPrice + cached * cachePrice +
                    output * outputPrice;
    return tokens / 1e6 + searches * SearchPrice;
}

@end
