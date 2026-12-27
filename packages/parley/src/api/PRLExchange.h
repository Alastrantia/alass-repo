// Gets one answer from the API: sends the chat, collects the stream, tries again after a problem.
// Use it on the main thread. All blocks run there too.
#import "PRLChat.h"

@interface PRLExchange : NSObject

@property (nonatomic, readonly) PRLChat *chat;
@property (nonatomic, readonly) PRLAnswer *answer;
@property (nonatomic, copy) void (^onChange)(void)
    ; // the answer has more text. At most 10 times each second.
@property (nonatomic, copy) void (^onEnd)(void);

- (id)initWithChat:(PRLChat *)chat; // adds the answer to the chat
- (void)start;
- (void)stop; // keeps what is there

@end

// A short title for a new chat, from the quickest model.
void PRLMakeTitle(PRLChat *chat);

// Asks the API for its models. This also shows if the key is correct. `error` is a text for the
// user.
void PRLCheckKey(NSString *key, void (^done)(NSString *error));
