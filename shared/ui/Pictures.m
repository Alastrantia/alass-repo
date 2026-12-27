#import "Pictures.h"
#if TARGET_OS_MACCATALYST
#import "dev/MacScreen.h" // the screen tests
#endif

UIImage *LoadPicture(NSString *name) {
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *path = [bundle pathForResource:[name stringByAppendingString:@"@2x"] ofType:@"png"]
                         ?: [bundle pathForResource:name ofType:@"png"];
    return path ? [UIImage imageWithContentsOfFile:path] : nil;
}

static UIImage *Decoded(UIImage *image) {
    CGImageAlphaInfo alpha = CGImageGetAlphaInfo(image.CGImage);
    BOOL isOpaque = alpha == kCGImageAlphaNone || alpha == kCGImageAlphaNoneSkipLast ||
                    alpha == kCGImageAlphaNoneSkipFirst;
    UIGraphicsBeginImageContextWithOptions(image.size, isOpaque, image.scale);
    [image drawAtPoint:CGPointZero];
    UIImage *decoded = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return decoded;
}

// iOS decodes a PNG when it shows it, and can forget the result. Then each change of the screen
// decodes all its pictures again. This function decodes each picture once and keeps the result.
UIImage *Picture(NSString *name) {
    static NSCache *pictures;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pictures = [NSCache new]; });
    UIImage *picture = [pictures objectForKey:name];
    if (picture) return picture;
    picture = LoadPicture(name);
    if (!picture) return nil;
    picture = Decoded(picture);
    [pictures setObject:picture forKey:name];
    return picture;
}

void PreparePictures(CGFloat largestArea) {
    for (NSString *path in [[NSBundle mainBundle] pathsForResourcesOfType:@"png" inDirectory:nil])
        @autoreleasepool {
            NSString *file = path.lastPathComponent.stringByDeletingPathExtension;
            if (![file hasSuffix:@"@2x"] || [file hasPrefix:@"Default"]) continue;
            NSString *name = [file substringToIndex:file.length - 3];
            CGSize size = LoadPicture(name).size; // this reads only the start of the file
            if (size.width * size.height <= largestArea) Picture(name);
        }
}

UIImage *StretchedPicture(NSString *name, CGFloat top, CGFloat left, CGFloat bottom,
                          CGFloat right) {
    return [Picture(name) resizableImageWithCapInsets:UIEdgeInsetsMake(top, left, bottom, right)
                                         resizingMode:UIImageResizingModeStretch];
}

UILabel *MakeLabel(CGRect frame, UIFont *font, UIColor *color, UIColor *shadow, CGFloat shadowY) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.shadowColor = shadow;
    label.shadowOffset = CGSizeMake(0, shadowY);
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

UIColor *RGBColor(unsigned value) {
    return [UIColor colorWithRed:(value >> 16 & 255) / 255.0
                           green:(value >> 8 & 255) / 255.0
                            blue:(value & 255) / 255.0
                           alpha:1];
}

CGFloat AppHeight(void) {
#if TARGET_OS_MACCATALYST
    return MacScreenHeight() - 20;
#else
    CGSize screen = [UIScreen mainScreen].bounds.size;
    return MAX(screen.width, screen.height) - 20; // 20 = the status bar
#endif
}
