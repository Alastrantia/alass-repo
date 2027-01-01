#import "Barcodes.h"

NSString *const PassFixFormatKey = @"PassFixFormat";

static NSString *TextOrNil(id value) {
    if ([value isKindOfClass:[NSNumber class]]) value = [value stringValue];
    return [value isKindOfClass:[NSString class]] && [value length] ? value : nil;
}

static NSData *Encode(NSString *message, NSString *encodingName) {
    if (!encodingName) return nil;
    CFStringEncoding encoding =
        CFStringConvertIANACharSetNameToEncoding((__bridge CFStringRef)encodingName);
    if (encoding == kCFStringEncodingInvalidId) return nil;
    return [message dataUsingEncoding:CFStringConvertEncodingToNSStringEncoding(encoding)];
}

LinearFormat LinearFormatWithName(NSString *name) {
    static NSString *const names[] = {
        [LinearCode128] = @"PKBarcodeFormatCode128", [LinearCode39] = @"PKBarcodeFormatCode39",
        [LinearEAN13] = @"PKBarcodeFormatEAN13",     [LinearITF] = @"PKBarcodeFormatITF",
        [LinearCodabar] = @"PKBarcodeFormatCodabar",
    };
    for (LinearFormat format = LinearCode128; format <= LinearCodabar; format++)
        if ([name caseInsensitiveCompare:names[format]] == NSOrderedSame) return format;
    return LinearNone;
}

// iOS 6 refuses the complete pass if one of these values is missing or wrong.
static NSMutableDictionary *CorrectBarcode(id barcode) {
    if (![barcode isKindOfClass:[NSDictionary class]]) return nil;
    NSString *message = TextOrNil(barcode[@"message"]);
    NSString *format = TextOrNil(barcode[@"format"]);
    if (!message || !format) return nil;
    NSString *encoding = TextOrNil(barcode[@"messageEncoding"]) ?: @"iso-8859-1";
    if (!Encode(message, encoding)) encoding = @"utf-8";
    NSMutableDictionary *correct = [NSMutableDictionary dictionary];
    correct[@"message"] = message;
    correct[@"format"] = format;
    correct[@"messageEncoding"] = encoding;
    NSString *altText = TextOrNil(barcode[@"altText"]);
    if (altText) correct[@"altText"] = altText;
    return correct;
}

static BOOL IsKnownToOldSystem(NSDictionary *barcode) {
    NSArray *known = @[ @"PKBarcodeFormatQR", @"PKBarcodeFormatPDF417", @"PKBarcodeFormatAztec" ];
    return [known containsObject:barcode[@"format"]];
}

static BOOL CanDraw(NSDictionary *barcode) {
    NSData *text = Encode(barcode[@"message"], barcode[@"messageEncoding"]);
    unsigned char row[LinearWidth];
    return DrawLinearCode(LinearFormatWithName(barcode[@"format"]), text.bytes, text.length, row);
}

// PDF417 has the same wide frame as a barcode with lines. Thus PassKit gives it the correct place.
static NSDictionary *AsPDF417(NSMutableDictionary *barcode, BOOL isDrawnByTweak) {
    if (isDrawnByTweak) barcode[PassFixFormatKey] = barcode[@"format"];
    barcode[@"format"] = @"PKBarcodeFormatPDF417";
    return barcode;
}

static NSDictionary *BestBarcode(NSDictionary *pass) {
    NSMutableDictionary *old = CorrectBarcode(pass[@"barcode"]);
    if (old && IsKnownToOldSystem(old)) return old; // the company made this one for old phones

    id list = pass[@"barcodes"];
    if ([list isKindOfClass:[NSDictionary class]]) list = @[ list ];
    NSMutableArray *barcodes = [NSMutableArray array];
    for (id entry in [list isKindOfClass:[NSArray class]] ? list : @[]) {
        NSMutableDictionary *barcode = CorrectBarcode(entry);
        if (barcode) [barcodes addObject:barcode];
    }
    if (old) [barcodes addObject:old];

    for (NSMutableDictionary *barcode in barcodes) { // the first one is the most important one
        if (IsKnownToOldSystem(barcode)) return barcode;
        if (CanDraw(barcode)) return AsPDF417(barcode, YES);
    }
    // The text is too long for lines. PDF417 can contain it, and many scanners can read that.
    for (NSMutableDictionary *barcode in barcodes)
        if (LinearFormatWithName(barcode[@"format"])) return AsPDF417(barcode, NO);
    return nil;
}

NSDictionary *PassForOldSystem(id contents) {
    if (![contents isKindOfClass:[NSDictionary class]]) return nil;
    if (!contents[@"passTypeIdentifier"] || !contents[@"formatVersion"]) return nil;
    id old = contents[@"barcode"];
    if (!old && !contents[@"barcodes"]) return nil;
    NSDictionary *best = BestBarcode(contents);
    if (best == old || [best isEqual:old]) return nil;
    NSMutableDictionary *pass = [contents mutableCopy];
    // Without a barcode, iOS 6 at least accepts the pass.
    if (best) pass[@"barcode"] = best;
    else [pass removeObjectForKey:@"barcode"];
    return pass;
}
