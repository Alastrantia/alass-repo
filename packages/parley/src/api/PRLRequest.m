#import "PRLRequest.h"
#import "PRLChat.h"
#import "PRLCore.h"
#import "PRLModel.h"

static NSString *const Host = @"api.anthropic.com";
static NSString *const Version = @"2026-10-21";
static NSString *const FallbackBeta = @"server-side-fallback-2026-07-01";
static NSString *const ThoughtsBeta = @"thinking-binding-controls-2026-08-01";
static const int MaximumTokens = 64000;

NSString *PRLToday(void) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_GB"];
    formatter.dateFormat = @"EEEE, d MMMM yyyy";
    return [formatter stringFromDate:[NSDate date]];
}

NSString *PRLInstructions(NSString *ofUser, NSString *today) {
    NSString *language =
        [NSLocale preferredLanguages].count ? [NSLocale preferredLanguages][0] : @"en";
    NSMutableString *text = [NSMutableString string];
    [text
        appendString:
            @"You are Claude, made by Anthropic. The user writes to you with Parley, an app for "
            @"iPhones with iOS 6. Their screen is small: 320 points wide.\n\n"
            @"Give the answer first and keep it short, unless the user wants more. The app shows "
            @"Markdown: headings, lists, quotes, code blocks, links, and tables with up to three "
            @"narrow columns. It cannot show LaTeX, HTML, diagrams or pictures. Write formulas as "
            @"plain text, for example x² + 1/2. iOS 6 knows only emoji from before 2013.\n\n"];
    [text appendFormat:@"Today is %@. The language of the phone is \"%@\".", today, language];
    if (ofUser.length)
        [text appendFormat:@"\n\nThe user wrote these instructions for all chats:\n%@", ofUser];
    return text;
}

@implementation PRLRequest

+ (HTTPSRequest *)requestWithPath:(NSString *)path
                              key:(NSString *)key
                            betas:(NSArray *)betas
                             body:(id)body {
    HTTPSRequest *request = [HTTPSRequest new];
    request.host = Host;
    request.path = path;
    NSMutableDictionary *headers =
        [@{@"x-api-key" : key ?: @"", @"anthropic-version" : Version} mutableCopy];
    if (body) {
        headers[@"Content-Type"] = @"application/json";
        request.body = PRLJSONData(body);
    }
    if (betas.count) headers[@"anthropic-beta"] = [betas componentsJoinedByString:@","];
    request.headers = headers;
    return request;
}

// ---- the messages ----

static NSDictionary *TextBlock(NSString *text) {
    return @{@"type" : @"text", @"text" : text};
}

static NSArray *BlocksOfQuestion(PRLQuestion *question, PRLChat *chat) {
    NSMutableArray *blocks = [NSMutableArray array];
    for (NSString *name in question.photos) {
        NSData *jpeg = [NSData dataWithContentsOfFile:[chat pathOfPhoto:name]];
        if (!jpeg) continue;
        [blocks addObject:@{
            @"type" : @"image",
            @"source" : @{
                @"type" : @"base64",
                @"media_type" : @"image/jpeg",
                @"data" : [jpeg base64Encoding]
            }
        }];
    }
    if (question.note.length) [blocks addObject:TextBlock(question.note)];
    if (question.text.length) [blocks addObject:TextBlock(question.text)];
    return blocks;
}

+ (NSArray *)messagesOfChat:(PRLChat *)chat {
    NSMutableArray *result = [NSMutableArray array];
    NSArray *messages = chat.messages;
    for (NSUInteger i = 0; i < messages.count; i++) {
        id message = messages[i], next = i + 1 < messages.count ? messages[i + 1] : nil;
        if ([message isKindOfClass:[PRLAnswer class]]) {
            if ([message isRefused]) continue;
            for (NSArray *blocks in [message responses])
                [result addObject:@{@"role" : @"assistant", @"content" : blocks}];
            continue;
        }
        // Claude refused to answer this question. If it stays, Claude refuses the next one too.
        if ([next isKindOfClass:[PRLAnswer class]] && [next isRefused]) continue;
        NSArray *blocks = BlocksOfQuestion(message, chat);
        if (blocks.count) [result addObject:@{@"role" : @"user", @"content" : blocks}];
    }
    return result;
}

+ (NSDictionary *)bodyForChat:(PRLChat *)chat answer:(PRLAnswer *)answer {
    NSMutableDictionary *thinking =
        [@{@"type" : @"adaptive", @"display" : @"summarized"} mutableCopy];
    if (chat.dropsOldThoughts)
        thinking[@"block_binding"] = @{@"prefix_mismatch_behavior" : @"drop_block"};
    NSMutableDictionary *body = [@{
        @"messages" : [self messagesOfChat:chat], // loads the chat, so it comes first
        @"model" : chat.model,
        @"max_tokens" : @(MaximumTokens),
        @"stream" : @YES,
        @"system" : chat.instructions,
        @"thinking" : thinking,
        @"output_config" : @{@"effort" : chat.effort},
        // The API keeps the start of the chat for some minutes. Then the next question costs less.
        @"cache_control" : @{@"type" : @"ephemeral"},
    } mutableCopy];
    if (chat.usesSearch)
        body[@"tools"] = @[ @{@"type" : @"web_search_20260318", @"name" : @"web_search"} ];
    if ([PRLModel modelWithIdentifier:chat.model].hasFallback) body[@"fallbacks"] = @"default";
    if (answer.containerID && answer.responses.count) body[@"container"] = answer.containerID;
    return body;
}

+ (HTTPSRequest *)requestForChat:(PRLChat *)chat answer:(PRLAnswer *)answer key:(NSString *)key {
    NSDictionary *body = [self bodyForChat:chat answer:answer];
    NSMutableArray *betas = [NSMutableArray array];
    if (body[@"fallbacks"]) [betas addObject:FallbackBeta];
    if (chat.dropsOldThoughts) [betas addObject:ThoughtsBeta];
    HTTPSRequest *request = [self requestWithPath:@"/v1/messages" key:key betas:betas body:body];
    request.timeout = 180; // Claude can think for a long time
    return request;
}

// ---- the other requests ----

+ (HTTPSRequest *)titleRequestForChat:(PRLChat *)chat key:(NSString *)key {
    NSMutableString *text = [NSMutableString string];
    for (id message in chat.messages) {
        BOOL isQuestion = [message isKindOfClass:[PRLQuestion class]];
        [text appendFormat:@"%@: %@\n\n", isQuestion ? @"User" : @"Claude",
                           PRLStart([message text], 1000)];
        if (text.length > 2500) break;
    }
    NSString *task =
        @"Write a title for this chat, in the language of the user. Use 2 to 5 words. Answer only "
        @"with the title, without quotation marks and without a period at the "
        @"end.\n\n<chat>\n%@</chat>";
    NSDictionary *body = @{
        @"model" : [PRLModel quick].identifier,
        @"max_tokens" : @200,
        @"thinking" : @{@"type" : @"disabled"},
        @"messages" :
            @[ @{@"role" : @"user", @"content" : [NSString stringWithFormat:task, text]} ],
    };
    return [self requestWithPath:@"/v1/messages" key:key betas:nil body:body];
}

+ (HTTPSRequest *)modelsRequestWithKey:(NSString *)key {
    return [self requestWithPath:@"/v1/models?limit=100" key:key betas:nil body:nil];
}

@end
