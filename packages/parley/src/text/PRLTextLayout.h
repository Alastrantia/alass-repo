// Breaks styled text into lines and draws it, with Core Text. It can work in the background.
//
// UILabel of iOS 6 is slow with styled text and does not know which word was touched.
#import "PRLMarkdown.h"
#import <UIKit/UIKit.h>

typedef enum {
    PRLTextAnswer,   // Claude's text
    PRLTextQuestion, // the user's text
    PRLTextQuote,
    PRLTextCell, // in a table
    PRLTextCode,
    PRLTextNote,     // small: the thoughts of Claude
    PRLTextHeading1, // the levels 3 to 6 look the same
    PRLTextHeading2,
    PRLTextHeading3,
} PRLTextKind;

@interface PRLTextLayout : NSObject

@property (nonatomic, readonly) CGSize size; // the width is the width of the longest line
@property (nonatomic, readonly) NSUInteger lineCount;
@property (nonatomic, readonly) CGFloat lineHeight;

// `sizeStep` is 0 (small), 1 or 2 (large).
- (id)initWithRuns:(NSArray *)runs
              kind:(PRLTextKind)kind
             width:(CGFloat)width
          sizeStep:(int)sizeStep;

- (void)drawAt:(CGPoint)origin; // in the current context of UIKit

// The link or the source at this position, or nil. `frame` gets the area of its line.
- (PRLRun *)runAt:(CGPoint)point frame:(CGRect *)frame;

@end
