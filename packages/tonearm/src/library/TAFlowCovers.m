#import "TAFlowCovers.h"
#import "TASkin.h"

const CGFloat TAFlowSide = 172, TAFlowReflection = 96;
NSString *const TAFlowCoverReady = @"TAFlowCoverReady";

// The format of a file: only pixels, in the format of the display. The graphics chip needs rows
// with a multiple of 64 bytes. With other rows, iOS makes a copy of each picture first.
static const size_t kWidth = 344, kHeight = 536, kRowBytes = 1408;
static const CGBitmapInfo kFormat = kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little;
static const double kThreadPriority = 0.2; // the music and the touches are more important

static NSMutableArray *sWaiting; // the albums that the thread must look at
static BOOL sIsWorking;

// Draw the cover and its fading reflection in one opaque picture: one texture for each cover.
static NSData *PixelsOfCover(UIImage *cover) {
    CGFloat side = TAFlowSide, height = TAFlowReflection;
    NSMutableData *pixels = [NSMutableData dataWithLength:kRowBytes * kHeight];
    CGColorSpaceRef colourSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, kWidth, kHeight, 8, kRowBytes,
                                                 colourSpace, kFormat);
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    // UIKit has its origin at the top left, and this screen has two pixels for each point.
    CGContextTranslateCTM(context, 0, kHeight);
    CGContextScaleCTM(context, 2, -2);
    UIGraphicsPushContext(context);
    [cover drawInRect:CGRectMake(0, 0, side, side)];
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(0, side + 1, side, height));
    CGContextTranslateCTM(context, 0, 2 * side + 1);
    CGContextScaleCTM(context, 1, -1);
    [cover drawInRect:CGRectMake(0, 0, side, side)];
    CGContextRestoreGState(context);
    // A black gradient: the reflection is black again where the titles start.
    CGFloat colours[] = {0, 0, 0, 0.6, 0, 0, 0, 1}, locations[] = {0, 0.7};
    CGGradientRef gradient =
        CGGradientCreateWithColorComponents(colourSpace, colours, locations, 2);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0, side),
                                CGPointMake(0, side + height), kCGGradientDrawsAfterEndLocation);
    UIGraphicsPopContext();
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colourSpace);
    CGContextRelease(context);
    return pixels;
}

static id PictureWithPixels(NSData *pixels) {
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGColorSpaceRef colourSpace = CGColorSpaceCreateDeviceRGB();
    CGImageRef picture = CGImageCreate(kWidth, kHeight, 8, 32, kRowBytes, colourSpace, kFormat,
                                       provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(colourSpace);
    CGDataProviderRelease(provider);
    return CFBridgingRelease(picture);
}

@implementation TAFlowCovers

+ (NSString *)nameOf:(TAAlbum *)album {
    NSString *key = [TACovers key:album.cover vid:album.firstVid size:TACoverLarge];
    return key ? [key stringByAppendingString:@".pixels"] : nil;
}

+ (NSString *)pathOf:(NSString *)name {
    return TACaches([@"Flow" stringByAppendingPathComponent:name]);
}

#pragma mark - show

+ (id)pictureOf:(TAAlbum *)album {
    NSString *name = [self nameOf:album];
    if (!name) return nil;
    // "Mapped": iOS reads the file when it needs the pixels, and can forget them again.
    NSData *pixels = [NSData dataWithContentsOfFile:[self pathOf:name]
                                            options:NSDataReadingMappedAlways
                                              error:NULL];
    return pixels.length == kRowBytes * kHeight ? PictureWithPixels(pixels) : nil;
}

+ (id)emptySleeve {
    static id sleeve;
    if (!sleeve) sleeve = PictureWithPixels(PixelsOfCover(Picture(@"nocover-l")));
    return sleeve;
}

#pragma mark - make

+ (void)prepare:(NSArray *)albums {
    @synchronized(self) {
        sWaiting = [albums mutableCopy];
        if (sIsWorking) return;
        sIsWorking = YES;
    }
    [NSThread detachNewThreadSelector:@selector(work:) toTarget:self withObject:[albums copy]];
}

+ (void)work:(NSArray *)albums {
    [NSThread setThreadPriority:kThreadPriority];
    @autoreleasepool {
        [self removeFilesExceptOf:albums];
    }
    while (YES) {
        @autoreleasepool {
            TAAlbum *album;
            @synchronized(self) {
                if (!sWaiting.count) {
                    sIsWorking = NO;
                    return;
                }
                album = sWaiting[0];
                [sWaiting removeObjectAtIndex:0];
            }
            [self makeFileOf:album];
        }
    }
}

// Without a network there is possibly no cover. The next `prepare` tries again.
+ (void)makeFileOf:(TAAlbum *)album {
    NSString *name = [self nameOf:album];
    NSString *path = name ? [self pathOf:name] : nil;
    if (!path || [[NSFileManager defaultManager] fileExistsAtPath:path]) return;
    UIImage *cover = [TACovers loadNow:album.cover vid:album.firstVid size:TACoverLarge];
    if (!cover || ![PixelsOfCover(cover) writeToFile:path atomically:YES]) return;
    TAMain(^{
        [[NSNotificationCenter defaultCenter] postNotificationName:TAFlowCoverReady object:nil];
    });
}

+ (void)removeFilesExceptOf:(NSArray *)albums {
    NSMutableSet *names = [NSMutableSet set];
    for (TAAlbum *album in albums)
        [names addObject:[self nameOf:album] ?: @""];
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSString *name in [files contentsOfDirectoryAtPath:TACaches(@"Flow") error:NULL])
        if (![names containsObject:name]) [files removeItemAtPath:[self pathOf:name] error:NULL];
}

@end
