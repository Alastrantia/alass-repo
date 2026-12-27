// Runs on the phone: volume [LEVEL]    prints the volume of the music, or changes it (0 to 1).
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>

@interface AVSystemController : NSObject
+ (id)sharedAVSystemController;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
- (BOOL)setVolumeTo:(float)volume forCategory:(NSString *)category;
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        dlopen("/System/Library/PrivateFrameworks/Celestial.framework/Celestial", RTLD_NOW);
        AVSystemController *system =
            [NSClassFromString(@"AVSystemController") sharedAVSystemController];
        if (argc > 1) [system setVolumeTo:atof(argv[1]) forCategory:@"Audio/Video"];
        float volume = -1;
        [system getVolume:&volume forCategory:@"Audio/Video"];
        printf("%.3f\n", volume);
        return volume < 0;
    }
}
