// Finds the reason when an app is not smooth. Only in --dev builds.
//
// The iPhone draws a frame each 16.7 ms. If the main thread works longer without a pause, a frame
// is late. A second thread looks at the main thread every 4 ms. When the main thread is busy for
// too long, this thread interrupts it again and again and stores its call stack. At the end it
// writes to /tmp/stalls.log how many samples were in which functions: the slow code is in there.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>
#include <signal.h>

static const double TooLong = .020; // seconds
enum {
    MaximumDepth = 60,
    MaximumSamples = 100,
    SignalToStop = SIGUSR2,
    SampleTime = 3000,  // microseconds between two samples
    FramesOfSignal = 2, // the signal handler itself
    LinesToPrint = 6,
};

static pthread_t mainThread;
static volatile double busySince; // 0: the main thread waits for events

static struct {
    void *stack[MaximumDepth];
    volatile int depth;
} samples[MaximumSamples];
static volatile int sampleCount;

static void StoreStack(int signal) {
    int i = sampleCount;
    samples[i].depth = backtrace(samples[i].stack, MaximumDepth);
}

// The functions of the app in this stack, and the system function that they called.
static NSString *DescribeSample(int i) {
    NSString *app = [NSBundle mainBundle].executablePath.lastPathComponent;
    NSMutableArray *names = [NSMutableArray array];
    NSString *systemFunction = nil;
    for (int k = FramesOfSignal; k < samples[i].depth && names.count < 4; k++) {
        Dl_info info;
        if (!dladdr(samples[i].stack[k], &info) || !info.dli_sname) continue;
        NSString *name = @(info.dli_sname);
        BOOL isInApp = [@(info.dli_fname).lastPathComponent isEqual:app];
        if (isInApp && ![name isEqual:@"main"]) {
            [names addObject:name];
        } else if (!names.count && !systemFunction && ![name isEqual:@"<redacted>"]) {
            systemFunction = name;
        }
    }
    [names insertObject:systemFunction ?: @"(system)" atIndex:0];
    return [names componentsJoinedByString:@" < "];
}

@interface StallWatch : NSObject
@end

@implementation StallWatch

+ (void)load {
    mainThread = pthread_self();
    signal(SignalToStop, StoreStack);
    CFRunLoopActivity activities = kCFRunLoopBeforeWaiting | kCFRunLoopAfterWaiting;
    CFRunLoopObserverRef observer = CFRunLoopObserverCreateWithHandler(
        NULL, activities, true, NSIntegerMax,
        ^(CFRunLoopObserverRef o, CFRunLoopActivity activity) {
            busySince = activity == kCFRunLoopAfterWaiting ? CFAbsoluteTimeGetCurrent() : 0;
        });
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, kCFRunLoopCommonModes);
    [NSThread detachNewThreadSelector:@selector(watch) toTarget:self withObject:nil];
}

+ (void)watch {
    [NSThread setThreadPriority:.9];
    unlink("/tmp/stalls.log");
    FILE *log = fopen("/tmp/stalls.log", "a"); // "a": measurement scripts also write to it
    if (!log) return;
    setvbuf(log, NULL, _IOLBF, 0);
    for (;;) {
        usleep(4000);
        double start = busySince;
        if (!start || CFAbsoluteTimeGetCurrent() - start < TooLong) continue;
        [self sampleWhileBusySince:start];
        double milliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000;
        @autoreleasepool {
            [self write:milliseconds to:log];
        }
    }
}

+ (void)sampleWhileBusySince:(double)start {
    sampleCount = 0;
    while (busySince == start) {
        if (sampleCount < MaximumSamples) {
            samples[sampleCount].depth = 0;
            pthread_kill(mainThread, SignalToStop);
            while (!samples[sampleCount].depth)
                usleep(100);
            sampleCount++;
        }
        usleep(SampleTime);
    }
}

+ (void)write:(double)milliseconds to:(FILE *)log {
    NSCountedSet *functions = [NSCountedSet set];
    for (int i = 0; i < sampleCount; i++)
        [functions addObject:DescribeSample(i)];
    fprintf(log, "%.0f ms, %d samples\n", milliseconds, sampleCount);
    NSArray *sorted = [functions.allObjects sortedArrayUsingComparator:^(id a, id b) {
        return [@([functions countForObject:b]) compare:@([functions countForObject:a])];
    }];
    for (NSUInteger i = 0; i < MIN(sorted.count, (NSUInteger)LinesToPrint); i++)
        fprintf(log, "  %2u x %s\n", (unsigned)[functions countForObject:sorted[i]],
                [sorted[i] UTF8String]);
}

@end
