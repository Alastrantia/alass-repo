// "Up Next": the back of the player, with the queue and the Shuffle, Repeat and Edit keys.
#import "TASkin.h"

@interface TAQueue : UIView <UITableViewDataSource, UITableViewDelegate>
- (void)reload;
- (void)showCurrent; // scroll the current song to the top
@end
