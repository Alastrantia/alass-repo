// Runs on the phone and records the screen: film FILE SECONDS
// The file has one block for each frame: the time (double, seconds), then 320 x H pixels (BGRA) in
// the size of the screen in points. brand/pictures.py makes a GIF from it.
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <mach/mach_time.h>

static const double ShortestFrame = .05; // seconds

static double Now(void) {
    static mach_timebase_info_data_t base;
    if (!base.denom) mach_timebase_info(&base);
    return mach_absolute_time() * 1e-9 * base.numer / base.denom;
}

int main(int argc, char **argv) {
    CGImageRef (*screenImage)(void) = (CGImageRef(*)(void))dlsym(RTLD_DEFAULT, "UIGetScreenImage");
    FILE *file = argc == 3 ? fopen(argv[1], "wb") : NULL;
    if (!file || !screenImage) {
        fprintf(stderr, "film FILE SECONDS\n");
        return 1;
    }
    CGImageRef first = screenImage();
    size_t width = 320, height = CGImageGetHeight(first) * width / CGImageGetWidth(first);
    CGImageRelease(first);
    CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    CGContextRef page =
        CGBitmapContextCreate(NULL, width, height, 8, width * 4, colors,
                              kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGContextSetInterpolationQuality(page, kCGInterpolationLow);

    int frames = 0;
    double start = Now(), end = start + atof(argv[2]);
    while (Now() < end) {
        double time = Now() - start;
        CGImageRef screen = screenImage();
        CGContextDrawImage(page, CGRectMake(0, 0, width, height), screen);
        CGImageRelease(screen);
        fwrite(&time, sizeof time, 1, file);
        fwrite(CGBitmapContextGetData(page), width * 4, height, file);
        frames++;
        double pause = start + time + ShortestFrame - Now();
        if (pause > 0) usleep(pause * 1e6);
    }
    fclose(file);
    printf("%d frames\n", frames);
    return 0;
}
