// frames SECONDS: count the frames that the phone really draws, for all apps together.
//
// The iPhone 4 can draw 60 frames each second. During an animation, each number must be near 60.
// If nothing moves on the screen, iOS draws nothing, and the number is 0.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach/mach.h>

int main(int count, char **arguments) {
    void *library = dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore", RTLD_NOW);
    unsigned (*frameCounter)(mach_port_t) = dlsym(library, "CARenderServerGetFrameCounter");
    if (!frameCounter) {
        fprintf(stderr, "this version of iOS has no frame counter\n");
        return 1;
    }
    double seconds = count > 1 ? atof(arguments[1]) : 5;
    const double step = .1;
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent(), last = start;
    unsigned lastFrames = frameCounter(MACH_PORT_NULL);
    while (last - start < seconds) {
        usleep(step * 1e6);
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        unsigned frames = frameCounter(MACH_PORT_NULL);
        printf("%.0f ", (frames - lastFrames) / (now - last));
        last = now;
        lastFrames = frames;
    }
    puts("");
    return 0;
}
