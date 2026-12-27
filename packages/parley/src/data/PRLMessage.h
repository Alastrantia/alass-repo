// The messages of a chat: a question of the user, or an answer of Claude.
#import <Foundation/Foundation.h>

@interface PRLMessage : NSObject
+ (PRLMessage *)messageWithDictionary:(NSDictionary *)dictionary; // a PRLQuestion or a PRLAnswer
- (NSDictionary *)dictionary;                                     // to save it
@end

@interface PRLQuestion : PRLMessage
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray *photos; // file names in the folder of the chat
@property (nonatomic, copy) NSString *note;  // a text only for Claude, such as a new date
@end

// One step that Claude did before or between the texts.
typedef enum { PRLStepThinking, PRLStepSearch } PRLStepKind;

@interface PRLStep : NSObject
@property (nonatomic) PRLStepKind kind;
@property (nonatomic, copy) NSString *text; // a summary of the thoughts, or the search words
@property (nonatomic, copy) NSArray *pages; // of a search: {url, title}
@property (nonatomic) NSTimeInterval seconds;
@property (nonatomic) BOOL isRunning;
@end

// Claude can need more than one response of the API for an answer. Each response has a list of
// blocks. The app keeps the blocks exactly as they came, because the API wants them back like that.
@interface PRLAnswer : PRLMessage

@property (nonatomic, copy) NSString *model;       // the one that really answered
@property (nonatomic, copy) NSString *stopReason;  // from the API, or nil
@property (nonatomic, copy) NSString *errorText;   // for the user, or nil
@property (nonatomic, copy) NSString *containerID; // for the next response, see PRLRequest
@property (nonatomic, readonly) NSDictionary *usage;
@property (nonatomic) double cost;     // in US dollars
@property (nonatomic) BOOL isRefused;  // Claude did not want to answer
@property (nonatomic) BOOL isWrongKey; // the API did not accept the key
@property (nonatomic) BOOL isFinished;

// ---- while the answer arrives ----
- (void)beginResponse;
- (void)addEvent:(NSDictionary *)event; // from the stream of the API
- (void)finish; // removes blocks that are not complete. The API rejects those.

// ---- for the screen ----
- (NSString *)text; // Markdown. A source has the form U+E000 number U+E001.
- (NSArray *)steps;
- (NSArray *)sources; // {url, title}. The first one has the number 1.

// ---- for the API ----
- (NSArray *)responses; // each one is a list of blocks

@end
