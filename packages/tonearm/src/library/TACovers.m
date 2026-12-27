// Gets cover pictures from memory, disk or network, and makes them square and small.
// Downloaded songs keep their covers in Documents/Covers. All other covers stay in Caches.
#import "TALibrary.h"

// Width and height in pixels for TACoverSmall, TACoverShelf and TACoverLarge.
static const int kPixels[] = {112, 180, 640};
static const NSUInteger kMemoryLimit = 14 << 20; // the iPhone 4 has 512 MB for everything
static const NSInteger kLoadThreads = 3;
static const NSTimeInterval kTimeout = 15;
static const CGFloat kJPEGQuality = 0.88;
static const NSUInteger kMostNameLength = 60; // of the file name of a cached cover

static NSCache *sMemory;
static NSOperationQueue *sQueue;
static NSMutableDictionary *sWaiting; // key -> the blocks that wait for this picture

@implementation TACovers

+ (void)initialize {
    if (self != [TACovers class]) return;
    sMemory = [NSCache new];
    sMemory.totalCostLimit = kMemoryLimit;
    sQueue = [NSOperationQueue new];
    sQueue.maxConcurrentOperationCount = kLoadThreads;
    sWaiting = [NSMutableDictionary dictionary];
}

// The name of the cached picture. A googleusercontent address names an album picture: all songs
// of the album share the file. Other covers are video thumbnails, named after the song.
+ (NSString *)key:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size {
    NSString *name = [url rangeOfString:@"googleusercontent"].location != NSNotFound
                         ? [[url componentsSeparatedByString:@"="][0] lastPathComponent]
                         : vid;
    if (name.length > kMostNameLength)
        name = [name substringFromIndex:name.length - kMostNameLength];
    return name ? [NSString stringWithFormat:@"%@-%d", name, kPixels[size]] : nil;
}

// The addresses to try, best first.
+ (NSArray *)urls:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size {
    // These addresses take the wanted size after "=" (l90 = quality, rj = JPEG).
    if ([url rangeOfString:@"googleusercontent"].location != NSNotFound)
        return @[ [NSString stringWithFormat:@"%@=w%d-h%d-l90-rj",
                                             [url componentsSeparatedByString:@"="][0],
                                             kPixels[size], kPixels[size]] ];
    NSString *folder = [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/", vid];
    if (size != TACoverLarge) return @[ [folder stringByAppendingString:@"mqdefault.jpg"] ];
    // Not all videos have hq720.
    return @[
        [folder stringByAppendingString:@"hq720.jpg"],
        [folder stringByAppendingString:@"hqdefault.jpg"]
    ];
}

+ (UIImage *)cached:(TATrack *)track size:(TACoverSize)size {
    NSString *key = [self key:track.cover vid:track.vid size:size];
    return key ? [sMemory objectForKey:key] : nil;
}

// Centre crop, decoded and in the right size: scrolling stays smooth.
static UIImage *SquareCover(UIImage *image, int pixels) {
    CGSize full = CGSizeMake(image.size.width * image.scale, image.size.height * image.scale);
    CGFloat side = MIN(full.width, full.height);
    if (fabs(full.width / full.height - 4.0 / 3) < 0.02)
        side = full.height * 0.75; // hqdefault has black bars above and below
    CGFloat ratio = pixels / side;
    // The context has scale 2 (Retina), so all lengths in points are half the pixel values.
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(pixels / 2.0, pixels / 2.0), YES, 2);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
    [image
        drawInRect:CGRectMake((pixels - full.width * ratio) / 4, (pixels - full.height * ratio) / 4,
                              full.width * ratio / 2, full.height * ratio / 2)];
    UIImage *square = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return square;
}

// Get one picture from disk or from the network. It blocks, so call it on a load thread.
// With keep, the file goes to Documents, where it stays for offline use.
+ (UIImage *)fetch:(NSString *)url
               vid:(NSString *)vid
              size:(TACoverSize)size
               key:(NSString *)key
              keep:(BOOL)keep {
    NSString *keptPath = TADocs([NSString stringWithFormat:@"Covers/%@.jpg", key]);
    NSString *cachePath = TACaches([NSString stringWithFormat:@"Covers/%@.jpg", key]);
    for (NSString *path in @[ keptPath, cachePath ]) {
        NSData *data = [NSData dataWithContentsOfFile:path];
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        if (image) {
            if (keep && path == cachePath) [data writeToFile:keptPath atomically:YES];
            return SquareCover(image, kPixels[size]);
        }
    }
    for (NSString *address in [self urls:url vid:vid size:size]) {
        NSHTTPURLResponse *response;
        NSURL *parsed = [NSURL URLWithString:address];
        if (!parsed) continue;
        NSURLRequest *request =
            [NSURLRequest requestWithURL:parsed
                             cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                         timeoutInterval:kTimeout];
        NSData *data = [TAHTTP sync:request response:&response error:NULL];
        UIImage *image =
            response.statusCode == 200 && data.length ? [UIImage imageWithData:data] : nil;
        if (!image) continue;
        image = SquareCover(image, kPixels[size]);
        [UIImageJPEGRepresentation(image, kJPEGQuality) writeToFile:keep ? keptPath : cachePath
                                                         atomically:YES];
        return image;
    }
    return nil;
}

+ (UIImage *)loadNow:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size {
    NSString *key = [self key:url vid:vid size:size];
    return key ? [self fetch:url vid:vid size:size key:key keep:NO] : nil;
}

+ (void)load:(TATrack *)track size:(TACoverSize)size done:(void (^)(UIImage *))done {
    [self load:track.cover vid:track.vid size:size done:done];
}

// Calls done at once if the picture is in memory. Requests for the same picture share one load.
+ (void)load:(NSString *)url
         vid:(NSString *)vid
        size:(TACoverSize)size
        done:(void (^)(UIImage *))done {
    NSString *key = [self key:url vid:vid size:size];
    if (!key) {
        done(nil);
        return;
    }
    UIImage *cached = [sMemory objectForKey:key];
    if (cached) {
        done(cached);
        return;
    }
    NSMutableArray *waiting = sWaiting[key];
    if (waiting) {
        [waiting addObject:[done copy]];
        return;
    }
    sWaiting[key] = [NSMutableArray arrayWithObject:[done copy]];
    NSBlockOperation *operation = [NSBlockOperation blockOperationWithBlock:^{
        @autoreleasepool {
            UIImage *image = [self fetch:url vid:vid size:size key:key keep:NO];
            TAMain(^{
                // The cost is the size of the decoded picture: 4 bytes for each pixel.
                if (image)
                    [sMemory setObject:image forKey:key cost:kPixels[size] * kPixels[size] * 4];
                NSArray *blocks = sWaiting[key];
                [sWaiting removeObjectForKey:key];
                for (void (^block)(UIImage *) in blocks)
                    block(image);
            });
        }
    }];
    // The large cover of the player is more important than list rows.
    operation.queuePriority =
        size == TACoverLarge ? NSOperationQueuePriorityHigh : NSOperationQueuePriorityNormal;
    [sQueue addOperation:operation];
}

// Save all three sizes to Documents, with low priority.
+ (void)pin:(TATrack *)track {
    for (int size = 0; size < 3; size++) {
        NSString *key = [self key:track.cover vid:track.vid size:size];
        NSString *url = track.cover, *vid = track.vid;
        if (!key) continue;
        NSBlockOperation *operation = [NSBlockOperation blockOperationWithBlock:^{
            @autoreleasepool {
                NSString *path = TADocs([NSString stringWithFormat:@"Covers/%@.jpg", key]);
                if (![[NSFileManager defaultManager] fileExistsAtPath:path])
                    [self fetch:url vid:vid size:size key:key keep:YES];
            }
        }];
        operation.queuePriority = NSOperationQueuePriorityLow;
        [sQueue addOperation:operation];
    }
}
@end
