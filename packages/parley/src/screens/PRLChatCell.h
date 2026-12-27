// A chat in the list: title, time and the start of the last message.
#import "PRLChat.h"
#import <UIKit/UIKit.h>

extern const CGFloat PRLChatCellHeight; // 62

@interface PRLChatCell : UITableViewCell
- (void)showChat:(PRLChat *)chat isWriting:(BOOL)isWriting;
@end
