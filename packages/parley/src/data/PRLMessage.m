#import "PRLMessage.h"
#import "PRLCore.h"

@implementation PRLMessage

+ (PRLMessage *)messageWithDictionary:(NSDictionary *)dictionary {
    BOOL isAnswer = dictionary[@"responses"] != nil;
    return
        [[isAnswer ? [PRLAnswer class] : [PRLQuestion class] alloc] initWithDictionary:dictionary];
}

- (id)initWithDictionary:(NSDictionary *)dictionary {
    return [self init];
}

- (NSDictionary *)dictionary {
    return @{};
}

@end

@implementation PRLQuestion

- (id)initWithDictionary:(NSDictionary *)dictionary {
    if ((self = [super init])) {
        _text = PRLString(dictionary[@"text"]);
        _photos = PRLArray(dictionary[@"photos"]);
        _note = PRLString(dictionary[@"note"]);
    }
    return self;
}

- (NSDictionary *)dictionary {
    return @{@"text" : _text ?: @"", @"photos" : _photos ?: @[], @"note" : _note ?: @""};
}

@end

@implementation PRLStep
@end

// The app adds these keys to a block. They never go to the API.
static NSString *const SecondsKey = @"_seconds"; // how long Claude thought
static NSString *const StartKey = @"_start";
static NSString *const OpenKey = @"_open"; // the block is not complete yet
static NSString *const JSONKey = @"_json"; // the parts of the input of a tool

@implementation PRLAnswer {
    NSMutableArray *_responses;   // of arrays of mutable dictionaries
    NSDictionary *_responseUsage; // of the response that arrives now
}

- (id)init {
    if ((self = [super init])) {
        _responses = [NSMutableArray array];
    }
    return self;
}

- (id)initWithDictionary:(NSDictionary *)dictionary {
    if ((self = [self init])) {
        for (id response in PRLArray(dictionary[@"responses"])) {
            NSMutableArray *blocks = [NSMutableArray array];
            for (id block in PRLArray(response))
                [blocks addObject:[PRLDictionary(block) mutableCopy]];
            [_responses addObject:blocks];
        }
        _model = PRLString(dictionary[@"model"]);
        _cost = PRLNumber(dictionary[@"cost"]);
        _isRefused = PRLNumber(dictionary[@"refused"]) != 0;
        NSString *error = PRLString(dictionary[@"error"]);
        _errorText = error.length ? error : nil;
        _isFinished = YES;
    }
    return self;
}

- (NSDictionary *)dictionary {
    return @{
        @"responses" : _responses,
        @"model" : _model ?: @"",
        @"cost" : @(_cost),
        @"refused" : @(_isRefused),
        @"error" : _errorText ?: @"",
    };
}

// ---- while the answer arrives ----

- (void)beginResponse {
    [_responses addObject:[NSMutableArray array]];
    _responseUsage = nil;
    _stopReason = nil;
}

- (void)addEvent:(NSDictionary *)event {
    NSString *type = PRLString(event[@"type"]);
    if ([type isEqual:@"message_start"]) {
        NSDictionary *message = PRLDictionary(event[@"message"]);
        self.model = PRLString(message[@"model"]);
        [self useContainer:message[@"container"]];
        [self useUsage:message[@"usage"]];
    } else if ([type isEqual:@"content_block_start"]) {
        [self startBlock:PRLDictionary(event[@"content_block"])];
    } else if ([type isEqual:@"content_block_delta"]) {
        [self addDelta:PRLDictionary(event[@"delta"])];
    } else if ([type isEqual:@"content_block_stop"]) {
        [self stopBlock];
    } else if ([type isEqual:@"message_delta"]) {
        NSDictionary *delta = PRLDictionary(event[@"delta"]);
        NSString *reason = PRLString(delta[@"stop_reason"]);
        if (reason.length) self.stopReason = reason;
        [self useContainer:delta[@"container"]];
        [self useUsage:event[@"usage"]];
    }
}

- (void)useContainer:(id)container {
    NSString *identifier = PRLString(PRLDictionary(container)[@"id"]);
    if (identifier.length) self.containerID = identifier;
}

- (void)startBlock:(NSDictionary *)content {
    NSMutableDictionary *block = [content mutableCopy];
    block[OpenKey] = @YES;
    if ([block[@"type"] isEqual:@"thinking"]) block[StartKey] = @(CFAbsoluteTimeGetCurrent());
    // If a different model continues, this block says so.
    if ([block[@"type"] isEqual:@"fallback"]) {
        NSString *model = PRLString(PRLDictionary(block[@"to"])[@"model"]);
        if (model.length) self.model = model;
    }
    [_responses.lastObject addObject:block];
}

static void Append(NSMutableDictionary *block, NSString *key, id part) {
    block[key] = [PRLString(block[key]) stringByAppendingString:PRLString(part)];
}

- (void)addDelta:(NSDictionary *)delta {
    NSMutableDictionary *block = [_responses.lastObject lastObject];
    NSString *type = PRLString(delta[@"type"]);
    if ([type isEqual:@"text_delta"]) {
        Append(block, @"text", delta[@"text"]);
    } else if ([type isEqual:@"thinking_delta"]) {
        Append(block, @"thinking", delta[@"thinking"]);
    } else if ([type isEqual:@"signature_delta"]) {
        Append(block, @"signature", delta[@"signature"]);
    } else if ([type isEqual:@"input_json_delta"]) {
        Append(block, JSONKey, delta[@"partial_json"]);
    } else if ([type isEqual:@"citations_delta"] && delta[@"citation"]) {
        block[@"citations"] =
            [PRLArray(block[@"citations"]) arrayByAddingObject:delta[@"citation"]];
    }
}

- (void)stopBlock {
    NSMutableDictionary *block = [_responses.lastObject lastObject];
    [block removeObjectForKey:OpenKey];
    if (block[StartKey]) {
        block[SecondsKey] = @(CFAbsoluteTimeGetCurrent() - PRLNumber(block[StartKey]));
        [block removeObjectForKey:StartKey];
    }
    if (block[JSONKey]) {
        NSData *json = [block[JSONKey] dataUsingEncoding:NSUTF8StringEncoding];
        id input = PRLJSONObject(json);
        if (input) block[@"input"] = input;
        [block removeObjectForKey:JSONKey];
    }
}

// The numbers in one response grow with each event. So keep only the last ones.
- (void)useUsage:(id)usage {
    if (!PRLDictionary(usage).count) return;
    NSMutableDictionary *merged = [PRLDictionary(_responseUsage) mutableCopy];
    [merged addEntriesFromDictionary:usage];
    _responseUsage = merged;
}

- (NSDictionary *)usage {
    return PRLDictionary(_responseUsage);
}

// Claude's searches run on the server. Each call and its result have the same ID.
- (NSSet *)completeToolCalls {
    NSMutableSet *result = [NSMutableSet set];
    for (NSArray *response in _responses)
        for (NSDictionary *block in response)
            if (block[@"tool_use_id"]) [result addObject:block[@"tool_use_id"]];
    return result;
}

- (void)finish {
    NSSet *completeCalls = [self completeToolCalls];
    for (NSMutableArray *response in _responses) {
        NSUInteger handOver = NSNotFound; // where a different model continued
        for (NSUInteger i = 0; i < response.count; i++)
            if ([response[i][@"type"] isEqual:@"fallback"]) handOver = i;
        NSMutableIndexSet *useless = [NSMutableIndexSet indexSet];
        [response
            enumerateObjectsUsingBlock:^(NSMutableDictionary *block, NSUInteger i, BOOL *stop) {
                NSString *type = PRLString(block[@"type"]);
                BOOL isText = [type isEqual:@"text"], isThinking = [type hasSuffix:@"thinking"];
                BOOL isOpen = block[OpenKey] != nil;
                BOOL isEmptyText = isText && !PRLString(block[@"text"]).length;
                BOOL isLostCall = [type isEqual:@"server_tool_use"] &&
                                  ![completeCalls containsObject:block[@"id"]];
                BOOL isBeforeHandOver = isThinking && handOver != NSNotFound && i < handOver;
                if ((isOpen && !isText) || isEmptyText || isLostCall || isBeforeHandOver)
                    [useless addIndex:i];
                [block removeObjectsForKeys:@[ OpenKey, StartKey, JSONKey ]];
            }];
        [response removeObjectsAtIndexes:useless];
    }
    _isFinished = YES;
}

// ---- for the screen ----

- (NSArray *)allBlocks {
    NSMutableArray *result = [NSMutableArray array];
    for (NSArray *response in _responses)
        [result addObjectsFromArray:response];
    return result;
}

- (NSString *)text {
    NSMutableString *result = [NSMutableString string];
    NSArray *sources = self.sources;
    BOOL isAfterStep = NO;
    for (NSDictionary *block in self.allBlocks) {
        if (![block[@"type"] isEqual:@"text"]) {
            isAfterStep = YES;
            continue;
        }
        NSString *text = PRLString(block[@"text"]);
        if (isAfterStep && result.length && text.length) [result appendString:@"\n\n"];
        isAfterStep = NO;
        [result appendString:text];
        NSMutableIndexSet *numbers = [NSMutableIndexSet indexSet];
        for (id citation in PRLArray(block[@"citations"])) {
            NSString *url = PRLString(PRLDictionary(citation)[@"url"]);
            NSUInteger index = [[sources valueForKey:@"url"] indexOfObject:url];
            if (index != NSNotFound) [numbers addIndex:index + 1];
        }
        [numbers enumerateIndexesUsingBlock:^(NSUInteger number, BOOL *stop) {
            [result appendFormat:@"\uE000%u\uE001", (unsigned)number];
        }];
    }
    return result;
}

static NSDictionary *Page(NSDictionary *entry) {
    NSString *url = PRLString(entry[@"url"]), *title = PRLString(entry[@"title"]);
    return url.length ? @{@"url" : url, @"title" : title.length ? title : url} : nil;
}

- (NSArray *)sources {
    NSMutableArray *result = [NSMutableArray array];
    for (NSDictionary *block in self.allBlocks)
        for (id citation in PRLArray(block[@"citations"])) {
            NSDictionary *page = Page(PRLDictionary(citation));
            BOOL isNew = page && ![[result valueForKey:@"url"] containsObject:page[@"url"]];
            if (isNew) [result addObject:page];
        }
    return result;
}

- (NSArray *)steps {
    NSMutableArray *result = [NSMutableArray array];
    NSMutableDictionary *searches = [NSMutableDictionary dictionary]; // ID of the call -> step
    for (NSDictionary *block in self.allBlocks) {
        NSString *type = PRLString(block[@"type"]);
        PRLStep *step = [PRLStep new];
        step.isRunning = block[OpenKey] != nil;
        if ([type isEqual:@"thinking"]) {
            step.kind = PRLStepThinking;
            step.text = PRLTrimmed(PRLString(block[@"thinking"]));
            step.seconds = step.isRunning ? CFAbsoluteTimeGetCurrent() - PRLNumber(block[StartKey])
                                          : PRLNumber(block[SecondsKey]);
            [result addObject:step];
        } else if ([type isEqual:@"server_tool_use"] && [block[@"name"] isEqual:@"web_search"]) {
            step.kind = PRLStepSearch;
            step.text = PRLString(PRLDictionary(block[@"input"])[@"query"]);
            step.isRunning = YES; // until the result comes
            if (block[@"id"]) searches[block[@"id"]] = step;
            [result addObject:step];
        } else if ([type isEqual:@"web_search_tool_result"]) {
            PRLStep *search = searches[PRLString(block[@"tool_use_id"])];
            search.isRunning = NO;
            NSMutableArray *pages = [NSMutableArray array];
            for (id entry in PRLArray(block[@"content"])) {
                NSDictionary *page = Page(PRLDictionary(entry));
                if (page) [pages addObject:page];
            }
            search.pages = pages;
        }
    }
    if (_isFinished)
        for (PRLStep *step in result)
            step.isRunning = NO;
    return result;
}

// ---- for the API ----

- (NSArray *)responses {
    NSMutableArray *result = [NSMutableArray array];
    for (NSArray *response in _responses) {
        NSMutableArray *blocks = [NSMutableArray array];
        for (NSDictionary *block in response) {
            NSMutableDictionary *copy = [block mutableCopy];
            [copy removeObjectsForKeys:@[ SecondsKey, OpenKey, StartKey, JSONKey ]];
            [blocks addObject:copy];
        }
        if (blocks.count) [result addObject:blocks];
    }
    return result;
}

@end
