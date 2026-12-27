#import "TASkin.h"

static const CGFloat kToastTextWidth = 212;
static const NSTimeInterval kToastTime = 2.4; // how long the message stays

@implementation TAToast
+ (void)show:(NSString *)text {
    static UIImageView *lastToast; // only one toast at a time
    [lastToast removeFromSuperview];
    UIWindow *window = [UIApplication sharedApplication].delegate.window;
    if (!window || !text.length) return;
    UILabel *label = MakeLabel(CGRectMake(14, 9, kToastTextWidth, 0), TABold(14),
                               [UIColor whiteColor], [UIColor colorWithWhite:0 alpha:0.8], -1);
    label.numberOfLines = 4;
    label.textAlignment = NSTextAlignmentCenter;
    label.text = text;
    CGSize textSize = [label sizeThatFits:CGSizeMake(kToastTextWidth, 200)];
    label.frame = CGRectMake(14, 9, MAX(textSize.width, 60), textSize.height);
    UIImageView *toast =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"toast", 14, 14, 14, 14)];
    // Centred, above the tab bar: 96 pt from the bottom. 14 and 9 pt margins around the text.
    toast.frame = CGRectMake(roundf((window.bounds.size.width - label.frame.size.width - 28) / 2),
                             window.bounds.size.height - 96 - 14 - textSize.height - 18,
                             label.frame.size.width + 28, textSize.height + 20);
    [toast addSubview:label];
    toast.alpha = 0;
    [window addSubview:toast];
    lastToast = toast;
    [UIView animateWithDuration:0.2
        animations:^{ toast.alpha = 1; }
        completion:^(BOOL shown) {
            [UIView animateWithDuration:0.4
                delay:kToastTime
                options:UIViewAnimationOptionAllowUserInteraction
                animations:^{ toast.alpha = 0; }
                completion:^(BOOL hidden) { [toast removeFromSuperview]; }];
        }];
}
@end
