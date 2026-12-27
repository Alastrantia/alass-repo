// The words of the song, over the cover. A tap closes them.
#import "TASkin.h"

@interface TALyricsView : UIView
@property (nonatomic, copy) NSString *videoId; // the song that plays now
- (void)load;                                  // get the words of that song, if not done already
@end
