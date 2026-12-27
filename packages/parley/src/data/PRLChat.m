#import "PRLChat.h"
#import "PRLCore.h"
#import "PRLRequest.h"
#import "PRLSettings.h"

NSString *const PRLChatsDidChange = @"PRLChatsDidChange";

static const NSUInteger PreviewLength = 90;

@interface PRLStore ()
- (void)chatDidSave:(PRLChat *)chat;
@end

@implementation PRLChat {
    NSMutableArray *_messages; // nil until somebody asks for them
    NSString *_lastDay;        // Claude knows this date
}

// ---- files ----

- (NSString *)pathOfFile:(NSString *)name {
    return PRLDataPath([NSString stringWithFormat:@"chats/%@/%@", _identifier, name]);
}

// The list shows these values. They are in one file for all chats, so that the app starts quickly.
- (id)initWithSummary:(NSDictionary *)summary {
    if ((self = [super init])) {
        _identifier = PRLString(summary[@"id"]);
        _title = PRLString(summary[@"title"]);
        _preview = PRLString(summary[@"preview"]);
        _changeTime = PRLNumber(summary[@"time"]);
    }
    return self;
}

- (NSDictionary *)summary {
    return @{
        @"id" : _identifier,
        @"title" : _title ?: @"",
        @"preview" : _preview ?: @"",
        @"time" : @(_changeTime)
    };
}

- (id)initAsNew {
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    NSString *identifier = CFBridgingRelease(CFUUIDCreateString(NULL, uuid));
    CFRelease(uuid);
    if ((self = [self initWithSummary:@{@"id" : identifier}])) {
        _messages = [NSMutableArray array];
        _model = [PRLSettings model];
        _effort = [PRLSettings effort];
        _usesSearch = [PRLSettings usesSearch];
        _lastDay = PRLToday();
        _instructions = PRLInstructions([PRLSettings instructions], _lastDay);
    }
    return self;
}

- (NSMutableArray *)messages {
    if (_messages) return _messages;
    _messages = [NSMutableArray array];
    NSData *data = [NSData dataWithContentsOfFile:[self pathOfFile:@"chat.json"]];
    NSDictionary *content = PRLDictionary(PRLJSONObject(data));
    for (id message in PRLArray(content[@"messages"]))
        [_messages addObject:[PRLMessage messageWithDictionary:PRLDictionary(message)]];
    _model = PRLString(content[@"model"]);
    _effort = PRLString(content[@"effort"]);
    _instructions = PRLString(content[@"instructions"]);
    _usesSearch = PRLNumber(content[@"search"]) != 0;
    _dropsOldThoughts = PRLNumber(content[@"dropsOldThoughts"]) != 0;
    _draft = PRLString(content[@"draft"]);
    _cost = PRLNumber(content[@"cost"]);
    _lastDay = PRLString(content[@"day"]);
    return _messages;
}

- (void)save {
    NSDictionary *content = @{
        @"messages" : [self.messages valueForKey:@"dictionary"],
        @"model" : _model ?: @"",
        @"effort" : _effort ?: @"",
        @"instructions" : _instructions ?: @"",
        @"search" : @(_usesSearch),
        @"dropsOldThoughts" : @(_dropsOldThoughts),
        @"draft" : _draft ?: @"",
        @"cost" : @(_cost),
        @"day" : _lastDay ?: @"",
    };
    [PRLJSONData(content) writeToFile:[self pathOfFile:@"chat.json"] atomically:YES];
    [[PRLStore shared] chatDidSave:self];
}

- (NSString *)pathOfPhoto:(NSString *)name {
    return [self pathOfFile:name];
}

- (NSString *)pathOfSmallPhoto:(NSString *)name {
    return [self pathOfFile:[@"small-" stringByAppendingString:name]];
}

- (NSString *)addPhoto:(NSData *)jpeg small:(NSData *)small {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *name = nil;
    for (int number = 1; !name || [files fileExistsAtPath:[self pathOfFile:name]]; number++)
        name = [NSString stringWithFormat:@"photo-%d.jpg", number];
    [jpeg writeToFile:[self pathOfFile:name] atomically:YES];
    [small writeToFile:[self pathOfSmallPhoto:name] atomically:YES];
    return name;
}

// ---- messages ----

- (void)showPreview:(NSString *)text {
    self.preview =
        PRLStart([text stringByReplacingOccurrencesOfString:@"\n" withString:@" "], PreviewLength);
    _changeTime = [NSDate date].timeIntervalSince1970;
}

- (PRLQuestion *)addQuestion:(NSString *)text photos:(NSArray *)photos {
    PRLQuestion *question = [PRLQuestion new];
    question.text = text;
    question.photos = photos;
    [self.messages addObject:question]; // loads the other values too
    // The date in the instructions cannot change. If the day is a new one, this message tells it.
    NSString *today = PRLToday();
    if (![_lastDay isEqual:today]) {
        question.note = [NSString stringWithFormat:@"It is now %@.", today];
        _lastDay = today;
    }
    [self showPreview:text.length ? text : Tr(@"Photo")];
    return question;
}

- (PRLAnswer *)addAnswer {
    PRLAnswer *answer = [PRLAnswer new];
    answer.model = _model;
    [self.messages addObject:answer];
    return answer;
}

@end

@implementation PRLStore {
    NSMutableArray *_chats;
}

+ (PRLStore *)shared {
    static PRLStore *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (id)init {
    if ((self = [super init])) {
        _chats = [NSMutableArray array];
        NSData *data = [NSData dataWithContentsOfFile:PRLDataPath(@"chats.json")];
        for (id summary in PRLArray(PRLJSONObject(data)))
            [_chats addObject:[[PRLChat alloc] initWithSummary:PRLDictionary(summary)]];
    }
    return self;
}

- (NSArray *)chats {
    return [_chats copy];
}

- (PRLChat *)newChat {
    return [[PRLChat alloc] initAsNew];
}

- (void)saveList {
    NSSortDescriptor *newestFirst = [NSSortDescriptor sortDescriptorWithKey:@"changeTime"
                                                                  ascending:NO];
    [_chats sortUsingDescriptors:@[ newestFirst ]];
    [PRLJSONData([_chats valueForKey:@"summary"]) writeToFile:PRLDataPath(@"chats.json")
                                                   atomically:YES];
    [[NSNotificationCenter defaultCenter] postNotificationName:PRLChatsDidChange object:nil];
}

- (void)chatDidSave:(PRLChat *)chat {
    if (!chat.changeTime) return; // a new chat with only a draft
    if (![_chats containsObject:chat]) [_chats addObject:chat];
    [self saveList];
}

- (void)remove:(PRLChat *)chat {
    [_chats removeObject:chat];
    NSString *folder = [chat pathOfPhoto:@""];
    [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
    [self saveList];
}

- (NSArray *)chatsWithText:(NSString *)text {
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    BOOL (^contains)(NSString *) = ^BOOL(NSString *place) {
        return [place rangeOfString:text options:options].location != NSNotFound;
    };
    NSMutableArray *result = [NSMutableArray array];
    for (PRLChat *chat in self.chats) {
        @autoreleasepool {
            // Read the file, because the chat object belongs to the main thread.
            NSData *data = [NSData dataWithContentsOfFile:[chat pathOfPhoto:@"chat.json"]];
            BOOL isMatch = contains(chat.title);
            for (id item in PRLArray(PRLDictionary(PRLJSONObject(data))[@"messages"])) {
                if (isMatch) break;
                id message = [PRLMessage messageWithDictionary:PRLDictionary(item)];
                isMatch = contains([message text]);
            }
            if (isMatch) [result addObject:chat];
        }
    }
    return result;
}

@end
