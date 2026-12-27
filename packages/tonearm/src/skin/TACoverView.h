#import "TALibrary.h"

// Shows a cover. It remembers the cover that it must show, because table cells are used again.
@interface TACoverView : UIView
- (void)setTrack:(TATrack *)track size:(TACoverSize)size;
- (void)setURL:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size;
@end
