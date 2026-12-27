#import "ViewTree.h"
#import "MacScreen.h"

static const int LargestTouchReach = 160; // points in each direction

static BOOL IsInside(UIView *view, UIView *ancestor) {
    return view && [view isDescendantOfView:ancestor];
}

static NSArray *Numbers(CGRect rect) {
    return @[ @(rect.origin.x), @(rect.origin.y), @(rect.size.width), @(rect.size.height) ];
}

// The windows of the app. On the Mac: the area of the screen in the window.
static NSArray *Screens(void) {
#if TARGET_OS_MACCATALYST
    return @[ MacScreenView() ];
#else
    return [UIApplication sharedApplication].windows;
#endif
}

CGRect FrameOnScreen(UIView *view) {
#if TARGET_OS_MACCATALYST
    return [view convertRect:view.bounds toView:MacScreenView()];
#else
    return [view convertRect:view.bounds toView:nil];
#endif
}

static UIView *FindIn(UIView *view, BOOL (^matches)(UIView *)) {
    if (view.hidden || view.alpha < .05) return nil;
    for (UIView *subview in view.subviews.reverseObjectEnumerator) {
        UIView *found = FindIn(subview, matches);
        if (found) return found;
    }
    return matches(view) ? view : nil;
}

id FindView(BOOL (^matches)(UIView *)) {
    for (UIView *screen in Screens().reverseObjectEnumerator) {
        UIView *found = FindIn(screen, matches);
        if (found) return found;
    }
    return nil;
}

static NSString *HexColor(UIColor *color) {
    CGFloat red, green, blue, alpha, white;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) {
        if (![color getWhite:&white alpha:&alpha]) return @"000000";
        red = green = blue = white;
    }
    return [NSString stringWithFormat:@"%02x%02x%02x", (int)(red * 255 + .5),
                                      (int)(green * 255 + .5), (int)(blue * 255 + .5)];
}

static void DescribeLabel(UILabel *label, NSMutableDictionary *entry) {
    entry[@"text"] = label.text;
    entry[@"font"] = label.font.fontName;
    entry[@"size"] = @(label.font.pointSize);
    UIColor *color = label.highlighted ? label.highlightedTextColor : label.textColor;
#if TARGET_OS_MACCATALYST // the colors of macOS are different in light and dark areas
    color = [color resolvedColorWithTraitCollection:label.traitCollection];
#endif
    entry[@"color"] = HexColor(color);
    CGSize room = label.bounds.size;
    BOOL oneLine = label.numberOfLines == 1;
    CGSize needed = [label sizeThatFits:CGSizeMake(oneLine ? 5000 : room.width, 5000)];
    BOOL tooWide = needed.width > room.width + 1;
    BOOL tooHigh = !oneLine && needed.height > room.height + 2;
    entry[@"cut"] = @(!label.adjustsFontSizeToFitWidth && (tooWide || tooHigh));
}

static BOOL IsInNavigationBar(UIView *view) {
    while (view && ![view isKindOfClass:[UINavigationBar class]])
        view = view.superview;
    return view != nil;
}

// Go from the centre (of the knob, if there is one) in four directions, until a touch goes to a
// different view.
static CGSize TouchArea(UIView *view, UIView *screen, CGRect visible) {
    CGPoint start = CGPointMake(CGRectGetMidX(visible), CGRectGetMidY(visible));
    if ([view respondsToSelector:NSSelectorFromString(@"knob")]) {
        UIView *knob = [view valueForKey:@"knob"];
        start = [knob.superview convertPoint:knob.center toView:screen];
    }
    if (!IsInside([screen hitTest:start withEvent:nil], view)) return CGSizeZero;
    int (^reach)(int, int) = ^(int dx, int dy) {
        int distance = 0;
        while (distance < LargestTouchReach) {
            CGPoint next =
                CGPointMake(start.x + dx * (distance + 1), start.y + dy * (distance + 1));
            if (!IsInside([screen hitTest:next withEvent:nil], view)) break;
            distance++;
        }
        return distance;
    };
    return CGSizeMake(reach(-1, 0) + 1 + reach(1, 0), reach(0, -1) + 1 + reach(0, 1));
}

static BOOL IsCovered(UIView *view, UIView *screen, CGRect visible) {
    CGPoint middle = CGPointMake(CGRectGetMidX(visible), CGRectGetMidY(visible));
#if !TARGET_OS_MACCATALYST
    // A window in front, for example the keyboard. The status bar and similar windows are empty
    // here.
    for (UIWindow *other in [UIApplication sharedApplication].windows.reverseObjectEnumerator) {
        if (other == view.window) break;
        UIView *front = other.hidden ? nil : [other hitTest:middle withEvent:nil];
        if (front && front != other) return YES;
    }
#endif
    UIView *top = [screen hitTest:middle withEvent:nil];
    return top && !IsInside(view, top) && !IsInside(top, view.superview);
}

static NSDictionary *Describe(UIView *view, UIView *screen, CGRect frame, CGRect visible,
                              CGFloat alpha) {
    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    entry[@"class"] = NSStringFromClass([view class]);
    entry[@"parent"] = NSStringFromClass([view.superview class]) ?: @"";
    entry[@"frame"] = Numbers(frame);
    entry[@"visible"] = Numbers(visible);
    entry[@"alpha"] = @(alpha);
    if (view.accessibilityLabel) entry[@"label"] = view.accessibilityLabel;
    if ([view isKindOfClass:[UILabel class]] && [(UILabel *)view text].length) {
        DescribeLabel((UILabel *)view, entry);
        entry[@"covered"] = @(IsCovered(view, screen, visible));
    }
    if ([view isKindOfClass:[UIImageView class]] && [(UIImageView *)view image]) {
        UIImage *image = [(UIImageView *)view image];
        entry[@"image"] = @[ @(image.size.width), @(image.size.height) ];
        entry[@"room"] = @[ @(view.bounds.size.width), @(view.bounds.size.height) ];
        entry[@"stretches"] = @(!UIEdgeInsetsEqualToEdgeInsets(image.capInsets, UIEdgeInsetsZero));
    }
    if ([view isKindOfClass:[UIControl class]] && [(UIControl *)view isEnabled] &&
        view.userInteractionEnabled) {
        CGSize area = TouchArea(view, screen, visible);
        entry[@"inBar"] = @(IsInNavigationBar(view));
        entry[@"touch"] = @[ @(area.width), @(area.height) ];
        if ([view isKindOfClass:[UIButton class]] && [(UIButton *)view currentTitle].length)
            entry[@"label"] = [(UIButton *)view currentTitle];
    }
    return entry;
}

static void Collect(UIView *view, UIView *screen, CGRect clip, CGFloat alpha,
                    NSMutableArray *list) {
    alpha *= view.alpha;
    if (view.hidden || alpha < .05) return;
    CGRect frame = [view convertRect:view.bounds toView:screen];
    CGRect visible = CGRectIntersection(clip, frame);
    if (!CGRectIsEmpty(visible)) [list addObject:Describe(view, screen, frame, visible, alpha)];
    BOOL clips = view.clipsToBounds || [view isKindOfClass:[UIScrollView class]];
    for (UIView *subview in view.subviews)
        Collect(subview, screen, clips ? visible : clip, alpha, list);
}

NSArray *ViewTree(void) {
    NSMutableArray *list = [NSMutableArray array];
    for (UIView *screen in Screens())
        Collect(screen, screen, screen.bounds, 1, list);
    return list;
}
