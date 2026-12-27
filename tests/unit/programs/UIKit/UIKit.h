// A small stand-in, so that code without pictures compiles as a plain Mac program.
#import <Foundation/Foundation.h>
#include <unistd.h>

@class UIImage;

@interface UIView : NSObject
@end

@interface UIApplication : NSObject
@end

// The tests can move the clock. They compile the code with CFAbsoluteTimeGetCurrent=TestTime.
CFAbsoluteTime TestTime(void);
