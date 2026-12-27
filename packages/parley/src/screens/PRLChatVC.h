// The screen of one chat.
#import "PRLChat.h"
#import "PRLSkin.h"

@interface PRLChatVC : PRLViewController
@property (nonatomic, readonly) PRLChat *chat;
- (id)initWithChat:(PRLChat *)chat;
- (void)focus; // shows the keyboard
@end
