// Reads the Markdown that Claude writes. It knows the parts that Claude uses, not the full
// standard.
#import <Foundation/Foundation.h>

typedef enum {
    PRLBlockText,
    PRLBlockHeading,
    PRLBlockItem, // of a list
    PRLBlockCode,
    PRLBlockTable,
    PRLBlockRule, // a horizontal line
} PRLBlockKind;

// A part of the text with its own lines, such as a paragraph.
@interface PRLBlock : NSObject
@property (nonatomic) PRLBlockKind kind;
@property (nonatomic, copy) NSString *text; // Markdown for one block, but the plain text for code
@property (nonatomic) int level; // heading: 1 to 6. In a list: 1 for the outer list, 2...
@property (nonatomic, copy) NSString *marker;   // item: "•" or "3."
@property (nonatomic, copy) NSString *language; // code: "python", or empty
@property (nonatomic, copy) NSArray *rows;      // table: rows of cells. The first one is the head.
@property (nonatomic) BOOL isQuote;
@property (nonatomic) BOOL isOpen; // more text will come, so a missing end mark is not a mistake
@end

typedef enum {
    PRLStyleBold = 1 << 0,
    PRLStyleItalic = 1 << 1,
    PRLStyleCode = 1 << 2,
    PRLStyleStrike = 1 << 3,
    PRLStyleSource = 1 << 4, // the text is the number of a source
    // In a program, see PRLCodeColors.h:
    PRLStyleComment = 1 << 5,
    PRLStyleLiteral = 1 << 6, // a text or a number
    PRLStyleKeyword = 1 << 7,
} PRLStyle;

// A part of a block with the same style.
@interface PRLRun : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) PRLStyle style;
@property (nonatomic, copy) NSString *link; // a URL, or nil
@end

NSArray *PRLBlocksOfMarkdown(NSString *markdown, BOOL isOpen);
NSArray *PRLRunsOfText(NSString *text, BOOL isOpen);

// The text without marks, for the clipboard, a title or VoiceOver.
NSString *PRLPlainText(NSString *markdown);
