// The rows of a chat. Each paragraph, table row or part of a program is one row of the list, so
// that iOS draws only what is on the screen, also in a very long answer.
//
// A row knows its height and draws itself. It has no views. It can be made in the background.
#import "PRLTextLayout.h"

typedef enum {
    PRLActionOpen,  // value: a URL
    PRLActionCopy,  // value: a text
    PRLActionShare, // value: a text
    PRLActionPhoto, // value: a file name
    PRLActionRetry,
    PRLActionSettings,
    PRLActionToggleSteps,
    PRLActionToggleSources,
} PRLActionKind;

// A part of a row that reacts to a touch.
@interface PRLAction : NSObject
@property (nonatomic) PRLActionKind kind;
@property (nonatomic, copy) NSString *value;
@property (nonatomic) CGRect frame; // the area that becomes dark
+ (PRLAction *)kind:(PRLActionKind)kind value:(NSString *)value frame:(CGRect)frame;
@end

extern const CGFloat PRLPageMargin; // 16
extern const CGFloat PRLTextWidth;  // between the margins: 288

@interface PRLRow : NSObject
@property (nonatomic) CGFloat gap; // empty space above the content
@property (nonatomic, readonly) CGFloat contentHeight;
@property (nonatomic, readonly) CGFloat height;
@property (nonatomic, readonly) BOOL isWaiting; // the list shows a spinner in this row
- (void)drawContent;                            // the origin is below the gap
- (PRLAction *)actionAt:(CGPoint)point;         // in the content
- (NSString *)spokenText;                       // for VoiceOver
@end

// ---- in an answer ----

@interface PRLTextRow : PRLRow // a paragraph, a heading, an item of a list or a quote
@property (nonatomic) BOOL startsQuote;
- (id)initWithBlock:(PRLBlock *)block sizeStep:(int)sizeStep;
@end

@interface PRLRuleRow : PRLRow
@end

@interface PRLCodeRow : PRLRow
+ (NSArray *)rowsOfBlock:(PRLBlock *)block sizeStep:(int)sizeStep;
@end

@interface PRLTableRow : PRLRow
+ (NSArray *)rowsOfBlock:(PRLBlock *)block sizeStep:(int)sizeStep;
@end

// ---- around an answer ----

@interface PRLStatusRow : PRLRow // "Thinking… 12 s", with a spinner
- (id)initWithText:(NSString *)text;
@end

@interface PRLStepsRow : PRLRow // "Thought for 12 s". A touch shows the details.
- (id)initWithText:(NSString *)text
          isSearch:(BOOL)isSearch
            isOpen:(BOOL)isOpen
           canOpen:(BOOL)canOpen;
@end

@interface PRLNoteRow : PRLRow // a detail: a thought, or a page with a link
- (id)initWithText:(NSString *)text link:(NSString *)link number:(int)number sizeStep:(int)sizeStep;
@end

@interface PRLFooterRow : PRLRow            // copy, share, try again, and the number of sources
@property (nonatomic, copy) NSString *text; // Markdown of the answer
@property (nonatomic) BOOL hasButtons;
@property (nonatomic) NSUInteger sourceCount;
@end

@interface PRLProblemRow : PRLRow
- (id)initWithText:(NSString *)text button:(NSString *)button action:(PRLActionKind)kind;
@end

// ---- a question ----

@interface PRLQuestionRow : PRLRow
- (id)initWithText:(NSString *)text photos:(NSArray *)paths sizeStep:(int)sizeStep;
@end

// ---- helpers ----

NSString *PRLHostOfURL(NSString *url); // "www.example.org/page" gives "example.org"
