// finger runs on the phone (jailbreak, as root): a finger and a thumb for the tests. The events
// enter where the events of the touch panel enter, so the whole system reacts, not only our app.
// Commands (you can give many in a row): open ID (also unlocks) | any | tap X Y | hold X Y S |
// swipe X1 Y1 X2 Y2 S | press home|up|down|lock|play S | quit ID | front | shot FILE | wait S |
// watch S
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <mach/mach_time.h>
#import <objc/message.h>
#import <sys/sysctl.h>

typedef const void *Event; // an IOHIDEventRef

static const float kScreenWidth = 320; // points
// The sender ID that the system accepts as the built-in digitizer.
static const uint64_t kSenderID = 0x8000000817319372ull;
static const uint32_t kConsumerPage = 0xC; // HID usage page of the side and home buttons

enum { kTouchRange = 1, kTouchContact = 2, kTouchPosition = 4 }; // digitizer event mask

static CFTypeRef gClient;  // the HID event system client
static NSString *gOnlyApp; // after "open ID" fingers touch only that app. "any" lifts this.

// Get a private function, or stop the program.
static void *Symbol(const char *name) {
    void *function = dlsym(RTLD_DEFAULT, name);
    if (!function) {
        fprintf(stderr, "missing %s\n", name);
        exit(3);
    }
    return function;
}

// The height of the screen in points. The events use positions from 0 to 1.
static float ScreenHeight(void) {
    char model[32] = "";
    size_t size = sizeof model;
    sysctlbyname("hw.machine", model, &size, NULL, 0);
    return strncmp(model, "iPhone5", 7) ? 480 : 568; // iPhone 4 and 4S, or iPhone 5
}

// Send the event into the system and release it.
static void Send(Event event) {
    ((void (*)(Event, uint64_t))Symbol("IOHIDEventSetSenderID"))(event, kSenderID);
    ((void (*)(CFTypeRef, Event))Symbol("IOHIDEventSystemClientDispatchEvent"))(gClient, event);
    CFRelease(event);
}

#pragma mark - state of the phone

static NSString *FrontApp(void) {
    return CFBridgingRelease(
               ((CFStringRef (*)(void))Symbol("SBSCopyFrontmostApplicationDisplayIdentifier"))())
               ?: @"home";
}

// Stop before a touch if it would go to a different app than the test expects.
static void Guard(void) {
    if (!gOnlyApp) {
        fprintf(stderr, "say which app first: open ID, or any\n");
        exit(5);
    }
    if (gOnlyApp.length && ![FrontApp() isEqualToString:gOnlyApp]) {
        fprintf(stderr, "stopped: %s is in front, not %s\n", FrontApp().UTF8String,
                gOnlyApp.UTF8String);
        exit(5);
    }
}

static BOOL Locked(void) {
    BOOL locked = NO, passcode = NO;
    mach_port_t springBoard = ((mach_port_t (*)(void))Symbol("SBSSpringBoardServerPort"))();
    ((void (*)(mach_port_t, BOOL *, BOOL *))Symbol("SBGetScreenLockStatus"))(springBoard, &locked,
                                                                             &passcode);
    return locked;
}

#pragma mark - events

// One finger event at a point. The system wants a "hand" event with the finger event inside.
static void Finger(float x, float y, BOOL down, uint32_t mask) {
    uint64_t time = mach_absolute_time();
    float u = x / kScreenWidth, v = y / ScreenHeight();
    Event (*createHand)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t,
                        float, float, float, float, float, Boolean, Boolean, uint32_t) =
        Symbol("IOHIDEventCreateDigitizerEvent");
    // Transducer type 3 = hand.
    Event hand = createHand(NULL, time, 3, 0, 1, mask, 0, u, v, 0, 0, 0, down, down, 0);
    void (*set)(Event, uint32_t, int32_t) = Symbol("IOHIDEventSetIntegerValue");
    set(hand, 0xB0019, 1); // the digitizer is part of the display
    set(hand, 4, 1);       // built-in device
    Event (*createFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, float, float,
                          float, float, float, Boolean, Boolean, uint32_t) =
        Symbol("IOHIDEventCreateDigitizerFingerEvent");
    // Finger index 1, identity 2, pressure 0.3 while down.
    Event finger = createFinger(NULL, time, 1, 2, mask, u, v, 0, down ? 0.3f : 0, 0, down, down, 0);
    set(finger, 0xB0019, 1);
    ((void (*)(Event, Event, uint32_t))Symbol("IOHIDEventAppendEvent"))(hand, finger, 0);
    CFRelease(finger);
    Send(hand);
}

// Wait, but keep the run loop going, so that the event client can work.
static void Wait(double seconds) {
    double end = CFAbsoluteTimeGetCurrent() + seconds;
    while (CFAbsoluteTimeGetCurrent() < end) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, MIN(0.05, end - CFAbsoluteTimeGetCurrent()),
                           false);
        usleep(1000);
    }
}

static void Button(uint32_t usage, BOOL down) {
    Event (*createKey)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, Boolean, uint32_t) =
        Symbol("IOHIDEventCreateKeyboardEvent");
    Send(createKey(NULL, mach_absolute_time(), kConsumerPage, usage, down, 0));
}

// Print each button event. "watch" uses this.
static void PrintButtonEvent(void *target, void *context, void *service, Event event) {
    // Event type 3 = keyboard. The fields are: usage page, usage, down.
    if (((uint32_t (*)(Event))Symbol("IOHIDEventGetType"))(event) != 3) return;
    CFIndex (*get)(Event, uint32_t) = Symbol("IOHIDEventGetIntegerValue");
    printf("button page 0x%lx usage 0x%lx %s sender %llx\n", get(event, 0x30000),
           get(event, 0x30001), get(event, 0x30002) ? "down" : "up",
           ((uint64_t (*)(Event))Symbol("IOHIDEventGetSenderID"))(event));
    fflush(stdout);
}

#pragma mark - commands

// Press the home button and slide to unlock. The test phone has no passcode.
static void Unlock(void) {
    for (int attempt = 0; attempt < 3 && Locked(); attempt++) {
        Button(0x40, YES);
        Wait(0.08);
        Button(0x40, NO);
        Wait(1);
        Finger(60, 435, YES, kTouchRange | kTouchContact); // the slider of the lock screen
        Wait(0.03);
        for (int x = 60; x <= 304; x += 12) {
            Finger(x, 435, YES, kTouchPosition);
            Wait(0.016);
        }
        Finger(304, 435, NO, kTouchRange | kTouchContact);
        Wait(1.2);
    }
}

static void Hold(float x, float y, double seconds) {
    Guard();
    Finger(x, y, YES, kTouchRange | kTouchContact);
    Wait(seconds);
    Finger(x, y, NO, kTouchRange | kTouchContact);
    Wait(0.05);
}

// Move from one point to the other in the given time, with one event each 14 ms.
static void Swipe(float fromX, float fromY, float toX, float toY, double seconds) {
    Guard();
    double start = CFAbsoluteTimeGetCurrent(), part;
    Finger(fromX, fromY, YES, kTouchRange | kTouchContact);
    Wait(0.016);
    while ((part = (CFAbsoluteTimeGetCurrent() - start) / seconds) < 1) {
        Finger(fromX + (toX - fromX) * part, fromY + (toY - fromY) * part, YES, kTouchPosition);
        Wait(0.014);
    }
    Finger(toX, toY, YES, kTouchPosition);
    Wait(0.016);
    Finger(toX, toY, NO, kTouchRange | kTouchContact);
    Wait(0.05);
}

static void Press(NSString *name, double seconds) {
    NSDictionary *usages =
        @{@"home" : @0x40,
          @"up" : @0xE9,
          @"down" : @0xEA,
          @"lock" : @0x30,
          @"play" : @0xCD};
    uint32_t usage = [usages[name] unsignedIntValue];
    if (!usage) {
        fprintf(stderr, "which button?\n");
        exit(1);
    }
    Button(usage, YES);
    Wait(seconds);
    Button(usage, NO);
    Wait(0.05);
}

// Unlock, start the app, and wait up to 10 s for it to be in front.
static void Open(const char *bundleID) {
    Unlock();
    int result = ((int (*)(CFStringRef, Boolean))Symbol("SBSLaunchApplicationWithIdentifier"))(
        (__bridge CFStringRef) @(bundleID), false);
    gOnlyApp = @(bundleID);
    for (int i = 0; !result && i < 100 && ![FrontApp() isEqualToString:gOnlyApp]; i++)
        Wait(0.1);
    if (result || ![FrontApp() isEqualToString:gOnlyApp]) {
        fprintf(stderr, "could not open %s (%d)\n", bundleID, result);
        exit(5);
    }
}

static void Quit(const char *bundleID) {
    pid_t process = 0;
    ((int (*)(CFStringRef, pid_t *))Symbol("SBSProcessIDForDisplayIdentifier"))(
        (__bridge CFStringRef) @(bundleID), &process);
    if (process > 1) kill(process, SIGKILL);
}

static void SaveScreenshot(const char *path) {
    CGImageRef screen = ((CGImageRef (*)(void))Symbol("UIGetScreenImage"))();
    if (!screen) {
        fprintf(stderr, "no picture\n");
        exit(4);
    }
    [UIImagePNGRepresentation([UIImage imageWithCGImage:screen]) writeToFile:@(path) atomically:NO];
    CGImageRelease(screen);
}

static void Watch(double seconds) {
    ((void (*)(CFTypeRef, void *, void *, void *))Symbol(
        "IOHIDEventSystemClientRegisterEventCallback"))(gClient, PrintButtonEvent, NULL, NULL);
    Wait(seconds);
}

// Run the command at argv[0]. left is the number of words after it. Returns how many of them the
// command used.
static int RunCommand(char **argv, int left) {
    NSString *command = @(argv[0]);
#define NUMBER(k) atof(argv[k])
    if ([command isEqualToString:@"wait"] && left >= 1) {
        Wait(NUMBER(1));
        return 1;
    }
    if ([command isEqualToString:@"tap"] && left >= 2) {
        Hold(NUMBER(1), NUMBER(2), 0.07);
        return 2;
    }
    if ([command isEqualToString:@"hold"] && left >= 3) {
        Hold(NUMBER(1), NUMBER(2), NUMBER(3));
        return 3;
    }
    if ([command isEqualToString:@"swipe"] && left >= 5) {
        Swipe(NUMBER(1), NUMBER(2), NUMBER(3), NUMBER(4), NUMBER(5));
        return 5;
    }
    if ([command isEqualToString:@"press"] && left >= 2) {
        Press(@(argv[1]), NUMBER(2));
        return 2;
    }
    if ([command isEqualToString:@"open"] && left >= 1) {
        Open(argv[1]);
        return 1;
    }
    if ([command isEqualToString:@"any"]) {
        gOnlyApp = @"";
        return 0;
    }
    if ([command isEqualToString:@"quit"] && left >= 1) {
        Quit(argv[1]);
        return 1;
    }
    if ([command isEqualToString:@"front"]) {
        printf("front: %s\n", FrontApp().UTF8String);
        return 0;
    }
    if ([command isEqualToString:@"shot"] && left >= 1) {
        SaveScreenshot(argv[1]);
        return 1;
    }
    if ([command isEqualToString:@"watch"] && left >= 1) {
        Watch(NUMBER(1));
        return 1;
    }
    fprintf(stderr, "what is \"%s\"?\n", argv[0]);
    exit(1);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW | RTLD_GLOBAL);
        dlopen(
            "/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices",
            RTLD_NOW | RTLD_GLOBAL);
        setvbuf(stdout, NULL, _IOLBF, 0);
        gClient = ((CFTypeRef (*)(CFAllocatorRef))Symbol("IOHIDEventSystemClientCreate"))(NULL);
        if (!gClient) {
            fprintf(stderr, "no event client\n");
            return 2;
        }
        ((void (*)(CFTypeRef, CFRunLoopRef, CFStringRef))Symbol(
            "IOHIDEventSystemClientScheduleWithRunLoop"))(gClient, CFRunLoopGetCurrent(),
                                                          kCFRunLoopDefaultMode);
        for (int i = 1; i < argc; i++)
            i += RunCommand(argv + i, argc - i - 1);
    }
    return 0;
}
