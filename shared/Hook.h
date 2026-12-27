// Replace a method of an app at run time.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// Put `function` in the place of a method. Return the old function, so that the new one can call
// it. Return NULL if this version of iOS does not have the method.
//
// Substrate is not necessary for this: the Objective-C runtime can exchange methods. If the class
// inherits the method, the new one goes only into this class, not into its superclass.
static inline IMP HookMethod(NSString *className, SEL selector, IMP function) {
    Class class = NSClassFromString(className);
    Method method = class_getInstanceMethod(class, selector);
    if (!method) {
        NSLog(@"linen: -[%@ %@] does not exist", className, NSStringFromSelector(selector));
        return NULL;
    }
    IMP original = method_getImplementation(method);
    if (!class_addMethod(class, selector, function, method_getTypeEncoding(method))) {
        method_setImplementation(method, function);
    }
    return original;
}
