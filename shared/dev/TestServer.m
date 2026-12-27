#import "TestServer.h"
#import "MacScreen.h"
#import "ViewTree.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <netinet/in.h>
#import <sys/socket.h>

static const int DefaultPort = 7777; // ALASS_TEST_PORT selects a different one
static const double FrameMeasureTime = 2;

static NSMutableDictionary *commands;

#pragma mark - the commands of all apps

static NSData *Picture(void) {
#if TARGET_OS_MACCATALYST
    return MacScreenPicture();
#else
    // This private function gets the real screen, with the status bar and the keyboard.
    CGImageRef (*getScreen)(void) = dlsym(RTLD_DEFAULT, "UIGetScreenImage");
    CGImageRef screen = getScreen ? getScreen() : NULL;
    if (!screen) return nil;
    NSData *picture = UIImagePNGRepresentation([UIImage imageWithCGImage:screen]);
    CGImageRelease(screen);
    return picture;
#endif
}

static NSString *Touch(UIControl *control) {
    if (!control) return @"no such control";
    for (NSNumber *event in @[ @(UIControlEventTouchDown), @(UIControlEventTouchUpInside) ])
        [control sendActionsForControlEvents:event.unsignedIntegerValue];
    return @"ok";
}

static NSString *TouchPosition(NSString *position) {
    CGPoint point = CGPointFromString([NSString stringWithFormat:@"{%@}", position]);
    return Touch(FindView(^BOOL(UIView *view) {
        return [view isKindOfClass:[UIControl class]] &&
               CGRectContainsPoint(FrameOnScreen(view), point);
    }));
}

static NSString *Press(NSString *label) {
    return Touch(FindView(^BOOL(UIView *view) {
        if (![view isKindOfClass:[UIControl class]]) return NO;
        return [view.accessibilityLabel isEqual:label] ||
               ([view isKindOfClass:[UIButton class]] &&
                [[(UIButton *)view currentTitle] isEqual:label]);
    }));
}

static NSString *Type(NSString *text) {
    BOOL (^isTextInput)(UIView *) = ^BOOL(UIView *view) {
        return [view isKindOfClass:[UITextField class]] || [view isKindOfClass:[UITextView class]];
    };
    id input = FindView(^BOOL(UIView *view) { return isTextInput(view) && view.isFirstResponder; })
                   ?: FindView(isTextInput);
    if (!input) return @"no text field";
    [input setText:text];
    if ([input isKindOfClass:[UITextField class]])
        [input sendActionsForControlEvents:UIControlEventEditingChanged];
    else if ([[input delegate] respondsToSelector:@selector(textViewDidChange:)])
        [[input delegate] textViewDidChange:input];
    return @"ok";
}

// The largest visible view of this class.
static id Largest(Class class) {
    __block UIView *largest = nil;
    FindView(^BOOL(UIView *view) {
        CGSize size = view.bounds.size, best = largest.bounds.size;
        if ([view isKindOfClass:class] && size.width * size.height > best.width * best.height)
            largest = view;
        return NO;
    });
    return largest;
}

static NSString *SelectRow(NSString *argument) {
    UITableView *table = Largest([UITableView class]);
    NSArray *numbers = [argument componentsSeparatedByString:@","];
    NSInteger section = numbers.count > 1 ? [numbers[0] integerValue] : 0;
    NSInteger row = [numbers.lastObject integerValue];
    if (section >= table.numberOfSections || row >= [table numberOfRowsInSection:section])
        return @"no such row";
    NSIndexPath *path = [NSIndexPath indexPathForRow:row inSection:section];
    [table.delegate tableView:table didSelectRowAtIndexPath:path];
    return @"ok";
}

static NSString *ScreenName(void) {
    // Each view of a screen has the view controller in its responder chain.
    __block UIResponder *responder = nil;
    FindView(^BOOL(UIView *view) {
        responder = view;
        while (responder && ![responder isKindOfClass:[UIViewController class]])
            responder = responder.nextResponder;
        return responder != nil;
    });
    // The view in front can be the navigation bar.
    while ([responder isKindOfClass:[UINavigationController class]]) {
        // iOS 6 does not have this method. There, wait for a moment after each change.
        SEL movement = NSSelectorFromString(@"transitionCoordinator");
        if ([responder respondsToSelector:movement] && [responder valueForKey:@"transitionCoordinator"])
            return @"moving";
        responder = [(UINavigationController *)responder topViewController];
    }
    return NSStringFromClass([responder class]);
}

static NSString *Scroll(NSString *position) {
    UIScrollView *largest = Largest([UIScrollView class]);
    CGFloat end = largest.contentSize.height - largest.bounds.size.height;
    CGFloat y = MAX(0, MIN(position.floatValue, end));
    [largest setContentOffset:CGPointMake(largest.contentOffset.x, y) animated:NO];
    return largest ? @"ok" : @"no list";
}

static NSString *State(void) {
    struct task_basic_info task;
    mach_msg_type_number_t count = TASK_BASIC_INFO_COUNT;
    task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&task, &count);
    thread_act_array_t threads;
    mach_msg_type_number_t threadCount;
    task_threads(mach_task_self(), &threads, &threadCount);
    float percent = 0;
    for (unsigned i = 0; i < threadCount; i++) {
        struct thread_basic_info info;
        count = THREAD_BASIC_INFO_COUNT;
        if (!thread_info(threads[i], THREAD_BASIC_INFO, (thread_info_t)&info, &count))
            percent += info.cpu_usage * 100.0f / TH_USAGE_SCALE;
    }
    return [NSString stringWithFormat:@"memory %.1f MB, processor %.0f %%, threads %u",
                                      task.resident_size / 1e6, percent, threadCount];
}

#pragma mark - the server

@interface TestServer ()
@property (nonatomic) int frameCount;
@end

@implementation TestServer

+ (void)load {
    [self addCommand:@"tree" block:^(NSString *argument) { return ViewTree(); }];
    [self addCommand:@"shot" block:^(NSString *argument) { return Picture(); }];
    [self addCommand:@"press" block:^(NSString *argument) { return Press(argument); }];
    [self addCommand:@"touch" block:^(NSString *argument) { return TouchPosition(argument); }];
    [self addCommand:@"type" block:^(NSString *argument) { return Type(argument); }];
    [self addCommand:@"row" block:^(NSString *argument) { return SelectRow(argument); }];
    [self addCommand:@"screen" block:^(NSString *argument) { return ScreenName(); }];
    [self addCommand:@"scroll" block:^(NSString *argument) { return Scroll(argument); }];
    [self addCommand:@"state" block:^(NSString *argument) { return State(); }];
    static TestServer *server; // the notification center does not keep it
    server = [TestServer new];
    [[NSNotificationCenter defaultCenter] addObserver:server
                                             selector:@selector(appStarted)
                                                 name:UIApplicationDidFinishLaunchingNotification
                                               object:nil];
}

+ (void)addCommand:(NSString *)name block:(TestCommand)block {
    @autoreleasepool {
        if (!commands) commands = [NSMutableDictionary new];
        commands[name] = [block copy];
    }
}

- (void)appStarted {
    [UIApplication sharedApplication].idleTimerDisabled = YES; // the screen stays on
    [self performSelectorInBackground:@selector(serve) withObject:nil];
}

// A socket that waits for connections, or -1.
static int Listen(void) {
    int port = atoi(getenv("ALASS_TEST_PORT") ?: "0") ?: DefaultPort;
    int listener = socket(AF_INET, SOCK_STREAM, 0), yes = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in address = {.sin_len = sizeof address,
                                  .sin_family = AF_INET,
                                  .sin_port = htons(port),
                                  .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    if (!bind(listener, (void *)&address, sizeof address) && !listen(listener, 4)) return listener;
    NSLog(@"TestServer: port %d: %s", port, strerror(errno));
    close(listener);
    return -1;
}

- (void)serve {
    const useconds_t pause = 200000;
    int listener = -1, yes = 1;
    for (;;) {
        @autoreleasepool {
            if (listener < 0 && (listener = Listen()) < 0) {
                usleep(pause);
                continue;
            }
            int connection = accept(listener, NULL, NULL);
            if (connection < 0) { // the system closes the socket of a suspended app: open a new one
                NSLog(@"TestServer: accept: %s", strerror(errno));
                close(listener);
                listener = -1;
                continue;
            }
            setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
            [self answer:connection];
            close(connection);
        }
    }
}

- (void)answer:(int)connection {
    char buffer[4096];
    ssize_t length = recv(connection, buffer, sizeof buffer, 0);
    if (length <= 0) return;
    NSString *line = [[NSString alloc] initWithBytes:buffer
                                              length:length
                                            encoding:NSUTF8StringEncoding];
    NSUInteger space = [line rangeOfString:@" "].location;
    NSString *name = space == NSNotFound ? line : [line substringToIndex:space];
    NSString *argument = space == NSNotFound ? @"" : [line substringFromIndex:space + 1];

    NSData *answer = [self dataFrom:[self run:name argument:argument]];
    const char *bytes = answer.bytes;
    for (size_t sent = 0; sent < answer.length;) {
        ssize_t part = send(connection, bytes + sent, answer.length - sent, 0);
        if (part <= 0) return;
        sent += part;
    }
}

- (id)run:(NSString *)name argument:(NSString *)argument {
    if ([name isEqual:@"frames"]) return [self measureFrames];
    __block id result = nil;
    dispatch_sync(dispatch_get_main_queue(), ^{
        TestCommand command = commands[name];
        @try {
            result = command ? command(argument) ?: @"ok" : @"no such command";
        } @catch (NSException *exception) {
            result = exception.description;
        }
    });
    return result;
}

- (NSData *)dataFrom:(id)result {
    if ([result isKindOfClass:[NSData class]]) return result;
    if ([result isKindOfClass:[NSString class]])
        return [result dataUsingEncoding:NSUTF8StringEncoding];
    return [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
}

- (NSString *)measureFrames {
    __block CADisplayLink *link;
    self.frameCount = 0;
    dispatch_sync(dispatch_get_main_queue(), ^{
        link = [CADisplayLink displayLinkWithTarget:self selector:@selector(countFrame)];
        [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    });
    usleep(FrameMeasureTime * 1e6);
    dispatch_sync(dispatch_get_main_queue(), ^{ [link invalidate]; });
    return [NSString stringWithFormat:@"%.1f", self.frameCount / FrameMeasureTime];
}

- (void)countFrame {
    self.frameCount++;
}

@end
