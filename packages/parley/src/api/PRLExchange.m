#import "PRLExchange.h"
#import "PRLCore.h"
#import "PRLEventStream.h"
#import "PRLModel.h"
#import "PRLRequest.h"
#import "PRLSettings.h"

static const NSTimeInterval ChangeInterval = .1; // the A4 chip needs time to draw
static const int MaximumRetries = 3;
static const int MaximumPauses = 8;   // how often Claude can continue a long search
static const double LongestWait = 20; // seconds

// ---- problems ----

@interface PRLProblem : NSObject
@property (nonatomic) NSInteger status;               // HTTP, or 0
@property (nonatomic, copy) NSString *type, *message; // from the API
@property (nonatomic) NSTimeInterval wait;            // the API tells how long, or 0
@property (nonatomic) NSError *networkError;
@end

@implementation PRLProblem

+ (PRLProblem *)problemWithBody:(NSDictionary *)body status:(NSInteger)status {
    PRLProblem *problem = [self new];
    NSDictionary *error = PRLDictionary(body[@"error"]);
    problem.status = status;
    problem.type = PRLString(error[@"type"]);
    problem.message = PRLString(error[@"message"]);
    return problem;
}

- (BOOL)contains:(NSString *)words {
    return [_message rangeOfString:words options:NSCaseInsensitiveSearch].location != NSNotFound;
}

// A second try can help.
- (BOOL)isTemporary {
    if (_networkError)
        return _networkError.code == HTTPSErrorOffline ||
               _networkError.code == HTTPSErrorInterrupted;
    return _status == 429 || _status >= 500 || [_type isEqual:@"overloaded_error"] ||
           [_type isEqual:@"api_error"];
}

- (BOOL)isWrongKey {
    return _status == 401;
}

- (BOOL)hasChangedChat {
    return [self contains:@"bound to a different conversation"];
}

- (NSString *)textForUser {
    switch (_networkError.code) {
    case HTTPSErrorOffline:
        return Tr(@"There is no connection to the internet.");
    case HTTPSErrorInterrupted:
        return Tr(@"The connection was lost.");
    case HTTPSErrorNotTrusted:
        return Tr(@"The connection is not safe. Make sure that the date and time of the iPhone are "
                  @"correct.");
    case HTTPSErrorProtocol:
        return Tr(@"The server gave an answer that Parley does not know.");
    }
    if (self.isWrongKey)
        return Tr(@"The API key is not correct. You can change it in the settings.");
    if (_status == 402 || [self contains:@"credit balance"])
        return Tr(@"Your API account has no credit. Add credit on platform.claude.com, or claim "
                  @"the monthly "
                  @"credit of your Claude plan on claude.ai.");
    if (_status == 404) return Tr(@"Your API account cannot use this model.");
    if (_status == 413 || [self contains:@"prompt is too long"])
        return Tr(@"This chat is too long. Start a new one.");
    if (_status == 429) return Tr(@"You reached the limit of your API account. Wait for a moment.");
    if (self.isTemporary) return Tr(@"Claude has too much to do at the moment. Try again soon.");
    return _message.length ? _message : Tr(@"Something went wrong.");
}

@end

// ---- one answer ----

@implementation PRLExchange {
    HTTPSRequest *_request;
    BOOL _isStopped, _hasChange;
    int _retries, _pauses;
}

- (id)initWithChat:(PRLChat *)chat {
    if ((self = [super init])) {
        _chat = chat;
        _answer = [chat addAnswer];
    }
    return self;
}

- (void)start {
    [self sendRequest];
}

- (void)stop {
    if (_answer.isFinished) return;
    _isStopped = YES;
    [_request cancel];
    [self addCost]; // the API counts what it wrote until now
    [self end];
}

- (void)end {
    [_answer finish];
    [_chat save];
    self.onChange = nil;
    if (self.onEnd) self.onEnd();
    self.onEnd = nil;
}

- (void)sendRequest {
    [_answer beginResponse];
    PRLEventStream *stream = [PRLEventStream new];
    NSMutableData *errorBody = [NSMutableData data];
    __block NSInteger status = 0;
    __block NSTimeInterval wait = 0;
    HTTPSRequest *request = [PRLRequest requestForChat:_chat answer:_answer key:[PRLSettings key]];
    request.onResponse = ^(NSInteger code, NSDictionary *headers) {
        status = code;
        wait = [headers[@"retry-after"] doubleValue];
    };
    // Read the JSON here, in the background. Only the small rest runs on the main thread.
    request.onData = ^(NSData *data) {
        if (status != 200) {
            [errorBody appendData:data];
            return;
        }
        NSArray *events = [stream eventsWithData:data];
        if (events.count) PRLMain(^{ [self addEvents:events]; });
    };
    request.onEnd = ^(NSError *error) {
        PRLProblem *problem = nil;
        if (error || status != 200) {
            problem = [PRLProblem problemWithBody:PRLDictionary(PRLJSONObject(errorBody))
                                           status:status];
            problem.networkError = error;
            problem.wait = wait;
        }
        PRLMain(^{ [self requestDidEnd:problem]; });
    };
    _request = request;
    [request start];
}

- (void)addEvents:(NSArray *)events {
    if (_isStopped) return;
    for (NSDictionary *event in events) {
        // An error can also come in the middle of the stream.
        if ([event[@"type"] isEqual:@"error"]) {
            [_request cancel];
            [self requestDidEnd:[PRLProblem problemWithBody:event status:0]];
            return;
        }
        [_answer addEvent:event];
    }
    if (_hasChange) return;
    _hasChange = YES;
    [self performSelector:@selector(tellChange) withObject:nil afterDelay:ChangeInterval];
}

- (void)tellChange {
    _hasChange = NO;
    if (self.onChange) self.onChange();
}

- (void)addCost {
    // Use the model that answered: a fallback can have a different price.
    double cost = [[PRLModel modelWithIdentifier:_answer.model] costOfUsage:_answer.usage];
    _answer.cost += cost;
    _chat.cost += cost;
    [PRLSettings addCost:cost];
}

- (void)requestDidEnd:(PRLProblem *)problem {
    if (_isStopped || _answer.isFinished) return;
    [self addCost];
    // The stream can break before its last event.
    if (!problem && !_answer.stopReason) {
        problem = [PRLProblem new];
        problem.networkError = [NSError errorWithDomain:HTTPSErrorDomain
                                                   code:HTTPSErrorInterrupted
                                               userInfo:nil];
    }
    if (problem) {
        [self solve:problem];
        return;
    }
    NSString *reason = _answer.stopReason;
    if ([reason isEqual:@"pause_turn"] && _pauses++ < MaximumPauses) {
        [self sendRequest];
        return;
    }
    if ([reason isEqual:@"refusal"]) {
        _answer.isRefused = YES;
        _answer.errorText = Tr(@"Claude cannot help with this request.");
    } else if ([reason isEqual:@"max_tokens"]) {
        _answer.errorText = Tr(@"The answer reached the maximum length.");
    } else if ([reason isEqual:@"model_context_window_exceeded"]) {
        _answer.errorText = Tr(@"This chat is too long. Start a new one.");
    }
    [self end];
}

- (void)solve:(PRLProblem *)problem {
    BOOL hasContent = _answer.text.length || _answer.steps.count;
    if (problem.hasChangedChat && !_chat.dropsOldThoughts) {
        _chat.dropsOldThoughts = YES;
        [self sendRequest];
        return;
    }
    if (problem.isTemporary && !hasContent && _retries < MaximumRetries &&
        problem.wait <= LongestWait) {
        NSTimeInterval wait = problem.wait ?: 1 << _retries; // 1, 2, 4 seconds
        _retries++;
        [self performSelector:@selector(sendAgain) withObject:nil afterDelay:wait];
        return;
    }
    _answer.errorText = problem.textForUser;
    _answer.isWrongKey = problem.isWrongKey;
    [self end];
}

- (void)sendAgain {
    if (!_isStopped) [self sendRequest];
}

@end

// ---- short requests: the complete answer at once ----

static void Send(HTTPSRequest *request, void (^done)(NSDictionary *body, PRLProblem *problem)) {
    NSMutableData *data = [NSMutableData data];
    __block NSInteger status = 0;
    request.onResponse = ^(NSInteger code, NSDictionary *headers) { status = code; };
    request.onData = ^(NSData *part) { [data appendData:part]; };
    request.onEnd = ^(NSError *error) {
        NSDictionary *body = PRLDictionary(PRLJSONObject(data));
        PRLProblem *problem = nil;
        if (error || status != 200) {
            problem = [PRLProblem problemWithBody:body status:status];
            problem.networkError = error;
        }
        PRLMain(^{ done(body, problem); });
    };
    [request start];
}

void PRLMakeTitle(PRLChat *chat) {
    Send([PRLRequest titleRequestForChat:chat key:[PRLSettings key]],
         ^(NSDictionary *body, PRLProblem *problem) {
             NSMutableString *title = [NSMutableString string];
             for (id block in PRLArray(body[@"content"]))
                 [title appendString:PRLString(PRLDictionary(block)[@"text"])];
             double cost = [[PRLModel quick] costOfUsage:PRLDictionary(body[@"usage"])];
             [PRLSettings addCost:cost];
             chat.cost += cost;
             // The user can write a title while this request runs.
             if (chat.title.length || !PRLTrimmed(title).length) return;
             chat.title = PRLStart(PRLTrimmed(title), 60);
             [chat save];
         });
}

void PRLCheckKey(NSString *key, void (^done)(NSString *error)) {
    Send([PRLRequest modelsRequestWithKey:key], ^(NSDictionary *body, PRLProblem *problem) {
        if (!problem) [PRLModel learnFromList:body];
        done(problem.isWrongKey ? Tr(@"Copy it again from platform.claude.com.")
                                : problem.textForUser);
    });
}
