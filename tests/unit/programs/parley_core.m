// Runs Parley on the Mac without a screen: Markdown, chats and the exchange with the API. Each line
// on the standard input is a JSON list: a command and its arguments. The answer is one line of
// JSON.
#import "PRLChat.h"
#import "PRLCore.h"
#import "PRLExchange.h"
#import "PRLMarkdown.h"
#import "PRLModel.h"
#import "PRLRequest.h"
#import "PRLSettings.h"
#import "dev/TestNetwork.h"

BOOL TestNetworkOffline;
int TestNetworkServer; // the port of tests/common/claude_server.py

static PRLChat *chat;

// ---- objects to JSON ----

static NSArray *DescribeBlocks(NSArray *blocks) {
    static NSString *const names[] = {@"text", @"heading", @"item", @"code", @"table", @"rule"};
    NSMutableArray *result = [NSMutableArray array];
    for (PRLBlock *block in blocks) {
        NSMutableDictionary *entry = [@{@"kind" : names[block.kind]} mutableCopy];
        if (block.text.length) entry[@"text"] = block.text;
        if (block.level) entry[@"level"] = @(block.level);
        if (block.marker) entry[@"marker"] = block.marker;
        if (block.language.length) entry[@"language"] = block.language;
        if (block.rows) entry[@"rows"] = block.rows;
        if (block.isQuote) entry[@"quote"] = @YES;
        [result addObject:entry];
    }
    return result;
}

static NSArray *DescribeRuns(NSArray *runs) {
    static NSString *const names[] = {@"bold", @"italic", @"code", @"strike", @"source"};
    NSMutableArray *result = [NSMutableArray array];
    for (PRLRun *run in runs) {
        NSMutableArray *entry = [NSMutableArray arrayWithObject:run.text];
        for (int i = 0; i < 5; i++)
            if (run.style & 1 << i) [entry addObject:names[i]];
        if (run.link) [entry addObject:run.link];
        [result addObject:entry];
    }
    return result;
}

static NSDictionary *DescribeAnswer(PRLAnswer *answer) {
    NSMutableArray *steps = [NSMutableArray array];
    for (PRLStep *step in answer.steps)
        [steps addObject:@{
            @"kind" : step.kind == PRLStepSearch ? @"search" : @"thinking",
            @"text" : step.text ?: @"",
            @"seconds" : @(step.seconds),
            @"pages" : @(step.pages.count),
            @"running" : @(step.isRunning),
        }];
    return @{
        @"text" : answer.text,
        @"steps" : steps,
        @"sources" : [answer.sources valueForKey:@"url"],
        @"error" : answer.errorText ?: @"",
        @"refused" : @(answer.isRefused),
        @"model" : answer.model ?: @"",
        @"cost" : @(answer.cost),
        @"finished" : @(answer.isFinished),
    };
}

// ---- the exchange ----

static void WaitFor(BOOL (^isDone)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:15];
    while (!isDone() && end.timeIntervalSinceNow > 0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
}

// Sends a question and waits for the answer. With `stopText`, it stops when this text arrives.
static NSDictionary *Ask(NSString *text, NSArray *photos, NSString *stopText) {
    if (!chat) chat = [[PRLStore shared] newChat];
    [chat addQuestion:text photos:photos];
    PRLExchange *exchange = [[PRLExchange alloc] initWithChat:chat];
    __block int changes = 0;
    __block BOOL isDone = NO;
    exchange.onChange = ^{ changes++; };
    exchange.onEnd = ^{ isDone = YES; };
    [exchange start];
    WaitFor(^BOOL {
        BOOL isTime =
            stopText && [exchange.answer.text rangeOfString:stopText].location != NSNotFound;
        if (isTime && !isDone) [exchange stop];
        return isDone;
    });
    NSMutableDictionary *result = [DescribeAnswer(exchange.answer) mutableCopy];
    result[@"changes"] = @(changes);
    result[@"done"] = @(isDone);
    return result;
}

static id CheckKey(NSString *key) {
    __block id result = nil;
    PRLCheckKey(key, ^(NSString *error) { result = error ?: @""; });
    WaitFor(^BOOL { return result != nil; });
    return result;
}

static NSString *MakeTitle(void) {
    PRLMakeTitle(chat);
    WaitFor(^BOOL { return chat.title.length > 0; });
    return chat.title;
}

// ---- commands ----

static id Run(NSArray *command) {
    NSString *name = command[0];
    id value = command.count > 1 ? command[1] : nil, second = command.count > 2 ? command[2] : nil;
    if ([name isEqual:@"blocks"]) return DescribeBlocks(PRLBlocksOfMarkdown(value, [second boolValue]));
    if ([name isEqual:@"runs"]) return DescribeRuns(PRLRunsOfText(value, [second boolValue]));
    if ([name isEqual:@"plain"]) return PRLPlainText(value);
    if ([name isEqual:@"key"]) {
        [PRLSettings setKey:value];
        return [PRLSettings key];
    }
    if ([name isEqual:@"check key"]) return CheckKey(value);
    if ([name isEqual:@"offline"]) {
        TestNetworkOffline = [value boolValue];
        return value;
    }
    if ([name isEqual:@"settings"]) {
        [PRLSettings setModel:value[@"model"] ?: [PRLSettings model]
                      effort:value[@"effort"] ?: @"medium"];
        [PRLSettings setUsesSearch:[value[@"search"] ?: @YES boolValue]];
        [PRLSettings setInstructions:value[@"instructions"] ?: @""];
        return @[ [PRLSettings model], [PRLSettings effort] ];
    }
    if ([name isEqual:@"new"]) {
        chat = [[PRLStore shared] newChat];
        return chat.identifier;
    }
    if ([name isEqual:@"open"]) { // as after a start of the app: read all from the files again
        PRLStore *store = [PRLStore new];
        for (PRLChat *candidate in store.chats)
            if ([candidate.identifier isEqual:value]) chat = candidate;
        return [chat.messages valueForKey:@"text"];
    }
    if ([name isEqual:@"change model"]) return chat.model = value;
    if ([name isEqual:@"ask"]) return Ask(value, nil, second);
    if ([name isEqual:@"photo"]) {
        NSString *photo = [chat addPhoto:[NSData dataWithContentsOfFile:value] small:nil];
        return Ask(second, @[ photo ], nil);
    }
    if ([name isEqual:@"cut"]) { // remove the last messages
        NSRange last = NSMakeRange(chat.messages.count - [value intValue], [value intValue]);
        [chat.messages removeObjectsInRange:last];
        return @(chat.messages.count);
    }
    if ([name isEqual:@"change first question"]) {
        [chat.messages[0] setText:value];
        return value;
    }
    if ([name isEqual:@"title"]) return MakeTitle();
    if ([name isEqual:@"chats"]) return [[PRLStore shared].chats valueForKey:@"summary"];
    if ([name isEqual:@"find"])
        return [[[PRLStore shared] chatsWithText:value] valueForKey:@"identifier"];
    if ([name isEqual:@"remove"]) {
        [[PRLStore shared] remove:chat];
        return @YES;
    }
    if ([name isEqual:@"cost"]) return @([PRLSettings costThisMonth]);
    if ([name isEqual:@"cost of"])
        return @([[PRLModel modelWithIdentifier:value] costOfUsage:second]);
    if ([name isEqual:@"models"]) return [[PRLModel all] valueForKey:@"name"];
    if ([name isEqual:@"name of"]) return [PRLModel modelWithIdentifier:value].name;
    return @"unknown command";
}

int main(void) {
    TestNetworkServer = atoi(getenv("ALASS_SERVER") ?: "0");
    size_t capacity = 0;
    char *line = NULL;
    while (getline(&line, &capacity, stdin) > 0) {
        @autoreleasepool {
            id command = PRLJSONObject([NSData dataWithBytes:line length:strlen(line)]);
            NSData *json = PRLJSONData(@[ Run(command) ?: [NSNull null] ]);
            printf("%.*s\n", (int)json.length, (const char *)json.bytes);
            fflush(stdout);
        }
    }
}
