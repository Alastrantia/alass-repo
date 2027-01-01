// PassFix runs in passd, the program of iOS that keeps the passes, and in all apps that use PassKit.
//
// The problem: new passes have a list "barcodes". iOS 6 reads only one "barcode". It knows QR,
// PDF417 and Aztec. If a pass has a different format there, iOS 6 refuses the complete pass.
//
// The solution: iOS 6 reads pass.json with NSJSONSerialization. This tweak changes the result to the
// old form. The file does not change, thus its signature stays correct and iOS 6 still checks it.
// If the barcode has only lines, this tweak also draws it.
#import "Barcodes.h"
#import "Hook.h"
#import <CoreGraphics/CoreGraphics.h>

// Only the methods that this tweak calls. passd has its own copy of this class and no UIKit, thus
// the tweak does not link with PassKit or UIKit.
@interface PKBarcode : NSObject
- (NSData *)messageData;
@end

@interface UIImage : NSObject
+ (UIImage *)imageWithCGImage:(CGImageRef)image scale:(CGFloat)scale orientation:(NSInteger)side;
@end

static const char formatKey;

static LinearFormat FormatOf(id barcode) {
    return [objc_getAssociatedObject(barcode, &formatKey) intValue];
}

static void SetFormat(id barcode, LinearFormat format) {
    if (!barcode || format <= LinearNone || format > LinearCodabar) return;
    objc_setAssociatedObject(barcode, &formatKey, @(format), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// ---- PKBarcode ----

// The init methods use void *, so that ARC does not count the object a second time.
static void *(*originalInitWithDictionary)(void *, SEL, void *);
static void *(*originalInitWithCoder)(void *, SEL, void *);
static void (*originalEncode)(id, SEL, NSCoder *);
static id (*originalImage)(id, SEL);

static void *InitWithDictionary(void *self, SEL selector, void *dictionary) {
    void *barcode = originalInitWithDictionary(self, selector, dictionary);
    NSString *name = ((__bridge NSDictionary *)dictionary)[PassFixFormatKey];
    if (name) SetFormat((__bridge id)barcode, LinearFormatWithName(name));
    return barcode;
}

// passd sends the barcode to Passbook with these two methods.
static void *InitWithCoder(void *self, SEL selector, void *coder) {
    void *barcode = originalInitWithCoder(self, selector, coder);
    SetFormat((__bridge id)barcode, [(__bridge NSCoder *)coder decodeIntForKey:PassFixFormatKey]);
    return barcode;
}

static void Encode(id self, SEL selector, NSCoder *coder) {
    originalEncode(self, selector, coder);
    LinearFormat format = FormatOf(self);
    if (format) [coder encodeInt:format forKey:PassFixFormatKey];
}

static CGImageRef CreatePicture(const unsigned char row[LinearWidth]) {
    NSMutableData *pixels = [NSMutableData dataWithCapacity:LinearWidth * LinearHeight];
    for (int y = 0; y < LinearHeight; y++)
        [pixels appendBytes:row length:LinearWidth];
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGImageRef picture =
        CGImageCreate(LinearWidth, LinearHeight, 8, 8, LinearWidth, gray,
                      (CGBitmapInfo)kCGImageAlphaNone, provider, NULL, false,
                      kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(gray);
    return picture;
}

static id Image(PKBarcode *self, SEL selector) {
    LinearFormat format = FormatOf(self);
    NSData *text = format ? [self messageData] : nil;
    unsigned char row[LinearWidth];
    if (!format || !DrawLinearCode(format, text.bytes, text.length, row))
        return originalImage(self, selector);
    CGImageRef picture = CreatePicture(row);
    id image = [NSClassFromString(@"UIImage") imageWithCGImage:picture scale:2 orientation:0];
    CGImageRelease(picture);
    return image;
}

static void HookBarcode(void) {
    NSString *name = @"PKBarcode";
    originalInitWithDictionary =
        (void *)HookMethod(name, @selector(initWithBarcodeDictionary:), (IMP)InitWithDictionary);
    originalInitWithCoder =
        (void *)HookMethod(name, @selector(initWithCoder:), (IMP)InitWithCoder);
    originalEncode = (void *)HookMethod(name, @selector(encodeWithCoder:), (IMP)Encode);
    originalImage = (void *)HookMethod(name, @selector(image), (IMP)Image);
}

// ---- pass.json ----

static id (*originalReadJSON)(id, SEL, NSData *, NSJSONReadingOptions, NSError **);

static id ReadJSON(id self, SEL selector, NSData *data, NSJSONReadingOptions options,
                   NSError **error) {
    id contents = originalReadJSON(self, selector, data, options, error);
    return PassForOldSystem(contents) ?: contents;
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        HookBarcode();
        Method method = class_getClassMethod([NSJSONSerialization class],
                                             @selector(JSONObjectWithData:options:error:));
        originalReadJSON = (void *)method_setImplementation(method, (IMP)ReadJSON);
        NSLog(@"PassFix: loaded");
    }
}
