// Gesture recognizers that are safe when their target goes away.
#import <UIKit/UIKit.h>

// Adds a recognizer of the class `kind` to the view. It calls `action` of `target`.
//
// iOS 6 keeps a recognizer during a touch, also if its view and its target are gone. Then it calls
// the target that does not exist, and the app stops. This function prevents that.
id AddGesture(UIView *view, Class kind, id target, SEL action);
