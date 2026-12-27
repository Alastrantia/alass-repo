// The base class of the library screens.
#import <UIKit/UIKit.h>
#import "TACore.h"

@interface TAVC : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
- (UITableView *)makeTable;
- (void)showNowKey:(BOOL)want key:(UIButton *)key; // search puts it into its own bar
- (void)libraryChanged;                            // default: reload
- (void)playerChanged;                             // default: refresh visible rows
- (void)menuFor:(TATrack *)track
           from:(NSArray *)extra
           done:(void (^)(NSInteger))done; // the action sheet of a song
- (UIView *)emptyView:(NSString *)head
                 text:(NSString *)text
               button:(NSString *)button
               action:(SEL)action;
@end

void TAOpenNowPlaying(void);
void TAAddToMixtape(NSArray *tracks, UIViewController *from);
