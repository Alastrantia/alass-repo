// Shows the address of the page for a computer, and the code for it (see PRLKeyServer.h).
#import "PRLSkin.h"

@interface PRLComputerVC : PRLViewController
@property (nonatomic, copy) void (^onKey)(NSString *key);
@end
