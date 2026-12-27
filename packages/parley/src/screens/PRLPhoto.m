#import "PRLPhoto.h"
#import "PRLCore.h"

static const CGFloat LargestSide =
    1568;                             // Claude makes larger photos smaller, so they only cost time
static const CGFloat SmallSide = 280; // pixels
static const CGFloat ThumbnailSide = 50; // points

static UIImage *Scaled(UIImage *image, CGFloat largestSide) {
    CGSize size = CGSizeMake(image.size.width * image.scale, image.size.height * image.scale);
    CGFloat scale = MIN(1, largestSide / MAX(size.width, size.height));
    size = CGSizeMake(MAX(1, roundf(size.width * scale)), MAX(1, roundf(size.height * scale)));
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    [image drawInRect:(CGRect){CGPointZero, size}]; // this also turns photos from the camera
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

// A square from the middle of the photo, in the resolution of the screen.
static UIImage *Thumbnail(UIImage *image) {
    CGFloat scale = ThumbnailSide / MIN(image.size.width, image.size.height);
    CGSize size = CGSizeMake(image.size.width * scale, image.size.height * scale);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(ThumbnailSide, ThumbnailSide), YES, 2);
    [image drawInRect:CGRectMake((ThumbnailSide - size.width) / 2,
                                 (ThumbnailSide - size.height) / 2, size.width, size.height)];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@implementation PRLPhoto

+ (void)makeFrom:(UIImage *)image done:(void (^)(PRLPhoto *photo))done {
    PRLBackground(^{
        @autoreleasepool {
            PRLPhoto *photo = [PRLPhoto new];
            UIImage *large = Scaled(image, LargestSide), *small = Scaled(large, SmallSide);
            photo->_jpeg = UIImageJPEGRepresentation(large, .8);
            photo->_small = UIImageJPEGRepresentation(small, .85);
            photo->_thumbnail = Thumbnail(small);
            PRLMain(^{ done(photo); });
        }
    });
}

@end
