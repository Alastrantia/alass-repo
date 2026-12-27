// Builds the requests for the Claude API: https://platform.claude.com/docs/en/api/messages
#import "HTTPSRequest.h"
@class PRLChat, PRLAnswer;

NSString *PRLToday(void); // "Sunday, 27 December 2026", in English for Claude
NSString *PRLInstructions(NSString *ofUser, NSString *today);

@interface PRLRequest : NSObject
// Asks for the next answer. `answer` is the last message of the chat. If it already has responses,
// Claude continues it.
+ (HTTPSRequest *)requestForChat:(PRLChat *)chat answer:(PRLAnswer *)answer key:(NSString *)key;
+ (NSDictionary *)bodyForChat:(PRLChat *)chat answer:(PRLAnswer *)answer; // for the tests
+ (HTTPSRequest *)titleRequestForChat:(PRLChat *)chat key:(NSString *)key;
+ (HTTPSRequest *)modelsRequestWithKey:(NSString *)key;
@end
