// uikitpictures NAME... runs on the phone. It writes pictures that UIKit has inside to /tmp/kit
// and prints their size, scale and cap insets. Use it to copy the look of iOS 6 exactly.
#import <UIKit/UIKit.h>

@interface UIImage (Private)
+ (UIImage *)kitImageNamed:(NSString *)name; // private: a picture from the UIKit artwork
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        [[NSFileManager defaultManager] createDirectoryAtPath:@"/tmp/kit"
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        for (int i = 1; i < argc; i++) {
            NSString *fileName = [@(argv[i]) stringByAppendingString:@".png"];
            UIImage *image = [UIImage kitImageNamed:fileName];
            if (!image) {
                printf("%s: none\n", argv[i]);
                continue;
            }
            UIEdgeInsets caps = image.capInsets;
            printf("%s %gx%g @%g caps %g %g %g %g\n", argv[i], image.size.width, image.size.height,
                   image.scale, caps.left, caps.top, caps.right, caps.bottom);
            [UIImagePNGRepresentation(image)
                writeToFile:[NSString stringWithFormat:@"/tmp/kit/%s.png", argv[i]]
                 atomically:YES];
        }
    }
    return 0;
}
