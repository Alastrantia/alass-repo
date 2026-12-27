// methods FRAMEWORK CLASS... runs on the phone. It loads the framework (give the full path of its
// binary) and lists the methods of each class, with their type encodings. Use it for private APIs.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>

// Print the methods of one class. prefix is "-" for instance methods, "+" for class methods.
static void PrintMethods(Class class, const char *prefix) {
    unsigned count;
    Method *methods = class_copyMethodList(class, &count);
    for (unsigned i = 0; i < count; i++)
        printf("%s%s %s\n", prefix, sel_getName(method_getName(methods[i])),
               method_getTypeEncoding(methods[i]));
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (!dlopen(argv[1], RTLD_NOW)) printf("%s\n", dlerror());
        for (int i = 2; i < argc; i++) {
            Class class = objc_getClass(argv[i]);
            printf("== %s : %s\n", argv[i],
                   class ? class_getName(class_getSuperclass(class)) : "none");
            if (!class) continue;
            PrintMethods(class, "-");
            PrintMethods(object_getClass(class), "+"); // class methods live in the metaclass
        }
    }
    return 0;
}
