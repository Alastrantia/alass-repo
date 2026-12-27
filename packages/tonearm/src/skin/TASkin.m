// The basic style helpers: track titles, stretched pictures, labels and the navigation bar.
#import "TASkin.h"

// The guest in "Song (feat. X)". `mark` becomes the range of " (feat. X)".
static NSString *GuestInTitle(NSString *title, NSRange *mark) {
    NSCharacterSet *open = [NSCharacterSet characterSetWithCharactersInString:@"(["];
    NSCharacterSet *close = [NSCharacterSet characterSetWithCharactersInString:@")]"];
    NSUInteger length = title.length, from = 0;
    while (from < length) {
        NSRange rest = NSMakeRange(from, length - from);
        NSUInteger start = [title rangeOfCharacterFromSet:open options:0 range:rest].location;
        if (start == NSNotFound) return nil;
        from = start + 1;
        rest = NSMakeRange(from, length - from);
        NSUInteger end = [title rangeOfCharacterFromSet:close options:0 range:rest].location;
        if (end == NSNotFound) return nil;
        NSString *inside = [title substringWithRange:NSMakeRange(from, end - from)];
        NSUInteger space = [inside rangeOfString:@" "].location;
        if (space == NSNotFound) continue;
        NSString *firstWord = [inside substringToIndex:space].lowercaseString;
        if (![@[ @"feat", @"feat.", @"ft", @"ft.", @"featuring" ] containsObject:firstWord])
            continue;
        while (start > 0 && [title characterAtIndex:start - 1] == ' ')
            start--;
        *mark = NSMakeRange(start, end + 1 - start);
        return [[inside substringFromIndex:space]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    return nil;
}

// "Song (feat. X)" by Y reads better as "Song" by "Y feat. X".
NSString *TAShown(TATrack *track, NSString **artist) {
    if (artist) *artist = track.artist;
    NSRange mark;
    NSString *title = track.title, *guest = GuestInTitle(title, &mark);
    if (!guest.length || !mark.location) return title;
    // Do not repeat a guest that the artist text already names.
    if (artist && ![track.artist rangeOfString:guest options:NSCaseInsensitiveSearch].length)
        *artist = track.artist.length
                      ? [NSString stringWithFormat:@"%@ feat. %@", track.artist, guest]
                      : guest;
    return [title stringByReplacingCharactersInRange:mark withString:@""];
}

UIColor *TAPattern(NSString *name) {
    return [UIColor colorWithPatternImage:Picture(name)];
}

@implementation TASkin

+ (void)preparePictures {
    // The few larger pictures belong to the turntable, or show only without a cover.
    PreparePictures(320 * 142);
    Picture(@"gunmetal"); // behind the meters
}

+ (void)apply {
    UINavigationBar *bars = [UINavigationBar appearance];
    [bars setBackgroundImage:Picture(@"navbar") forBarMetrics:UIBarMetricsDefault];
    bars.shadowImage = Picture(@"navbar-shadow");
#if !TARGET_OS_MACCATALYST
    // iOS 6 knows only the UITextAttribute keys.
    bars.titleTextAttributes = @{
        UITextAttributeFont : TABold(20),
        UITextAttributeTextColor : TAInk,
        UITextAttributeTextShadowColor : TALift,
        UITextAttributeTextShadowOffset : [NSValue valueWithUIOffset:UIOffsetMake(0, 1)]
    };
#else
    NSShadow *shadow = [NSShadow new];
    shadow.shadowColor = [UIColor colorWithWhite:1 alpha:0.8];
    shadow.shadowOffset = CGSizeMake(0, 1);
    bars.titleTextAttributes = @{
        NSFontAttributeName : TABold(20),
        NSForegroundColorAttributeName : RGBColor(0x3b3f44),
        NSShadowAttributeName : shadow
    };
#endif
}
@end
