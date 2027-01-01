// Changes the barcodes of a new pass to the form that iOS 6 knows.
#import <Foundation/Foundation.h>
#import "Linear.h"

// The name of the real format, in the dictionary of a barcode that only this tweak can draw.
extern NSString *const PassFixFormatKey;

LinearFormat LinearFormatWithName(NSString *name);

// Return a changed copy of the contents of pass.json. Return nil if no change is necessary, or if
// this is not a pass.
NSDictionary *PassForOldSystem(id contents);
