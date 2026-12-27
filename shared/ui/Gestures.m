#import "Gestures.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Stands between the recognizer and the target. The recognizer keeps it.
@interface AlassGestureTarget : NSObject
@property (nonatomic, weak) id target;
@property (nonatomic) SEL action;
@end

@implementation AlassGestureTarget
- (void)recognized:(UIGestureRecognizer *)recognizer {
    id target = self.target;
    if (target) ((void (*)(id, SEL, id))objc_msgSend)(target, self.action, recognizer);
}
@end

static char Between; // the key of the associated object

id AddGesture(UIView *view, Class kind, id target, SEL action) {
    AlassGestureTarget *between = [AlassGestureTarget new];
    between.target = target;
    between.action = action;
    UIGestureRecognizer *recognizer = [[kind alloc] initWithTarget:between
                                                            action:@selector(recognized:)];
    objc_setAssociatedObject(recognizer, &Between, between, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [view addGestureRecognizer:recognizer];
    return recognizer;
}
