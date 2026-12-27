// Keeps the running answers, also while their chat is not on the screen or the app is in the
// background. Makes the title of a new chat after its first answer.
#import "PRLExchange.h"

extern NSString *const PRLWorkDidChange; // an answer started or ended. The object is the chat.

@interface PRLWork : NSObject
+ (PRLExchange *)startAnswerFor:(PRLChat *)chat;
+ (PRLExchange *)exchangeOf:(PRLChat *)chat; // nil if Claude does not write in this chat now
@end
