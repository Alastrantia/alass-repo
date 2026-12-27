#import "PRLCard.h"
#import "PRLRow.h"
#import "PRLSkin.h"

const CGFloat PRLCardHeadHeight = 26;

static const CGFloat SideMargin = 4;    // the shadow of the card is outside of the text column
static const CGFloat MiddleHeight = 40; // the middle repeats after this height

// A part of the card in its full width. To stretch a picture is slow on an iPhone 4, so this
// happens only once for each height. After that it is a simple copy.
static UIImage *Part(NSString *picture, CGFloat top, CGFloat bottom, CGFloat height) {
    static NSCache *parts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ parts = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%@ %.1f", picture, height];
    UIImage *part = [parts objectForKey:key];
    if (part) return part;
    CGSize size = CGSizeMake(PRLTextWidth + 2 * SideMargin, height);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [StretchedPicture(picture, top, 7, bottom, 7) drawInRect:(CGRect){CGPointZero, size}];
    part = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    [parts setObject:part forKey:key];
    return part;
}

void PRLDrawCardHead(CGFloat height) {
    [Part(@"code-top", 8, 3, height + 2) drawAtPoint:CGPointMake(PRLPageMargin - SideMargin, 0)];
}

void PRLDrawCardMiddle(CGFloat y, CGFloat height) {
    UIImage *part = Part(@"code-middle", 1, 1, MiddleHeight);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    UIRectClip(CGRectMake(0, y, 320, height));
    for (CGFloat top = y; top < y + height; top += MiddleHeight)
        [part drawAtPoint:CGPointMake(PRLPageMargin - SideMargin, top)];
    CGContextRestoreGState(context);
}

void PRLDrawCardEnd(CGFloat y, CGFloat height) {
    [Part(@"code-bottom", 2, 10, height) drawAtPoint:CGPointMake(PRLPageMargin - SideMargin, y)];
}
