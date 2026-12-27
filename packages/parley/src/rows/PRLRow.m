#import "PRLRow.h"

const CGFloat PRLPageMargin = 16, PRLTextWidth = 288;

@implementation PRLAction
+ (PRLAction *)kind:(PRLActionKind)kind value:(NSString *)value frame:(CGRect)frame {
    PRLAction *action = [PRLAction new];
    action.kind = kind;
    action.value = value;
    action.frame = frame;
    return action;
}
@end

@implementation PRLRow

- (CGFloat)height {
    return _gap + self.contentHeight;
}

- (CGFloat)contentHeight {
    return 0;
}

- (BOOL)isWaiting {
    return NO;
}

- (void)drawContent {
}

- (PRLAction *)actionAt:(CGPoint)point {
    return nil;
}

- (NSString *)spokenText {
    return nil;
}

@end

NSString *PRLHostOfURL(NSString *url) {
    NSString *host = [NSURL URLWithString:url].host ?: url;
    return [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
}
